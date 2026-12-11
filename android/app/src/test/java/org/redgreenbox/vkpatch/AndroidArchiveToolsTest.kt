package org.redgreenbox.vkpatch

import java.io.File
import java.nio.file.Files
import java.util.zip.CRC32
import java.util.zip.ZipEntry
import java.util.zip.ZipOutputStream
import java.util.zip.ZipFile
import org.junit.Assert.*
import org.junit.Test

class AndroidArchiveToolsTest {
    private fun temp(block: (File) -> Unit) {
        val root = Files.createTempDirectory("vkpatch-zip-test").toFile()
        try { block(root) } finally { root.deleteRecursively() }
    }

    private fun stored(file: File, name: String, data: ByteArray) {
        val checksum = CRC32().apply { update(data) }.value
        ZipOutputStream(file.outputStream()).use { zip ->
            val entry = ZipEntry(name).apply {
                method = ZipEntry.STORED
                size = data.size.toLong()
                compressedSize = size
                crc = checksum
            }
            zip.putNextEntry(entry)
            zip.write(data)
            zip.closeEntry()
        }
    }

    @Test fun validatesAndRejectsBadCRC() = temp { root ->
        val apk = File(root, "sample.apk")
        stored(apk, "payload", byteArrayOf(21, 22, 23, 24))
        assertEquals(1, AndroidArchiveTools.verify(apk))
        val bytes = apk.readBytes()
        // Local header 30 bytes + 7-byte entry name, no extra field.
        val name = (bytes[26].toInt() and 255) or ((bytes[27].toInt() and 255) shl 8)
        val extra = (bytes[28].toInt() and 255) or ((bytes[29].toInt() and 255) shl 8)
        val offset = 30 + name + extra
        bytes[offset] = (bytes[offset].toInt() xor 1).toByte()
        apk.writeBytes(bytes)
        assertThrows(IllegalArgumentException::class.java) { AndroidArchiveTools.verify(apk) }
    }

    @Test fun parallelCRCMatchesSerialAndRejectsDamage() = temp { root ->
        val apk = File(root,"parallel.apk")
        val data = ByteArray(5*1024*1024) { (it % 239).toByte() }
        ZipOutputStream(apk.outputStream()).use { zip ->
            repeat(4) { index ->
                zip.putNextEntry(ZipEntry("entry"+index).apply {
                    method = ZipEntry.STORED
                    size = data.size.toLong()
                    compressedSize = size
                    crc = CRC32().apply { update(data) }.value
                })
                zip.write(data); zip.closeEntry()
            }
        }
        assertEquals(4,AndroidArchiveTools.verify(apk,1))
        assertEquals(4,AndroidArchiveTools.verify(apk,4))
        java.io.RandomAccessFile(apk,"rw").use { f ->
            f.seek(30+6L+1024); val before = f.readUnsignedByte()
            f.seek(30+6L+1024); f.write(before xor 1)
        }
        assertThrows(IllegalArgumentException::class.java) { AndroidArchiveTools.verify(apk,4) }
    }

    @Test fun rejectsUnsafeArchiveName() = temp { root ->
        val apk = File(root, "bad.apk")
        stored(apk, "../escape", byteArrayOf(1))
        assertThrows(IllegalArgumentException::class.java) { AndroidArchiveTools.verify(apk) }
    }

    @Test fun packsStoredMembersWithoutOverwriting() = temp { root ->
        val base = File(root, "base.apk").apply { writeBytes(byteArrayOf(1,2,3)) }
        val split = File(root, "config.arm64.apk").apply { writeBytes(byteArrayOf(4,5)) }
        val output = File(root, "result.apks")
        AndroidArchiveTools.pack(output, listOf(base, split))
        assertEquals(2, AndroidArchiveTools.verify(output))
        ZipFile(output).use { zip ->
            assertEquals(ZipEntry.STORED, zip.getEntry("base.apk").method)
            assertArrayEquals(base.readBytes(), zip.getInputStream(zip.getEntry("base.apk")).use { it.readBytes() })
        }
        val before = output.readBytes()
        assertThrows(java.nio.file.FileAlreadyExistsException::class.java) {
            AndroidArchiveTools.pack(output, listOf(base))
        }
        assertArrayEquals(before, output.readBytes())
        val duplicate = File(root, "other").apply { mkdir() }.resolve("BASE.apk").apply { writeBytes(byteArrayOf(1)) }
        assertThrows(IllegalArgumentException::class.java) {
            AndroidArchiveTools.pack(File(root, "duplicate.apks"), listOf(base, duplicate))
        }
        assertFalse(File(root, "duplicate.apks").exists())
    }
}
