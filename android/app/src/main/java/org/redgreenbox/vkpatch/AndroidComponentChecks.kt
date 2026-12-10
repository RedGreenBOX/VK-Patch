package org.redgreenbox.vkpatch

import java.io.File
import java.nio.file.Files
import java.security.MessageDigest
import java.util.zip.CRC32
import java.util.zip.ZipEntry
import java.util.zip.ZipOutputStream
import java.util.zip.ZipFile

/** Tiny isolated functional probes. Never touch the user's APK or signing key. */
internal object AndroidComponentChecks {
    fun checkJavaRuntime(): String {
        val expected = "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad"
        val actual = MessageDigest.getInstance("SHA-256").digest("abc".encodeToByteArray())
            .joinToString("") { "%02x".format(java.util.Locale.ROOT, it.toInt() and 255) }
        check(actual == expected) { "SHA-256 runtime self-test failed" }
        return "Android ART/JCA: SHA-256 verified. VM: " + System.getProperty("java.vm.name", "unknown") +
            ". Отдельный JDK не нужен."
    }

    fun checkZipalign(cache: File): String {
        val root = Files.createTempDirectory(cache.toPath(), "zipalign-selftest-").toFile()
        try {
            val input = File(root, "input.zip")
            val output = File(root, "aligned.zip")
            val payloads = linkedMapOf("res/raw/probe" to ByteArray(31) { it.toByte() },
                "lib/arm64-v8a/libprobe.so" to ByteArray(4096) { (it % 239).toByte() })
            ZipOutputStream(input.outputStream()).use { zip ->
                for ((name, data) in payloads) {
                    zip.putNextEntry(ZipEntry(name).apply {
                        method = ZipEntry.STORED
                        size = data.size.toLong()
                        compressedSize = size
                        crc = CRC32().apply { update(data) }.value
                    })
                    zip.write(data)
                    zip.closeEntry()
                }
            }
            val original = input.readBytes()
            check(runCatching { AndroidZipAlign.check(input) }.isFailure) { "Unaligned fixture accepted" }
            check(AndroidZipAlign.align(input, output) == payloads.size)
            check(AndroidZipAlign.check(output) == payloads.size)
            check(AndroidArchiveTools.verify(output) == payloads.size)
            ZipFile(output).use { zip ->
                for ((name, data) in payloads) {
                    val entry = requireNotNull(zip.getEntry(name))
                    check(entry.method == ZipEntry.STORED)
                    check(zip.getInputStream(entry).use { it.readBytes() }.contentEquals(data))
                }
            }
            check(input.readBytes().contentEquals(original))
            return "Встроенный Zipalign: 4 байта и 16 КиБ, CRC и неизменность содержимого подтверждены на тестовом архиве."
        } finally { root.deleteRecursively() }
    }
}
