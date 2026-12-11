package org.redgreenbox.vkpatch

import java.io.File
import java.io.RandomAccessFile
import java.nio.file.Files
import java.util.zip.CRC32
import java.util.zip.ZipEntry
import java.util.zip.ZipFile
import java.util.zip.ZipOutputStream
import org.junit.Assert.*
import org.junit.Test

class AndroidZipAlignTest {
    private fun temp(block: (File) -> Unit) {
        val root = Files.createTempDirectory("vkpatch-align").toFile()
        try { block(root) } finally { root.deleteRecursively() }
    }

    private fun sample(file: File) {
        ZipOutputStream(file.outputStream()).use { zip ->
            val resource = ByteArray(31) { it.toByte() }
            val library = ByteArray(32768) { (it % 231).toByte() }
            for ((name, data) in listOf("res/raw/a" to resource, "lib/arm64-v8a/libtest.so" to library)) {
                zip.putNextEntry(ZipEntry(name).apply {
                    method = ZipEntry.STORED
                    size = data.size.toLong()
                    compressedSize = size
                    crc = CRC32().apply { update(data) }.value
                })
                zip.write(data)
                zip.closeEntry()
            }
            zip.putNextEntry(ZipEntry("classes.dex"))
            zip.write(ByteArray(8192) { (it % 37).toByte() })
            zip.closeEntry()
            zip.setComment("alignment test")
        }
    }

    private fun u16(f: RandomAccessFile): Int = f.readUnsignedByte() or (f.readUnsignedByte() shl 8)
    private fun u32(f: RandomAccessFile): Long = u16(f).toLong() or (u16(f).toLong() shl 16)
    private fun put32(f: RandomAccessFile, n: Long) {
        repeat(4) { f.write((n shr (it*8)).toInt() and 255) }
    }
    private data class Payload(val offset: Long, val bytes: ByteArray)
    private fun payloads(file: File): Map<String,Payload> = RandomAccessFile(file,"r").use { f ->
        // Independent local/central-directory lookup in our small fixtures.
        val end = (f.length()-22 downTo maxOf(0,f.length()-65557)).first {
            f.seek(it); u32(f) == 0x06054b50L
        }
        f.seek(end+10); val count = u16(f)
        f.seek(end+16); var cd = u32(f)
        val result = mutableMapOf<String,Payload>()
        repeat(count) {
            f.seek(cd+20); val compressed = u32(f).toInt()
            f.seek(cd+28); val nameSize = u16(f); val extraSize = u16(f); val commentSize = u16(f)
            f.seek(cd+42); val local = u32(f)
            val name = ByteArray(nameSize).also { f.readFully(it) }.decodeToString()
            f.seek(local+26); val localName = u16(f); val localExtra = u16(f)
            val data = local+30+localName+localExtra
            f.seek(data)
            result[name] = Payload(data,ByteArray(compressed).also { f.readFully(it) })
            cd += 46+nameSize+extraSize+commentSize
        }
        result
    }

    @Test fun alignsStoredPayloadsWithoutRecompressing() = temp { root ->
        val input = File(root,"in.apk")
        val output = File(root,"out.apk")
        sample(input)
        val original = input.readBytes()
        assertThrows(IllegalArgumentException::class.java) { AndroidZipAlign.check(input) }
        assertEquals(2,AndroidZipAlign.align(input,output))
        assertEquals(2,AndroidZipAlign.check(output))
        val before = payloads(input); val after = payloads(output)
        assertEquals(before.keys,after.keys)
        before.forEach { (name,payload) -> assertArrayEquals(payload.bytes,after.getValue(name).bytes) }
        assertEquals(0L,after.getValue("res/raw/a").offset % 4)
        assertEquals(0L,after.getValue("lib/arm64-v8a/libtest.so").offset % 16384)
        assertArrayEquals(original,input.readBytes())
        ZipFile(output).use { zip -> assertEquals("alignment test",zip.comment) }
        val again = File(root,"again.apk")
        AndroidZipAlign.align(output,again)
        assertArrayEquals(output.readBytes(),again.readBytes())
    }

