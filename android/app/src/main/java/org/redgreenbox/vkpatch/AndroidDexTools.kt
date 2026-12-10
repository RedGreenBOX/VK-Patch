package org.redgreenbox.vkpatch

import com.android.tools.smali.baksmali.Baksmali
import com.android.tools.smali.baksmali.BaksmaliOptions
import com.android.tools.smali.dexlib2.dexbacked.DexBackedDexFile
import com.android.tools.smali.smali.Smali
import com.android.tools.smali.smali.SmaliOptions
import java.io.File
import java.io.InputStream
import java.io.DataInputStream
import java.io.OutputStream
import java.nio.file.Files
import java.nio.file.StandardOpenOption
import java.util.Locale
import java.util.zip.CRC32
import java.util.zip.ZipEntry
import java.util.zip.ZipFile
import java.util.zip.ZipOutputStream

/**
 * Implements the existing pipeline's narrow "d --no-res" / "b" contract.
 * It is NOT the full desktop Apktool. Binary manifest, resources and assets
 * remain raw. The Swift engine alone decides which modifications to apply.
 * Each host instance is single-operation; no decoded state crosses requests.
 */
internal class AndroidDexTools {
    private data class Raw(val name: String, val method: Int, val size: Long, val crc: Long)
    private data class Dex(val name: String, val directory: String, val api: Int, val magic: ByteArray, val method: Int, val size: Long)
    private data class Project(val root: File, val scratch: File, val raw: List<Raw>, val dex: List<Dex>, val analysisOnly: Boolean)
    private var project: Project? = null

    private val maxDex: Long get() = minOf(128L * 1024 * 1024, Runtime.getRuntime().maxMemory() / 4)
    private fun magic(file: File): ByteArray = ByteArray(8).also { bytes ->
        DataInputStream(file.inputStream()).use { it.readFully(bytes) }
    }
    private fun dexDirectory(name: String): String? {
        if (name == "classes.dex") return "smali"
        val number = Regex("^classes([2-9][0-9]*|1[0-9]+)\\.dex$").matchEntire(name)?.groupValues?.get(1) ?: return null
        require(number.toIntOrNull() != null) { "Некорректный номер DEX" }
        return "smali_classes" + number
    }
    private fun signature(name: String): Boolean {
        val n = name.uppercase(Locale.ROOT)
        if (!n.startsWith("META-INF/")) return false
        val tail = n.removePrefix("META-INF/")
        return '/' !in tail && (tail == "MANIFEST.MF" || tail.startsWith("SIG-") ||
            listOf(".SF", ".RSA", ".DSA", ".EC").any(tail::endsWith))
    }
    private fun entryFile(root: File, name: String): File {
        require(name.isNotEmpty() && '\\' !in name && name.none { it.code < 32 || it.code == 127 })
        require(name.split('/').all { it.isNotEmpty() && it != "." && it != ".." })
        require(!name.substringBefore('/').endsWith(':'))
        val file = File(root, name).canonicalFile
        require(file.path.startsWith(root.canonicalPath + File.separator))
        return file
    }
    private fun copy(input: InputStream, output: OutputStream, maximum: Long): Pair<Long, Long> {
        val buffer = ByteArray(65536)
        val crc = CRC32()
        var size = 0L
        while (true) {
            val count = input.read(buffer)
            if (count < 0) break
            size += count
            require(size <= maximum) { "Превышен размер записи" }
            output.write(buffer, 0, count)
            crc.update(buffer, 0, count)
        }
        return size to crc.value
    }
    private fun extract(zip: ZipFile, entry: ZipEntry, destination: File) {
        require(entry.size in 0 until 0xffffffffL && entry.crc in 0..0xffffffffL)
        val parent = destination.parentFile ?: error("Нет каталога")
        check(parent.isDirectory || parent.mkdirs())
        Files.newOutputStream(destination.toPath(), StandardOpenOption.CREATE_NEW, StandardOpenOption.WRITE).buffered().use { out ->
            val measured = zip.getInputStream(entry).use { copy(it, out, entry.size) }
            require(measured == (entry.size to entry.crc)) { "Ошибка CRC: " + entry.name }
        }
    }

