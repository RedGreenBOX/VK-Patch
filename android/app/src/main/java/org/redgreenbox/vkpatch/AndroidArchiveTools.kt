package org.redgreenbox.vkpatch

import java.io.File
import java.nio.file.Files
import java.nio.file.StandardOpenOption
import java.util.zip.CRC32
import java.util.zip.ZipEntry
import java.util.zip.ZipFile
import java.util.zip.ZipOutputStream

/** Bounded ZIP verification and stored split-APK packaging; no extraction or shell. */
internal object AndroidArchiveTools {
    private const val MAX_ENTRIES = 65534
    private const val MAX_EXPANDED = 8L * 1024 * 1024 * 1024
    private const val MAX_ZIP32 = 0xffffffffL
    private fun checkedName(name: String) {
        val path = name.removeSuffix("/")
        require(path.isNotEmpty() && !path.contains('\\') && path.none { it.code < 32 || it.code == 127 })
        require(path.split('/').all { it.isNotEmpty() && it != "." && it != ".." })
        require(!path.substringBefore('/').endsWith(':'))
    }
    fun verify(file: File): Int {
        require(file.isFile)
        val seen = HashSet<String>()
        val buffer = ByteArray(65536)
        var total = 0L
        ZipFile(file).use { zip ->
            val entries = zip.entries()
            while (entries.hasMoreElements()) {
                val entry = entries.nextElement()
                checkedName(entry.name)
                require(seen.add(entry.name) && seen.size <= MAX_ENTRIES) { "Дублирующаяся или слишком большая ZIP-таблица" }
                require(entry.size in 0 until MAX_ZIP32 && entry.crc in 0..MAX_ZIP32)
                require(entry.method == ZipEntry.STORED || entry.method == ZipEntry.DEFLATED)
                require(!entry.isDirectory || entry.size == 0L)
                val crc = CRC32()
                var size = 0L
                zip.getInputStream(entry).use { stream ->
                    while (true) {
                        val count = stream.read(buffer)
                        if (count < 0) break
                        size += count
                        total += count
                        require(size <= entry.size && total <= MAX_EXPANDED) { "Превышен допустимый размер ZIP" }
                        crc.update(buffer, 0, count)
                    }
                }
                require(size == entry.size && crc.value == entry.crc) { "Ошибка CRC: " + entry.name }
            }
        }
        require(seen.isNotEmpty())
        return seen.size
    }

    /** Implements the pipeline's zip -0 -q -j output member.apk... contract. */
    fun pack(output: File, members: List<File>) {
        require(members.size in 1..64 && members.all { it.isFile && it.extension.equals("apk", true) })
        require(members.map { it.name.lowercase(java.util.Locale.ROOT) }.toSet().size == members.size)
        val names = members.map { it.name }
        names.forEach(::checkedName)
        var predicted = 22L
        for (member in members) {
            val nameSize = member.name.toByteArray(Charsets.UTF_8).size
            require(nameSize in 1..1024 && member.length() in 1 until MAX_ZIP32)
            predicted += member.length() + 256 + 2 * nameSize
            require(predicted < MAX_ZIP32) { "APKS превышает формат ZIP32" }
        }
        val buffer = ByteArray(65536)
        var created = false
        try {
            val stream = Files.newOutputStream(output.toPath(), StandardOpenOption.CREATE_NEW, StandardOpenOption.WRITE)
            created = true
            ZipOutputStream(stream.buffered()).use { zip ->
                for (member in members) {
                    val crc = CRC32()
                    val expected = member.length()
                    var measured = 0L
                    member.inputStream().use { input ->
                        while (true) {
                            val count = input.read(buffer)
                            if (count < 0) break
                            measured += count
                            require(measured <= expected)
                            crc.update(buffer, 0, count)
                        }
                    }
                    require(measured == expected)
                    val entry = ZipEntry(member.name).apply {
                        method = ZipEntry.STORED
                        size = measured
                        compressedSize = measured
                        this.crc = crc.value
                    }
                    zip.putNextEntry(entry)
                    member.inputStream().use { input ->
                        var copied = 0L
                        while (true) {
                            val count = input.read(buffer)
                            if (count < 0) break
                            copied += count
                            require(copied <= measured)
                            zip.write(buffer, 0, count)
                        }
                        require(copied == measured)
                    }
                    zip.closeEntry()
                }
            }
            require(verify(output) == members.size)
        } catch (e: Exception) {
            if (created) output.delete()
            throw e
        }
    }
}
