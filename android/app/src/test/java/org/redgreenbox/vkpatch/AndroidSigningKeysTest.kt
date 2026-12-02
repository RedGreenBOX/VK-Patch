package org.redgreenbox.vkpatch

import java.io.File
import java.nio.file.Files
import java.nio.file.attribute.PosixFilePermissions
import java.security.interfaces.RSAPublicKey
import java.security.cert.X509Certificate
import org.junit.Assert.*
import org.junit.Test

class AndroidSigningKeysTest {
    @Test fun generatesValidPrivateKeyAndRefusesReplacement() {
        val root = Files.createTempDirectory("vkpatch-key-test").toFile()
        try {
            val store = File(root,"local-test.p12")
            AndroidSigningKeys.generate(store)
            val first = AndroidSigningKeys.read(store)
            val cert = first.certificate as X509Certificate
            assertEquals(2048,(cert.publicKey as RSAPublicKey).modulus.bitLength())
            cert.verify(cert.publicKey)
            cert.checkValidity()
            assertEquals(PosixFilePermissions.fromString("rw-------"),Files.getPosixFilePermissions(store.toPath()))
            val saved = store.readBytes()
            assertThrows(IllegalArgumentException::class.java) { AndroidSigningKeys.generate(store) }
            assertArrayEquals(saved,store.readBytes())
            assertArrayEquals(cert.encoded,AndroidSigningKeys.read(store).certificate.encoded)
            val other = File(root,"other.p12")
            AndroidSigningKeys.generate(other)
            assertFalse(cert.encoded.contentEquals(AndroidSigningKeys.read(other).certificate.encoded))
        } finally { root.deleteRecursively() }
    }

    @Test fun rejectsCorruptKeyWithoutRegeneratingIt() {
        val root = Files.createTempDirectory("vkpatch-key-bad").toFile()
        try {
            val store = File(root,"local-test.p12").apply { writeBytes(byteArrayOf(1,2,3)) }
            assertThrows(Exception::class.java) { AndroidSigningKeys.read(store) }
            assertThrows(IllegalArgumentException::class.java) { AndroidSigningKeys.generate(store) }
            assertArrayEquals(byteArrayOf(1,2,3),store.readBytes())
        } finally { root.deleteRecursively() }
    }
}
