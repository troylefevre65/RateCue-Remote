// SPDX-License-Identifier: GPL-3.0-only
package org.ratecue.remote

import android.Manifest
import android.app.Activity
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.Rect
import android.os.Build
import android.os.Bundle
import android.text.SpannableString
import android.text.Spanned
import android.text.style.RelativeSizeSpan
import android.view.TextureView
import android.view.View
import android.view.ViewGroup
import android.view.inputmethod.InputMethodManager
import android.widget.Button
import android.widget.EditText
import android.widget.RadioButton
import android.widget.RadioGroup
import android.widget.TextView
import org.ratecue.remote.core.Errors
import org.ratecue.remote.core.Fingerprint
import org.ratecue.remote.core.HomeNetwork
import org.ratecue.remote.core.PairingAttempt
import org.ratecue.remote.core.PairingLink
import org.ratecue.remote.core.Proof
import org.ratecue.remote.core.Request
import org.ratecue.remote.core.Sighting
import org.ratecue.remote.core.Whereabouts
import org.ratecue.remote.link.Endpoint
import org.ratecue.remote.link.HelperLine

/**
 * Pairing. It is started at the Mac and never here: the person at the Mac asks the helper to pair,
 * and this screen takes what the helper then shows.
 *
 * With the camera, the QR code names the helper's address, its certificate and a secret, and the
 * connection accepts that certificate alone. With a typed code the handset cannot know the helper
 * by itself, so the pairing is kept only after the person has compared the check number made from
 * the certificate that answered with the one on the Mac.
 *
 * A link that came from outside the app is never acted on without asking, and no address outside
 * the home network is ever connected to.
 */
class PairActivity : Activity(), Controller.Watcher {
    private lateinit var page: View
    private lateinit var status: TextView
    private lateinit var choose: View
    private lateinit var scanning: View
    private lateinit var confirm: View
    private lateinit var working: View
    private lateinit var name: EditText
    private lateinit var helpersLabel: TextView
    private lateinit var helpers: RadioGroup
    private lateinit var byHand: View
    private lateinit var address: EditText
    private lateinit var port: EditText
    private lateinit var code: EditText
    private lateinit var camera: TextureView
    private lateinit var confirmTitle: TextView
    private lateinit var confirmText: TextView
    private lateinit var confirmNumber: TextView
    private lateinit var confirmYes: Button
    private lateinit var confirmNo: Button

    private var scanner: Scanner? = null

    /**
     * The person asked for the camera and has neither stopped it nor had a code read. The camera
     * is let go whenever this screen is not on show, and is taken up again when it is: a phone
     * lifted to a screen is often turned on its side on the way, which makes the screen anew.
     */
    private var looking = false
    private var shownHelpers: List<Sighting> = emptyList()

    /** The app has looked for a while and seen no helper. The person is then told what that may come from. */
    private var late = false
    private val becomesLate = Runnable {
        late = true
        helpersLine()
    }

    /** The helper the person tapped, by its name. Null until one is. */
    private var chosen: String? = null

    /** A pairing that is under way, with what is needed to make something of its result. */
    private class Making(val line: HelperLine, val to: Endpoint, val proof: Proof, val found: Sighting?, val called: String) {
        lateinit var attempt: PairingAttempt

        /** Told what became of it: by the screen that is on show, which is another one once the device is turned. */
        lateinit var came: (PairingAttempt.Result) -> Unit
    }

    /**
     * What the person is asked: whether to use a pairing link that another app read, or whether the
     * check number is the one the Mac shows.
     */
    private sealed class Asked {
        class Link(val link: PairingLink) : Asked()

        class Check(val pairing: Vault.Pairing) : Asked()
    }

