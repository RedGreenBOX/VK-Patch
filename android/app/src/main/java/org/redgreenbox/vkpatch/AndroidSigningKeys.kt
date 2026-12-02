package org.redgreenbox.vkpatch

import org.bouncycastle.asn1.x500.X500Name
import org.bouncycastle.cert.jcajce.JcaX509v3CertificateBuilder
import org.bouncycastle.operator.jcajce.JcaContentSignerBuilder
import java.io.ByteArrayInputStream
import java.io.File
import java.io.FileOutputStream
import java.math.BigInteger
import java.nio.file.Files
import java.nio.file.attribute.PosixFilePermissions
import java.security.KeyPairGenerator
import java.security.KeyStore
import java.security.SecureRandom
import java.security.Signature
import java.security.cert.CertificateFactory
import java.security.cert.X509Certificate
import java.util.Date

/** Private software signing key. Never changes the app's registered JCA providers. */
internal object AndroidSigningKeys {
    private const val ALIAS = "vkpatch"

    fun read(store: File): KeyStore.PrivateKeyEntry {
        require(store.isFile && store.length() in 1..1024L*1024)
        val password = "android".toCharArray()
        try {
            val keys = KeyStore.getInstance("PKCS12")
            store.inputStream().use { keys.load(it,password) }
            val entry = keys.getEntry(ALIAS,KeyStore.PasswordProtection(password))
            require(entry is KeyStore.PrivateKeyEntry) { "Не найден закрытый ключ vkpatch" }
            val cert = entry.certificate as? X509Certificate ?: error("Ожидается X.509")
            require(entry.privateKey.algorithm == "RSA" && cert.publicKey.algorithm == "RSA")
            cert.checkValidity()
            // Check that the private key actually belongs to the certificate.
            val challenge = "VK-Patch local signing key".encodeToByteArray()
            val signing = Signature.getInstance("SHA256withRSA")
            signing.initSign(entry.privateKey); signing.update(challenge)
            val signature = signing.sign()
            signing.initVerify(cert.publicKey); signing.update(challenge)
            check(signing.verify(signature)) { "Ключ не соответствует сертификату" }
            return entry
        } finally { password.fill('\u0000') }
    }

    /** Core supplies a fresh UUID.p12 path; core handles final atomic publication. */
    fun generate(store: File) {
        require(!store.exists() && store.parentFile?.isDirectory == true)
        val random = SecureRandom()
        val pair = KeyPairGenerator.getInstance("RSA").apply { initialize(2048,random) }.generateKeyPair()
        val name = X500Name("CN=Local APK Test")
        val now = System.currentTimeMillis()
        val serial = BigInteger(128,random).setBit(127)
        val holder = JcaX509v3CertificateBuilder(name,serial,Date(now-60000L),
            Date(now+10000L*24*60*60*1000),name,pair.public)
            .build(JcaContentSignerBuilder("SHA256withRSA").build(pair.private))
        val certificate = CertificateFactory.getInstance("X.509")
            .generateCertificate(ByteArrayInputStream(holder.encoded)) as X509Certificate
        certificate.verify(pair.public)
        val password = "android".toCharArray()
        var created = false
        try {
            val keys = KeyStore.getInstance("PKCS12")
            keys.load(null,password)
            keys.setKeyEntry(ALIAS,pair.private,password,arrayOf(certificate))
            Files.createFile(store.toPath(),PosixFilePermissions.asFileAttribute(PosixFilePermissions.fromString("rw-------")))
            created = true
            FileOutputStream(store).use { stream ->
                keys.store(stream,password)
                stream.fd.sync()
            }
            read(store)
        } catch (e: Throwable) {
            if (created) store.delete()
            throw e
        } finally { password.fill('\u0000') }
    }
}
