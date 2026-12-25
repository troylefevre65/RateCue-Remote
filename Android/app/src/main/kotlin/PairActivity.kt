// SPDX-License-Identifier: GPL-3.0-only
package org.ratecue.remote

import android.Manifest
import android.app.Activity
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import android.os.Bundle
import android.view.TextureView
import android.view.View
import android.view.ViewGroup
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
    private var attempt: PairingAttempt? = null
    private var line: HelperLine? = null
    private var shownHelpers: List<Sighting> = emptyList()
    private var chosen: String? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        dress()
        super.onCreate(savedInstanceState)
        // A large tablet on its side has the height for the camera's picture under the words, as a phone held upright has.
        val views = if (onTablet) layoutInflater.cloneInContext(roomed(windowRoom)) else layoutInflater
        setContentView(views.inflate(R.layout.pair, findViewById<ViewGroup>(android.R.id.content), false))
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
        camera = findViewById(R.id.camera)
        confirmTitle = findViewById(R.id.confirm_title)
        confirmText = findViewById(R.id.confirm_text)
        confirmNumber = findViewById(R.id.confirm_number)
        confirmYes = findViewById(R.id.confirm_yes)
        confirmNo = findViewById(R.id.confirm_no)

        // What the Mac's list of handsets will call this one, until the listener says otherwise.
        name.setText(controller.pairing?.handsetName?.takeIf { it.isNotBlank() } ?: Build.MODEL.orEmpty().take(Request.LONGEST_NAME))

        findViewById<View>(R.id.scan).setOnClickListener { scan() }
        findViewById<View>(R.id.stop_scanning).setOnClickListener {
            looking = false
            stopScanning()
            show(choose)
        }
        findViewById<View>(R.id.go).setOnClickListener { typed() }
        findViewById<View>(R.id.by_hand_toggle).setOnClickListener {
            byHand.visibility = if (byHand.visibility == View.VISIBLE) View.GONE else View.VISIBLE
        }
        helpers.setOnCheckedChangeListener { group, id -> chosen = (group.findViewById<View>(id)?.tag as? Sighting)?.name ?: chosen }

        show(choose)
        looking = savedInstanceState?.getBoolean(LOOKING) == true
        if (savedInstanceState == null) opened(intent)
    }

    override fun onSaveInstanceState(outState: Bundle) {
        super.onSaveInstanceState(outState)
        outState.putBoolean(LOOKING, looking)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        opened(intent)
    }

    /** Opened by a pairing link that another app read. Nothing is sent until the person has said so. */
    private fun opened(intent: Intent?) {
        val text = intent?.takeIf { it.action == Intent.ACTION_VIEW }?.data?.toString() ?: return
        val link = usable(text) ?: return
        confirmTitle.setText(R.string.pair_confirm_link_title)
        confirmText.text = getString(R.string.pair_confirm_link, link.host, link.port)
        confirmNumber.visibility = View.GONE
        confirmYes.setText(R.string.pair_go)
        confirmNo.setText(R.string.cancel)
        confirmYes.setOnClickListener { pair(Endpoint(link.host, link.port, link.certificate), Proof.Secret(link.secret), found = null) }
        confirmNo.setOnClickListener { show(choose) }
        show(confirm)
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
        changed()
        if (looking && scanner == null) scan()
    }

    override fun onStop() {
        super.onStop()
        stopScanning()
        if (attempt != null) {
            // A pairing left half made is not finished behind the listener's back.
            abandon()
            show(choose)
        }
        controller.unwatch(this)
        controller.hidden()
    }

    /** The helpers Bonjour shows have changed. */
    override fun changed() {
        val found = controller.helpers.filter { HomeNetwork.allows(it.host) }.sortedBy { it.name }
        if (found == shownHelpers) return
        shownHelpers = found
        helpers.removeAllViews()
        helpersLabel.setText(if (found.isEmpty()) R.string.pair_looking else R.string.pair_helper_label)
        if (found.size == 1 && chosen == null) chosen = found[0].name
        for (helper in found) {
            val button = RadioButton(this)
            button.id = View.generateViewId()
            button.text = getString(R.string.pair_helper_entry, helper.name, helper.host)
            button.tag = helper
            button.textSize = 18f
            button.minHeight = (56 * resources.displayMetrics.density).toInt()
            helpers.addView(button)
            if (helper.name == chosen) helpers.check(button.id)
        }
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
        show(scanning)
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
                show(choose)
                say(getString(R.string.pair_no_camera))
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
            say(getString(R.string.pair_code_needed))
            return
        }
        val byAddress = byHand.visibility == View.VISIBLE && address.text.isNotBlank()
        if (byAddress) {
            val host = address.text.toString().trim()
            val number = port.text.toString().trim().toIntOrNull()
            if (!HomeNetwork.allows(host) || number == null || number !in 1..65_535) {
                say(getString(R.string.pair_address_needed))
                return
            }
            pair(Endpoint(host, number, null), Proof.Code(digits), found = null)
            return
        }
        val helper = shownHelpers.firstOrNull { it.name == chosen }
        if (helper == null) {
            say(getString(R.string.pair_pick_helper))
            return
        }
        pair(Endpoint(helper.host, helper.port, null), Proof.Code(digits), found = helper)
    }

    // MARK: The pairing itself

    private fun pair(to: Endpoint, proof: Proof, found: Sighting?) {
        abandon()
        say(null)
        show(working)
        val called = name.text.toString().trim().ifEmpty { Build.MODEL.orEmpty() }
        val line = controller.pairingLine(to)
        this.line = line
        val attempt = PairingAttempt(line, controller.timer, proof, called) { result ->
            val shown = line.shown
            this.attempt = null
            abandon()
            when (result) {
                is PairingAttempt.Result.Paired -> paired(to, proof, found, called, result, shown)
                is PairingAttempt.Result.Refused -> {
                    // The helper answers a wrong code, a used one and a late one alike, so that a guess learns nothing.
                    say(if (result.code == Errors.UNAUTHORIZED) "${result.message} ${getString(R.string.pair_refused_hint)}" else result.message)
                    show(choose)
                }
                is PairingAttempt.Result.Failed -> {
                    say(result.why ?: getString(R.string.pair_unreachable))
                    show(choose)
                }
            }
        }
        this.attempt = attempt
        attempt.start()
    }

    private fun paired(to: Endpoint, proof: Proof, found: Sighting?, called: String, result: PairingAttempt.Result.Paired, shown: Fingerprint?) {
        val certificate = to.certificate
        if (certificate != null && proof is Proof.Secret) {
            // The QR code named the certificate and the connection took no other: this is the helper.
            keep(Vault.Pairing(result.helper, certificate, to.host, to.port, result.token, called, result.handset))
            return
        }
        // By a typed code the connection took whatever certificate it was shown.
        if (shown == null) {
            say(getString(R.string.pair_no_certificate))
            show(choose)
            return
        }
        if (found?.id != null && !found.id.equals(shown.id, ignoreCase = true)) {
            say(getString(R.string.pair_not_the_found))
            show(choose)
            return
        }
        // Only a person comparing the two numbers can say that what answered is their Mac.
        confirmTitle.setText(R.string.pair_check_title)
        confirmText.setText(R.string.pair_check_text)
        confirmNumber.text = shown.checkNumber
        confirmNumber.contentDescription = shown.checkNumber.toCharArray().joinToString(" ")
        confirmNumber.visibility = View.VISIBLE
        confirmYes.setText(R.string.pair_check_same)
        confirmNo.setText(R.string.pair_check_differs)
        confirmYes.setOnClickListener { keep(Vault.Pairing(result.helper, shown, to.host, to.port, result.token, called, result.handset)) }
        confirmNo.setOnClickListener {
            say(getString(R.string.pair_check_failed))
            show(choose)
        }
        show(confirm)
    }

    private fun keep(pairing: Vault.Pairing) {
        if (!controller.keep(pairing)) {
            say(getString(R.string.pair_not_kept))
            show(choose)
            return
        }
        startActivity(Intent(this, NowPlayingActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP))
        finish()
    }

    /** Lets go of a pairing's connection, made or not. */
    private fun abandon() {
        attempt?.cancel()
        attempt = null
        line?.shutDown()
        line = null
    }

    private fun show(panel: View) {
        for (one in listOf(choose, scanning, confirm, working)) one.visibility = if (one === panel) View.VISIBLE else View.GONE
    }

    private fun say(words: String?) {
        status.text = words
        status.visibility = if (words == null) View.GONE else View.VISIBLE
    }

    private companion object {
        const val CAMERA_ASKED = 1
        const val LOOKING = "looking"
    }
}