    fun decode(input: File, output: File, framework: File, jobs: Int, analysisOnly: Boolean = false, log: (String) -> Unit = {}) {
        check(project == null && !output.exists() && framework.isDirectory)
        require(input.isFile)
        val root = output.canonicalFile
        check(root.mkdir())
        val scratch = Files.createTempDirectory(framework.toPath(), "mobile-dex-").toFile()
        var done = false
        try {
            val raw = mutableListOf<Raw>()
            val dex = mutableListOf<Dex>()
            ZipFile(input).use { zip ->
                val entries = zip.entries().toList()
                require(entries.size in 1..65534)
                val names = entries.map { it.name }
                require(names.toSet().size == names.size)
                val dexEntries = entries.filter { !it.isDirectory && dexDirectory(it.name) != null }
                require(dexEntries.any { it.name == "classes.dex" })
                val reserved = dexEntries.map { dexDirectory(it.name)!! }.toSet()
                var expanded = 0L
                var finishedDex = 0
                var skippedBytes = 0L
                var skippedEntries = 0
                for (entry in entries) {
                    require(entry.size >= 0 && entry.size < 0xffffffffL)
                    expanded += entry.size
                    require(expanded <= 8L * 1024 * 1024 * 1024)
                    val name = entry.name.removeSuffix("/")
                    val destination = entryFile(root, name)
                    require(entry.method == ZipEntry.STORED || entry.method == ZipEntry.DEFLATED)
                    val first = name.substringBefore('/')
                    require(first !in reserved && first != "smali" && !first.startsWith("smali_classes") &&
                        !name.endsWith(".smali", ignoreCase = true)) { "Конфликт пути Smali: " + name }
                    if (entry.isDirectory) {
                        require(entry.size == 0L)
                        continue
                    }
                    val directory = dexDirectory(name)
                    if (directory != null) {
                        require(entry.size in 1..maxDex) { "DEX превышает безопасный лимит памяти: " + name }
                        val source = File(scratch, name)
                        val started = System.nanoTime()
                        log("DEX " + (finishedDex + 1) + "/" + dexEntries.size + ": " + name + " · " + (entry.size / 1048576) + " МиБ")
                        try {
                            extract(zip, entry, source)
                            val magic = magic(source)
                            require(magic.size == 8 && magic.copyOfRange(0,4).contentEquals(byteArrayOf(100,101,120,10)))
                            val file = source.inputStream().buffered().use { DexBackedDexFile.fromInputStream(null, it) }
                            val api = file.opcodes.api
                            require(api >= 1)
                            val options = BaksmaliOptions().apply {
                                apiLevel = api
                                localsDirective = true
                                debugInfo = true
                                accessorComments = false
                            }
                            val workerCount = AndroidWorkerPolicy.dexLimit(jobs, entry.size)
                            log("DEX: " + name + " · декомпиляция: " + workerCount + "/" + jobs + " потоков")
                            check(Baksmali.disassembleDexFile(file, entryFile(root, directory), workerCount, options)) {
                                "Не удалось декомпилировать " + name
                            }
                            dex += Dex(name, directory, api, magic, entry.method, entry.size)
                            finishedDex++
                            log("DEX " + finishedDex + "/" + dexEntries.size + ": " + name + " готов за " + ((System.nanoTime() - started) / 1000000000) + " с")
                        } finally { source.delete() }
                    } else if (!signature(name)) {
                        if (analysisOnly && name != "AndroidManifest.xml") {
                            // The shared pipeline verified full CRC before this
                            // read-only decode. Never omit any entry during modification.
                            skippedBytes += entry.size
                            skippedEntries++
                        } else {
                            extract(zip, entry, destination)
                            raw += Raw(name, entry.method, entry.size, entry.crc)
                        }
                    }
                }
                if (analysisOnly) log("Анализ: не распаковано " + skippedEntries + " ресурсов (" + (skippedBytes / 1048576) + " МиБ).")
            }
            require(raw.any { it.name == "AndroidManifest.xml" })
            project = Project(root, scratch, raw, dex, analysisOnly)
            done = true
        } finally {
            if (!done) { scratch.deleteRecursively(); root.deleteRecursively() }
        }
    }