    // The screen is made anew when the device is turned, and either of these goes from the old one to
    // the new. A device is often turned as it is lowered from the Mac's screen, and by then the helper
    // may have taken the code and given this remote its token: what was dropped there left the Mac with
    // a remote in its list that is none. They hold that token or a link's secret, so they are handed
    // on in memory and are not in what Android saves of a screen.
    private var making: Making? = null
    private var asked: Asked? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        dress()
        super.onCreate(savedInstanceState)
        // A large tablet on its side has the height for the camera's picture under the words, as a phone held upright has.
        val views = if (onTablet) layoutInflater.cloneInContext(roomed(windowRoom)) else layoutInflater
        page = views.inflate(R.layout.pair, findViewById<ViewGroup>(android.R.id.content), false)
        setContentView(page)
        findViewById<View>(R.id.leave).setOnClickListener { finish() }
        status = findViewById(R.id.status)
        choose = findViewById(R.id.choose)
        scanning = findViewById(R.id.scanning)
        confirm = findViewById(R.id.confirm)
        working = findViewById(R.id.working)
        name = findViewById(R.id.name)
        helpersLabel = findViewById(R.id.helpers_label)
        helpers = findViewById(R.id.helpers)
        byHand = findViewById(R.id.by_hand)
        address = findViewById(R.id.address)
        port = findViewById(R.id.port)
        code = findViewById(R.id.code)
        // The digits are large and set apart. The words that ask for them are smaller, so that they are whole with large letters too.
        code.hint = SpannableString(getText(R.string.pair_code_hint)).apply { setSpan(RelativeSizeSpan(0.7f), 0, length, Spanned.SPAN_INCLUSIVE_INCLUSIVE) }
        camera = findViewById(R.id.camera)
        confirmTitle = findViewById(R.id.confirm_title)
        confirmText = findViewById(R.id.confirm_text)
        confirmNumber = findViewById(R.id.confirm_number)
        confirmYes = findViewById(R.id.confirm_yes)
        confirmNo = findViewById(R.id.confirm_no)

        // What the Mac's list of handsets will call this one, until the listener says otherwise.
        name.setText(controller.pairing?.handsetName?.takeIf { it.isNotBlank() } ?: Build.MODEL.orEmpty().take(Request.LONGEST_NAME))

        findViewById<View>(R.id.scan).setOnClickListener { scan() }
        val stop = findViewById<View>(R.id.stop_scanning)
        stop.setOnClickListener {
            looking = false
            stopScanning()
            show(choose)
        }
        stop.accessibilityDelegate = Begins
        confirmText.accessibilityDelegate = Begins
        findViewById<View>(R.id.go).setOnClickListener { typed() }
        findViewById<View>(R.id.by_hand_toggle).setOnClickListener {
            val there = byHand.visibility == View.VISIBLE
            byHand.visibility = if (there) View.GONE else View.VISIBLE
            // The fields come and go over what was tapped, where somebody who has the screen read out has been already.
            if (there) it.tell(getString(R.string.pair_address_gone)) else address.requestFocus()
        }

