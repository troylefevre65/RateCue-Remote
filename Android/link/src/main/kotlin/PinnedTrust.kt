// SPDX-License-Identifier: GPL-3.0-only
package org.ratecue.remote.link

import org.ratecue.remote.core.Fingerprint
import org.ratecue.remote.core.TypedCode
import java.security.cert.CertificateException
import java.security.cert.X509Certificate
import javax.net.ssl.HostnameVerifier
import javax.net.ssl.SSLContext
import javax.net.ssl.SSLPeerUnverifiedException
import javax.net.ssl.SSLSocketFactory
import javax.net.ssl.X509TrustManager

/**
 * Whom a connection takes for the helper. No certificate authority is asked: the helper's
 * certificate is its own and nobody signed it. A handset knows it by one thing, its SHA-256.
 *
 * The certificate's dates are not checked. The fingerprint already says exactly which certificate
 * this is, and a phone kept as a remote may have no internet to set its clock by, so a date check
 * could only lock the listener out.
 */
sealed class HelperTrust : X509TrustManager {
    /** The certificate the last connection was shown and took. */
    @Volatile
    var shown: Fingerprint? = null
        protected set

    /** Throws unless this certificate may be taken for the helper's. */
    protected abstract fun judge(certificate: Fingerprint)

    override fun checkServerTrusted(chain: Array<out X509Certificate>?, authType: String?) {
        val first = chain?.firstOrNull() ?: throw CertificateException("The helper showed no certificate.")
        val certificate = Fingerprint.of(first.encoded)
        judge(certificate)
        shown = certificate
    }

    /**
     * Android asks through this form when it has the host's name. The name plays no part: the
     * helper's address changes with the network, and its certificate does not.
     */
    @Suppress("unused")
    fun checkServerTrusted(chain: Array<out X509Certificate>?, authType: String?, host: String?): List<X509Certificate> {
        checkServerTrusted(chain, authType)
        return chain.orEmpty().toList()
    }

    override fun checkClientTrusted(chain: Array<out X509Certificate>?, authType: String?) {
        throw CertificateException("This is not a server.")
    }

    override fun getAcceptedIssuers(): Array<X509Certificate> = emptyArray()

    /** A socket factory whose TLS connections ask this trust and nothing else. */
    fun socketFactory(): SSLSocketFactory {
        val context = SSLContext.getInstance("TLS")
        context.init(null, arrayOf(this), null)
        return context.socketFactory
    }

    /**
     * Stands where the check of the certificate's name would be. The name means nothing here, so
     * the certificate itself is judged a second time.
     */
    fun hostnameVerifier(): HostnameVerifier = HostnameVerifier { _, session ->
        try {
            val first = session.peerCertificates.firstOrNull() as? X509Certificate ?: return@HostnameVerifier false
            judge(Fingerprint.of(first.encoded))
            true
        } catch (_: SSLPeerUnverifiedException) {
            false
        } catch (_: CertificateException) {
            false
        }
    }

    companion object {
        const val NOT_THE_HELPER = "This is not the certificate of the paired helper."
        const val NOT_NAMED = "This is not the certificate that the typed digits name."
    }
}

/** Takes one certificate and no other: the helper's, known by its SHA-256 since pairing. */
class PinnedTrust(private val helper: Fingerprint) : HelperTrust() {
    override fun judge(certificate: Fingerprint) {
        if (certificate != helper) throw CertificateException(NOT_THE_HELPER)
    }
}

/** Takes the certificate that the twelve typed digits name, and no other. This is for pairing: the helper is not known by its SHA-256 yet. */
class NamedTrust(private val typed: TypedCode) : HelperTrust() {
    override fun judge(certificate: Fingerprint) {
        if (!typed.fits(certificate)) throw CertificateException(NOT_NAMED)
    }
}

/**
 * Takes whatever certificate it is shown, and remembers which. This is for pairing by six typed
 * digits and for nothing else: the handset has no way of its own to know the helper then, so a
 * person compares the check number of [shown] with the one on the Mac before the pairing is kept.
 */
class UnprovenTrust : HelperTrust() {
    override fun judge(certificate: Fingerprint) = Unit
}