    @Test fun composesRawEntriesWithReplacementsWithoutRecompression() = temp { root ->
        val original = File(root,"original.apk")
        val edited = File(root,"edited.zip")
        val output = File(root,"result.apk")
        sample(original)
        ZipOutputStream(edited.outputStream()).use { zip ->
            zip.putNextEntry(ZipEntry("new.txt"))
            zip.write("changed".encodeToByteArray()); zip.closeEntry()
        }
        val names = listOf("classes.dex","lib/arm64-v8a/libtest.so")
        val retained = ZipFile(original).use { zip ->
            names.associateWith { name -> zip.getEntry(name).let { it.size to it.crc } }
        }
        assertEquals(3,AndroidZipAlign.compose(original,edited,output,retained))
        val before = payloads(original); val after = payloads(output)
        assertEquals(setOf("classes.dex","lib/arm64-v8a/libtest.so","new.txt"),after.keys)
        for (name in names) assertArrayEquals(before.getValue(name).bytes,after.getValue(name).bytes)
        assertArrayEquals(payloads(edited).getValue("new.txt").bytes,after.getValue("new.txt").bytes)
        val aligned = File(root,"aligned.apk")
        AndroidZipAlign.align(output,aligned)
        assertEquals(3,AndroidArchiveTools.verify(aligned))
        val bad = File(root,"bad.apk")
        assertThrows(IllegalArgumentException::class.java) {
            AndroidZipAlign.compose(original,edited,bad,retained+("missing" to (0L to 0L)))
        }
        assertFalse(bad.exists())
    }

    @Test fun refusesExistingOutputAndCorruptLocalHeader() = temp { root ->
        val input = File(root,"in.apk")
        sample(input)
        val output = File(root,"out.apk").apply { writeText("keep") }
        assertThrows(IllegalArgumentException::class.java) { AndroidZipAlign.align(input,output) }
        assertEquals("keep",output.readText())
        RandomAccessFile(input,"rw").use { f -> f.seek(8); f.write(8) }
        assertThrows(IllegalArgumentException::class.java) { AndroidZipAlign.check(input) }
    }

    @Test fun checksSignedLayoutWithoutModifyingAndDropsBlockBeforeResigning() = temp { root ->
        val input = File(root,"in.apk")
        val aligned = File(root,"aligned.apk")
        sample(input)
        AndroidZipAlign.align(input,aligned)
        val signedLayout = File(root,"with-block.apk")
        val bytes = aligned.readBytes()
        val end = bytes.size - 22 - "alignment test".length
        val cd = (0..3).fold(0) { n,i -> n or ((bytes[end+16+i].toInt() and 255) shl (i*8)) }
        // Structural fixture only, not a cryptographically valid signature.
        val block = ByteArray(32)
        block[0] = 24; block[8] = 24
        "APK Sig Block 42".encodeToByteArray().copyInto(block,16)
        val padding = (4096 - cd % 4096) % 4096
        assertTrue(padding > 0)
        val inserted = ByteArray(padding)+block
        signedLayout.writeBytes(bytes.copyOfRange(0,cd)+inserted+bytes.copyOfRange(cd,bytes.size))
        RandomAccessFile(signedLayout,"rw").use { f ->
            f.seek(end+inserted.size+16L); put32(f,cd.toLong()+inserted.size)
        }
        val original = signedLayout.readBytes()
        assertEquals(2,AndroidZipAlign.check(signedLayout))
        assertArrayEquals(original,signedLayout.readBytes())
        val unsigned = File(root,"unsigned.apk")
        AndroidZipAlign.align(signedLayout,unsigned)
        assertArrayEquals(aligned.readBytes(),unsigned.readBytes())
        RandomAccessFile(signedLayout,"rw").use { f ->
            f.seek(cd.toLong()); f.write(1)
        }
        assertThrows(IllegalArgumentException::class.java) { AndroidZipAlign.check(signedLayout) }
    }
}
