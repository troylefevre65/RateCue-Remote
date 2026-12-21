// SPDX-License-Identifier: GPL-3.0-only
package org.ratecue.remote

import android.annotation.SuppressLint
import android.content.Context
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import android.util.Base64
import org.ratecue.remote.core.Fingerprint
import java.security.KeyStore
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec

/**
 * The phone's protected storage for the pairing: which helper, by its certificate's SHA-256, and
 * this handset's token.
 *
 * The token is what lets a device act as this handset, so it is kept encrypted, under a key that
 * the phone's key store made and does not give out. The app's files are not backed up, and the key
 * would not go with them if they were. The rest is no secret: the certificate's SHA-256 is what
 * the helper advertises, and the address is where it was last found.
 */
class Vault(context: Context) {
    data class Pairing(
        /** The helper's name, as it gave it at pairing. */
        val helper: String,
        val certificate: Fingerprint,
        val host: String,
        val port: Int,
        val token: String,
        /** What the Mac's list calls this handset: its name, and its eight-digit identifier. */
        val handsetName: String,
        val handsetId: String,
    )

    private val kept = context.getSharedPreferences("pairing", Context.MODE_PRIVATE)

    /** True when a pairing is kept whose token the key store no longer opens. It has to be made again. */
    var unreadable = false
        private set

    /** The pairing, or null when there is none that can be read. */
    fun read(): Pairing? {
        unreadable = false
        val sealed = kept.getString("token", null) ?: return null
        val certificate = kept.getString("certificate", null)?.let(Fingerprint::parse)
        val host = kept.getString("host", null)
        val port = kept.getInt("port", 0)
        val token = try {
            open(sealed)
        } catch (_: Exception) {
            null
        }
        if (certificate == null || host == null || port !in 1..65_535 || token.isNullOrEmpty()) {
            unreadable = true
            return null
        }
        return Pairing(
            helper = kept.getString("helper", null).orEmpty(), certificate = certificate, host = host, port = port, token = token,
            handsetName = kept.getString("handsetName", null).orEmpty(), handsetId = kept.getString("handsetId", null).orEmpty(),
        )
    }

    /** Keeps a pairing in place of any other. False when the phone's key store would not seal the token. */
    fun keep(pairing: Pairing): Boolean {
        val sealed = try {
            seal(pairing.token)
        } catch (_: Exception) {
            return false
        }
        unreadable = false
        return kept.edit()
            .putString("helper", pairing.helper)
            .putString("certificate", pairing.certificate.hex)
            .putString("host", pairing.host)
            .putInt("port", pairing.port)
            .putString("token", sealed)
            .putString("handsetName", pairing.handsetName)
            .putString("handsetId", pairing.handsetId)
            .commit()
    }

    /** The helper was found at another address. Only the address changes. */
    fun moved(host: String, port: Int) {
        if (kept.contains("token")) kept.edit().putString("host", host).putInt("port", port).apply()
    }

    /** Forgets the helper: the token, the certificate and the key they were kept under. */
    @SuppressLint("ApplySharedPref")
    fun forget() {
        // Written at once: a token that is to be forgotten is not left to a later moment.
        kept.edit().clear().commit()
        unreadable = false
        try {
            KeyStore.getInstance(STORE).apply { load(null) }.deleteEntry(ALIAS)
        } catch (_: Exception) {
            // With the sealed token gone, a key left behind opens nothing.
        }
    }

    private fun key(make: Boolean): SecretKey? {
        val store = KeyStore.getInstance(STORE).apply { load(null) }
        (store.getKey(ALIAS, null) as? SecretKey)?.let { return it }
        if (!make) return null
        val maker = KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, STORE)
        maker.init(
            KeyGenParameterSpec.Builder(ALIAS, KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT)
                .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
                .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
                .setKeySize(256)
                .build(),
        )
        return maker.generateKey()
    }

    private fun seal(token: String): String {
        val cipher = Cipher.getInstance(CIPHER)
        cipher.init(Cipher.ENCRYPT_MODE, key(make = true))
        val sealed = cipher.doFinal(token.toByteArray(Charsets.UTF_8))
        return Base64.encodeToString(cipher.iv, Base64.NO_WRAP) + ":" + Base64.encodeToString(sealed, Base64.NO_WRAP)
    }

    private fun open(sealed: String): String {
        val parts = sealed.split(':')
        require(parts.size == 2)
        val cipher = Cipher.getInstance(CIPHER)
        cipher.init(Cipher.DECRYPT_MODE, key(make = false) ?: error("The key is gone."), GCMParameterSpec(128, Base64.decode(parts[0], Base64.NO_WRAP)))
        return String(cipher.doFinal(Base64.decode(parts[1], Base64.NO_WRAP)), Charsets.UTF_8)
    }

    private companion object {
        const val STORE = "AndroidKeyStore"
        const val ALIAS = "ratecue-remote-token"
        const val CIPHER = "AES/GCM/NoPadding"
    }
}
