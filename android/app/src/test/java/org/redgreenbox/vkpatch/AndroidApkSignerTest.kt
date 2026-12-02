package org.redgreenbox.vkpatch

import java.io.ByteArrayOutputStream
import java.io.File
import java.io.RandomAccessFile
import java.nio.file.Files
import java.util.zip.CRC32
import java.util.zip.ZipEntry
import java.util.zip.ZipOutputStream
import org.junit.Assert.*
import org.junit.Test

class AndroidApkSignerTest {
    private fun temp(block: (File) -> Unit) {
        val root = Files.createTempDirectory("vkpatch-sign-test").toFile()
        try { block(root) } finally { root.deleteRecursively() }
    }

    // Test fixture only: a tiny binary Android manifest with a valid string
    // pool and uses-sdk minSdkVersion, independent of production APK parsing.
    private fun manifest(minSdk: Int): ByteArray {
        fun h(n: Int) = byteArrayOf(n.toByte(), (n ushr 8).toByte())
        fun w(n: Int) = h(n) + h(n ushr 16)
        fun chunk(type: Int, header: Int, payload: ByteArray) =
            h(type) + h(header) + w(payload.size+8) + payload
        val strings = listOf("minSdkVersion","manifest","package","org.redgreenbox.fixture",
            "http://schemas.android.com/apk/res/android","android","uses-sdk","application")
        val offsets = ByteArrayOutputStream()
        val data = ByteArrayOutputStream()
        for (string in strings) {
            val bytes = string.encodeToByteArray()
            offsets.write(w(data.size()))
            data.write(byteArrayOf(string.length.toByte(),bytes.size.toByte()))
            data.write(bytes); data.write(0)
        }
        while (data.size()%4 != 0) data.write(0)
        val pool = chunk(1,28,w(strings.size)+w(0)+w(0x100)+w(28+offsets.size())+w(0)+offsets.toByteArray()+data.toByteArray())
        val head = w(1)+w(-1)
        fun attr(ns: Int, key: Int, type: Int, value: Int) =
            w(ns)+w(key)+w(if(type==3) value else -1)+h(8)+byteArrayOf(0,type.toByte())+w(value)
        fun start(name: Int, vararg attrs: ByteArray): ByteArray {
            var p = head+w(-1)+w(name)+h(20)+h(20)+h(attrs.size)+h(0)+h(0)+h(0)
            attrs.forEach { p += it }
            return chunk(0x102,16,p)
        }
        fun end(name: Int) = chunk(0x103,16,head+w(-1)+w(name))
        val body = pool+chunk(0x180,8,w(0x0101020c))+chunk(0x100,16,head+w(5)+w(4))+
            start(1,attr(-1,2,3,3))+start(6,attr(4,0,0x10,minSdk))+end(6)+
            start(7)+end(7)+end(1)+chunk(0x101,16,head+w(5)+w(4))
        return chunk(3,8,body)
    }
    private fun apk(file: File, minSdk: Int) {
        ZipOutputStream(file.outputStream()).use { zip ->
            val bytes = manifest(minSdk)
            zip.putNextEntry(ZipEntry("AndroidManifest.xml"))
            zip.write(bytes); zip.closeEntry()
            val library = ByteArray(32768) { (it % 239).toByte() }
            zip.putNextEntry(ZipEntry("lib/arm64-v8a/libfixture.so").apply {
                method = ZipEntry.STORED
                size = library.size.toLong()
                compressedSize = size
                crc = CRC32().apply { update(library) }.value
            })
            zip.write(library); zip.closeEntry()
        }
    }

    // Desktop JVM test setup only. Production Android never invokes keytool.
    private fun key(root: File): File {
        val store = File(root,"fixture.p12")
        val executable = if (System.getProperty("os.name").startsWith("Windows",true)) "keytool.exe" else "keytool"
        val tool = File(System.getProperty("java.home"),"bin/$executable")
        val process = ProcessBuilder(tool.path,"-genkeypair","-keystore",store.path,
            "-storetype","PKCS12","-storepass","android","-keypass","android",
            "-alias","vkpatch","-keyalg","RSA","-keysize","2048","-validity","30","-dname","CN=Fixture")
            .redirectErrorStream(true).start()
        val message = process.inputStream.bufferedReader().use { it.readText() }
        assertEquals(message,0,process.waitFor())
        return store
    }

    @Test fun signsAndVerifiesBothLegacyAndModernMinimumSdk() = temp { root ->
        val store = key(root)
        for (min in listOf(23,28)) {
            val raw = File(root,"raw-$min.apk")
            val aligned = File(root,"aligned-$min.apk")
            val signed = File(root,"signed-$min.apk")
            apk(raw,min)
            AndroidZipAlign.align(raw,aligned)
            val original = aligned.readBytes()
            val result = AndroidApkSigner.sign(aligned,signed,store)
            assertTrue(result.v2 || result.v3)
            assertEquals(1,result.certificates.size)
            assertEquals(64,result.certificates.single().length)
            assertEquals(result,AndroidApkSigner.verify(signed))
            assertTrue(result.report().contains("Number of signers: 1"))
            assertTrue(result.report().contains("Signer #1 certificate SHA-256 digest: "))
            AndroidZipAlign.check(signed)
            assertArrayEquals(original,aligned.readBytes())
            assertThrows(IllegalArgumentException::class.java) {
                AndroidApkSigner.sign(aligned,signed,store)
            }
            // Corrupt one byte of the signed stored library. The signing block
            // and certificate remain present but the content digest is invalid.
            RandomAccessFile(signed,"rw").use { f ->
                val marker = ByteArray(32) { it.toByte() }
                val all = ByteArray(f.length().toInt()); f.readFully(all)
                val pos = (0..all.size-marker.size).first { at ->
                    marker.indices.all { i -> all[at+i] == marker[i] }
                }
                f.seek(pos.toLong()); f.write(99)
            }
            assertThrows(Exception::class.java) { AndroidApkSigner.verify(signed) }
        }
    }

    @Test fun rejectsUnsignedAndMissingKeyWithoutPublishingOutput() = temp { root ->
        val raw = File(root,"raw.apk")
        val aligned = File(root,"aligned.apk")
        val output = File(root,"output.apk")
        apk(raw,28)
        AndroidZipAlign.align(raw,aligned)
        assertThrows(Exception::class.java) { AndroidApkSigner.verify(aligned) }
        assertThrows(IllegalArgumentException::class.java) {
            AndroidApkSigner.sign(aligned,output,File(root,"missing.p12"))
        }
        assertFalse(output.exists())
    }
}
