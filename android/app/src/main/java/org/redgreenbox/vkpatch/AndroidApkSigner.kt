package org.redgreenbox.vkpatch

import com.android.apksig.ApkSigner
import com.android.apksig.ApkVerifier
import java.io.File
import java.nio.file.Files
import java.nio.file.StandardOpenOption
import java.security.KeyStore
import java.security.MessageDigest
import java.security.PrivateKey
import java.security.cert.X509Certificate
import java.util.Locale

/** Direct use of Google's signing library, not the command-line main(). */
internal object AndroidApkSigner {
    private const val ALIAS = "vkpatch"

    data class Verified(val certificates: List<String>, val v1: Boolean, val v2: Boolean, val v3: Boolean) {
        fun report(): String = buildString {
            appendLine("Verifies")
            appendLine("Verified using v1 scheme (JAR signing): $v1")
            appendLine("Verified using v2 scheme (APK Signature Scheme v2): $v2")
            appendLine("Verified using v3 scheme (APK Signature Scheme v3): $v3")
            appendLine("Number of signers: " + certificates.size)
            certificates.forEachIndexed { index, digest ->
                appendLine("Signer #"+(index+1)+" certificate SHA-256 digest: "+digest)
            }
        }
    }

    private fun fingerprint(certificate: X509Certificate): String =
        MessageDigest.getInstance("SHA-256").digest(certificate.encoded)
            .joinToString("") { "%02x".format(Locale.ROOT, it.toInt() and 255) }

    fun verify(input: File): Verified {
        require(input.isFile)
        // Do not override the APK's declared minimum platform version.
        val result = ApkVerifier.Builder(input).build().verify()
        check(result.isVerified) {
            "Подпись APK не подтверждена: " + result.errors.joinToString("; ").take(4096)
        }
        val certificates = result.signerCertificates.map(::fingerprint)
        require(certificates.size in 1..32 && certificates.toSet().size == certificates.size)
        return Verified(certificates, result.isVerifiedUsingV1Scheme,
            result.isVerifiedUsingV2Scheme, result.isVerifiedUsingV3Scheme)
    }

    private fun readKey(store: File): KeyStore.PrivateKeyEntry {
        require(store.isFile && store.length() in 1..1024L*1024)
        val password = "android".toCharArray()
        try {
            val keys = KeyStore.getInstance("PKCS12")
            store.inputStream().use { keys.load(it,password) }
            val entry = keys.getEntry(ALIAS,KeyStore.PasswordProtection(password))
            require(entry is KeyStore.PrivateKeyEntry) { "Не найден закрытый ключ vkpatch" }
            return entry
        } finally { password.fill('\u0000') }
    }

    fun sign(input: File, output: File, store: File): Verified {
        val key = readKey(store)
        return signWithKey(input,output,key.privateKey,key.certificateChain.map {
            it as? X509Certificate ?: error("Ожидается сертификат X.509")
        })
    }

    internal fun signWithKey(input: File, output: File, privateKey: PrivateKey,
                             certificates: List<X509Certificate>): Verified {
        require(input.isFile && !output.exists() && input.canonicalFile != output.canonicalFile)
        require(certificates.isNotEmpty())
        val expected = fingerprint(certificates.first())
        // A signed APK cannot be aligned afterwards without invalidating the signature.
        AndroidArchiveTools.verify(input)
        AndroidZipAlign.check(input)
        val signer = ApkSigner.SignerConfig.Builder(ALIAS,privateKey,certificates).build()
        var created = false
        try {
            Files.newOutputStream(output.toPath(),StandardOpenOption.CREATE_NEW,StandardOpenOption.WRITE).use { created = true }
            ApkSigner.Builder(listOf(signer))
                .setInputApk(input)
                .setOutputApk(output)
                .setV1SigningEnabled(true)
                .setV2SigningEnabled(true)
                .setV3SigningEnabled(true)
                .setV4SigningEnabled(false)
                .setOtherSignersSignaturesPreserved(false)
                .setAlignmentPreserved(true)
                .setLibraryPageAlignmentBytes(16384)
                .build().sign()
            val verified = verify(output)
            // The verifier can skip v2 when the manifest's minimum SDK is 28+.
            // Verify applicable platform schemes, not an irrelevant lower API.
            check((verified.v2 || verified.v3) && verified.certificates == listOf(expected)) {
                "Схемы подписи или сертификат не соответствуют локальному ключу"
            }
            AndroidZipAlign.check(output)
            AndroidArchiveTools.verify(output)
            return verified
        } catch (e: Throwable) {
            if (created) output.delete()
            throw e
        }
    }
}