        show(choose)
        if (savedInstanceState == null) {
            opened(intent)
        } else {
            looking = savedInstanceState.getBoolean(LOOKING)
            chosen = savedInstanceState.getString(CHOSEN)
            late = savedInstanceState.getBoolean(LATE)
            if (savedInstanceState.getBoolean(BY_HAND)) byHand.visibility = View.VISIBLE
            say(savedInstanceState.getString(SAID))
        }
        when (val before = lastNonConfigurationInstance) {
            is Making -> follow(before)
            is Asked -> ask(before)
        }
    }

    override fun onSaveInstanceState(outState: Bundle) {
        super.onSaveInstanceState(outState)
        outState.putBoolean(LOOKING, looking)
        outState.putString(CHOSEN, chosen)
        outState.putBoolean(LATE, late)
        outState.putBoolean(BY_HAND, byHand.visibility == View.VISIBLE)
        outState.putString(SAID, if (status.visibility == View.VISIBLE) status.text.toString() else null)
    }

    /** The device is turned, or the window has another size. It is not called when the app is left. */
    override fun onRetainNonConfigurationInstance(): Any? = making ?: asked

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        opened(intent)
    }

    /** Opened by a pairing link that another app read. Nothing is sent until the person has said so. */
    private fun opened(intent: Intent?) {
        val text = intent?.takeIf { it.action == Intent.ACTION_VIEW }?.data?.toString() ?: return
        ask(Asked.Link(usable(text) ?: return))
    }

    /** Puts a question in the place of everything else, until it is answered. */
    private fun ask(question: Asked) {
        when (question) {
            is Asked.Link -> {
                val link = question.link
                confirmTitle.setText(R.string.pair_confirm_link_title)
                confirmText.text = getString(R.string.pair_confirm_link, link.host, link.port)
                confirmNumber.visibility = View.GONE
                confirmYes.setText(R.string.pair_go)
                confirmNo.setText(R.string.cancel)
                confirmYes.setOnClickListener { pair(Endpoint(link.host, link.port, link.certificate), Proof.Secret(link.secret), found = null) }
                confirmNo.setOnClickListener { show(choose) }
            }
            is Asked.Check -> {
                val number = question.pairing.certificate.checkNumber
                confirmTitle.setText(R.string.pair_check_title)
                confirmText.setText(R.string.pair_check_text)
                confirmNumber.text = number
                confirmNumber.contentDescription = number.toCharArray().joinToString(" ")
                confirmNumber.visibility = View.VISIBLE
                confirmYes.setText(R.string.pair_check_same)
                confirmNo.setText(R.string.pair_check_differs)
                confirmYes.setOnClickListener { keep(question.pairing) }
                confirmNo.setOnClickListener { goBack(getString(R.string.pair_check_failed)) }
            }
        }
        show(confirm, confirmTitle.text)
        asked = question
    }


    /** The pairing link in `text`, when it is one and names an address on the home network. Says why when it is not. */
    private fun usable(text: String): PairingLink? {
        val link = PairingLink.parse(text)
        if (link == null) {
            say(getString(R.string.pair_not_a_link))
            return null
        }
        if (!HomeNetwork.allows(link.host)) {
            say(getString(R.string.pair_outside))
            return null
        }
        return link
    }

    override fun onStart() {
        super.onStart()
        controller.watch(this)
        controller.shown()
        controller.helpersListed(true)
        changed()
        helpersLine()
        if (looking && scanner == null) scan()
    }

    override fun onStop() {
        super.onStop()
        stopScanning()
        page.removeCallbacks(becomesLate)
        // Whoever was in Android's own settings meanwhile may be back with the right network.
        if (!isChangingConfigurations) late = false
        if (making != null && !isChangingConfigurations) {
            // A pairing left half made is not finished behind the listener's back.
            abandon()
            show(choose)
        }
        controller.unwatch(this)
        controller.helpersListed(false)
        controller.hidden()
    }

    /** The helpers Bonjour shows have changed. */
    override fun changed() {
        val found = controller.helpers.filter { HomeNetwork.allows(it.host) }.sortedBy { it.name }
        if (found == shownHelpers) return
        shownHelpers = found
        helpers.removeAllViews()
        helpersLine()
        val picked = Whereabouts.picked(found, chosen)
        for (helper in found) {
            val button = RadioButton(this)
            button.id = View.generateViewId()
            button.text = getString(R.string.pair_helper_entry, helper.name, helper.host)
            button.textSize = 18f
            button.minHeight = (56 * resources.displayMetrics.density).toInt()
            button.setOnClickListener { chosen = helper.name }
            helpers.addView(button)
            if (helper == picked) helpers.check(button.id)
        }
    }

    /**
     * What stands over the helpers that were found, and in their place while there is none. The
     * first iPhone of all found none on Dec 27, 2026, since it was on a guest network, which keeps
     * what is on it away from the Mac. Its form went on saying that it was looking, as this one did.
     */
    private fun helpersLine() {
        page.removeCallbacks(becomesLate)
        val none = shownHelpers.isEmpty()
        if (!none) late = false else if (!late) page.postDelayed(becomesLate, LATE_AFTER)
        val words = when {
            !none -> getString(R.string.pair_helper_label)
            late -> getString(R.string.pair_still_looking, getString(R.string.pair_same_network))
            else -> getString(R.string.pair_looking)
        }
        helpersLabel.say(words, news = late)
    }

    // MARK: With the camera

    private fun scan() {
        if (checkSelfPermission(Manifest.permission.CAMERA) == PackageManager.PERMISSION_GRANTED) {
            startScanning()
        } else {
            requestPermissions(arrayOf(Manifest.permission.CAMERA), CAMERA_ASKED)
        }
    }

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode != CAMERA_ASKED) return
        if (grantResults.firstOrNull() == PackageManager.PERMISSION_GRANTED) startScanning() else say(getString(R.string.pair_no_camera))
    }

    private fun startScanning() {
        say(null)
        show(scanning, getText(R.string.pair_scan_hint))
        looking = true
        @Suppress("DEPRECATION")
        val turned = windowManager.defaultDisplay.rotation
        val scanner = Scanner(
            camera, turned,
            read = { text ->
                val link = usable(text)
                if (link != null) {
                    looking = false
                    stopScanning()
                    pair(Endpoint(link.host, link.port, link.certificate), Proof.Secret(link.secret), found = null)
                }
                link != null
            },
            failed = {
                looking = false
                stopScanning()
                goBack(getString(R.string.pair_no_camera))
            },
        )
        this.scanner = scanner
        scanner.start()
    }

    private fun stopScanning() {
        scanner?.stop()
        scanner = null
    }

    // MARK: With the typed code

    private fun typed() {
        val digits = code.text.toString().trim()
        if (!Proof.isCode(digits)) {
            lacks(getString(R.string.pair_code_needed))
            return
        }
        val byAddress = byHand.visibility == View.VISIBLE && address.text.isNotBlank()
        if (byAddress) {
            val host = address.text.toString().trim()
            val number = port.text.toString().trim().toIntOrNull()
            if (!HomeNetwork.allows(host) || number == null || number !in 1..65_535) {
                lacks(getString(R.string.pair_address_needed))
                return
            }
            pair(Endpoint(host, number, null), Proof.Code(digits), found = null)
            return
        }
        val helper = Whereabouts.picked(shownHelpers, chosen)
        if (helper == null) {
            // The code alone does not say which Mac it is for.
            val scans = packageManager.hasSystemFeature(PackageManager.FEATURE_CAMERA_ANY)
            lacks(
                if (shownHelpers.isNotEmpty()) getString(R.string.pair_pick_helper)
                else getString(if (scans) R.string.pair_none_found else R.string.pair_none_found_no_camera, getString(R.string.pair_same_network)),
            )
            return
        }
        pair(Endpoint(helper.host, helper.port, null), Proof.Code(digits), found = helper)
    }

    /** Says what the fields lack. The words stand at the top of the page, which a phone has out of sight by the time Pair is tapped. */
    private fun lacks(words: String) {
        say(words)
        status.post { status.requestRectangleOnScreen(Rect(0, 0, status.width, status.height)) }
    }

    // MARK: The pairing itself

    private fun pair(to: Endpoint, proof: Proof, found: Sighting?) {
        abandon()
        say(null)
        val called = name.text.toString().trim().ifEmpty { Build.MODEL.orEmpty() }
        val made = Making(controller.pairingLine(to), to, proof, found, called)
        made.attempt = PairingAttempt(made.line, controller.timer, proof, called) { made.came(it) }
        follow(made)
        made.attempt.start()
    }

    /** Has this screen show a pairing that is under way, and be told what becomes of it. */
    private fun follow(made: Making) {
        making = made
        made.came = { came(made, it) }
        show(working, getText(R.string.pair_working))
    }

    private fun came(made: Making, result: PairingAttempt.Result) {
        val shown = made.line.shown
        making = null
        made.line.shutDown()
        when (result) {
            is PairingAttempt.Result.Paired -> paired(made, result, shown)
            // The helper answers a wrong code, a used one and a late one alike, so that a guess learns nothing.
            is PairingAttempt.Result.Refused ->
                goBack(if (result.code == Errors.UNAUTHORIZED) "${result.message} ${getString(R.string.pair_refused_hint)}" else result.message)
            is PairingAttempt.Result.Failed -> {
                val why = result.why ?: HelperLine.CANNOT_BE_REACHED
                // Where nothing more is known, the network is the first thing to look at.
                goBack(if (why == HelperLine.CANNOT_BE_REACHED) "$why ${getString(R.string.pair_same_network)}" else why)
            }
        }
    }

    private fun paired(made: Making, result: PairingAttempt.Result.Paired, shown: Fingerprint?) {
        val to = made.to
        val certificate = to.certificate
        if (certificate != null && made.proof is Proof.Secret) {
            // The QR code named the certificate and the connection took no other: this is the helper.
            keep(Vault.Pairing(result.helper, certificate, to.host, to.port, result.token, made.called, result.handset))
            return
        }
        // The helper has taken the code, so it pairs nobody any more, whatever comes of this.
        code.text = null
        // By a typed code the connection took whatever certificate it was shown.
        if (shown == null) {
            goBack(getString(R.string.pair_no_certificate))
            return
        }
        val found = made.found
        if (found?.id != null && !found.id.equals(shown.id, ignoreCase = true)) {
            goBack(getString(R.string.pair_not_the_found))
            return
        }
        // Only a person comparing the two numbers can say that what answered is their Mac.
        ask(Asked.Check(Vault.Pairing(result.helper, shown, to.host, to.port, result.token, made.called, result.handset)))
    }

    private fun keep(pairing: Vault.Pairing) {
        if (!controller.keep(pairing)) {
            goBack(getString(R.string.pair_not_kept))
            return
        }
        startActivity(Intent(this, NowPlayingActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP))
        finish()
    }

    /** Lets go of a pairing's connection, made or not. */
    private fun abandon() {
        val made = making ?: return
        making = null
        made.attempt.cancel()
        made.line.shutDown()
    }

    /** Puts one of the four in the place of the others. Its name is read out where the screen is. */
    private fun show(panel: View, name: CharSequence = getText(R.string.pair_title)) {
        asked = null
        if (panel.visibility == View.VISIBLE) return
        // The fields are on the first alone, and a keyboard that stayed would lie over the answers to a question.
        if (panel !== choose) hideKeyboard()
        for (one in listOf(choose, scanning, confirm, working)) one.visibility = if (one === panel) View.VISIBLE else View.GONE
        page.becomes(name)
    }

    private fun hideKeyboard() {
        (getSystemService(Context.INPUT_METHOD_SERVICE) as? InputMethodManager)?.hideSoftInputFromWindow(page.windowToken, 0)
    }

    /** Back to the two ways to pair, with why. A screen reader has that as the name of the page, and not from its own line as well. */
    private fun goBack(why: String) {
        say(why, readOut = false)
        show(choose, why)
    }

    private fun say(words: String?, readOut: Boolean = true) {
        status.accessibilityLiveRegion = if (readOut) View.ACCESSIBILITY_LIVE_REGION_ASSERTIVE else View.ACCESSIBILITY_LIVE_REGION_NONE
        status.text = words
        status.visibility = if (words == null) View.GONE else View.VISIBLE
    }

    private companion object {
        const val CAMERA_ASKED = 1
        const val LOOKING = "looking"
        const val CHOSEN = "chosen"
        const val LATE = "late"
        const val BY_HAND = "byHand"
        const val SAID = "said"

        /** How long the app has then looked, in milliseconds. A helper that is there is seen within a second or two. */
        const val LATE_AFTER = 9_000L
    }
}