    private fun measured(file: File): Pair<Long, Long> =
        file.inputStream().use { copy(it, object : OutputStream() {
            override fun write(b: Int) {}
            override fun write(b: ByteArray, off: Int, len: Int) {}
        }, 0xffffffffL - 1) }

    private fun add(zip: ZipOutputStream, file: File, name: String, method: Int) {
        val (size, crc) = measured(file)
        val entry = ZipEntry(name).apply {
            this.method = method
            this.size = size
            this.crc = crc
            if (method == ZipEntry.STORED) compressedSize = size
        }
        zip.putNextEntry(entry)
        require(file.inputStream().use { copy(it, zip, size) } == (size to crc)) { "Файл изменился при пересборке: " + name }
        zip.closeEntry()
    }

    fun rebuild(decoded: File, output: File, framework: File, jobs: Int, log: (String) -> Unit = {}) {
        val p = project ?: error("Нет декомпилированного проекта")
        require(!p.analysisOnly) { "Проект только для анализа: пересборка запрещена." }
        require(decoded.canonicalFile == p.root && p.scratch.parentFile?.canonicalFile == framework.canonicalFile)
        require(!output.exists() && output.parentFile?.isDirectory == true)
        val generated = mutableListOf<Pair<Dex, File>>()
        var created = false
        try {
            for (dex in p.dex) {
                val source = entryFile(p.root, dex.directory)
                val raw = entryFile(p.root, dex.name)
                val target = File(p.scratch, dex.name)
                require(!target.exists())
                if (raw.exists()) {
                    // Swift stages only untouched original partitions. Keep
                    // the staged file for byte verification after signing.
                    require(!source.exists() && raw.isFile && raw.length() in 1..maxDex)
                    require(magic(raw).contentEquals(dex.magic))
                    Files.copy(raw.toPath(), target.toPath())
                    generated += dex to target
                    log("DEX: оригинал " + dex.name)
                    continue
                }
                require(source.isDirectory)
                val workerCount = AndroidWorkerPolicy.dexLimit(jobs, dex.size)
                log("DEX: " + dex.name + " · сборка: " + workerCount + "/" + jobs + " потоков")
                val options = SmaliOptions().apply {
                    apiLevel = dex.api
                    this.jobs = workerCount
                    outputDexFile = target.path
                }
                check(Smali.assemble(options, source.path) && target.isFile && target.length() in 1..maxDex) {
                    "Не удалось собрать " + dex.name
                }
                require(magic(target).contentEquals(dex.magic)) {
                    "Изменилась версия DEX: " + dex.name
                }
                generated += dex to target
                log("DEX: " + dex.directory + " → " + dex.name)
            }
            var predicted = 22L
            for (raw in p.raw) {
                val file = entryFile(p.root, raw.name)
                if (file.exists()) {
                    require(file.isFile)
                    predicted += file.length() + file.length() / 100 + 256 + 2L * raw.name.toByteArray().size
                    require(predicted < 0xffffffffL) { "APK превышает формат ZIP32" }
                }
            }
            for ((dex, file) in generated) {
                predicted += file.length() + file.length() / 100 + 256 + 2L * dex.name.toByteArray().size
                require(predicted < 0xffffffffL)
            }
            val stream = Files.newOutputStream(output.toPath(), StandardOpenOption.CREATE_NEW, StandardOpenOption.WRITE)
            created = true
            ZipOutputStream(stream.buffered()).use { zip ->
                for ((dex, file) in generated) add(zip, file, dex.name, dex.method)
                for (raw in p.raw) {
                    val file = entryFile(p.root, raw.name)
                    // The Swift pipeline verifies all permitted removals and byte changes
                    // against the original inventory before signing or publication.
                    if (file.exists()) add(zip, file, raw.name, raw.method)
                }
            }
            AndroidArchiveTools.verify(output)
        } catch (e: Throwable) {
            if (created) output.delete()
            throw e
        } finally {
            generated.forEach { it.second.delete() }
        }
    }
}
