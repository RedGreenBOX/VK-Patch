package org.redgreenbox.vkpatch

import com.android.tools.smali.baksmali.Baksmali
import com.android.tools.smali.baksmali.BaksmaliOptions
import com.android.tools.smali.dexlib2.dexbacked.DexBackedDexFile
import com.android.tools.smali.dexlib2.writer.pool.DexPool
import com.android.tools.smali.dexlib2.writer.io.FileDataStore
import com.android.tools.smali.dexlib2.writer.io.MemoryDataStore
import com.android.tools.smali.dexlib2.iface.ClassDef
import com.android.tools.smali.smali.Smali
import com.android.tools.smali.smali.SmaliOptions
import java.io.File
import java.io.InputStream
import java.io.DataInputStream
import java.io.OutputStream
import java.nio.file.Files
import java.nio.file.StandardOpenOption
import java.util.Locale
import java.util.concurrent.Callable
import java.util.concurrent.ExecutionException
import java.util.concurrent.Executors
import java.security.MessageDigest
import java.util.zip.CRC32
import java.util.zip.Deflater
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
    data class BinaryPartition(val sha256: String, val methods: Set<String>)
    private data class Raw(val name: String, val method: Int, val size: Long, val crc: Long,
                           val sourceOnly: Boolean = false)
    private data class Dex(val name: String, val directory: String, val api: Int, val magic: ByteArray, val method: Int, val size: Long,
                           val selectedClasses: Set<String>? = null, val binaryWritten: Boolean = false)
    private data class Project(val root: File, val scratch: File, val raw: List<Raw>, val dex: List<Dex>,
                               val analysisOnly: Boolean, val original: File)
    private var project: Project? = null

    private val maxDex: Long get() = minOf(128L * 1024 * 1024, Runtime.getRuntime().maxMemory() / 4)
    private val dexPattern = Regex("^classes([2-9][0-9]*|1[0-9]+)\\.dex$")
    private val transferBuffer = ByteArray(256 * 1024)
    private val discard = object : OutputStream() {
        override fun write(b: Int) {}
        override fun write(b: ByteArray, off: Int, len: Int) {}
    }

    // Every entry is verified, including those omitted from the decoded tree.
    private fun verifyEntry(zip: ZipFile, entry: ZipEntry) {
        val measured = zip.getInputStream(entry).use { copy(it, discard, entry.size) }
        require(measured == (entry.size to entry.crc)) { "Ошибка CRC: " + entry.name }
    }
    // Allocate exactly the validated expanded size. Avoid a disk round trip
    // and the temporary growing ByteArrayOutputStream in fromInputStream.
    private fun readDex(zip: ZipFile, entry: ZipEntry): ByteArray {
        val runtime = Runtime.getRuntime()
        val limit = AndroidWorkerPolicy.dexReadLimit(runtime.maxMemory(), runtime.totalMemory() - runtime.freeMemory())
        require(entry.size <= limit) {
            "Недостаточно свободной памяти ART для DEX: " + entry.name +
                " · требуется " + (entry.size / 1048576) + " МиБ · безопасный предел " + (limit / 1048576) + " МиБ. Закройте другие приложения или повторите обработку."
        }
        require(entry.size in 8..maxDex && entry.crc in 0..0xffffffffL) {
            "DEX превышает безопасный лимит памяти или имеет неверный размер: " + entry.name
        }
        val bytes = ByteArray(entry.size.toInt())
        zip.getInputStream(entry).use { stream ->
            DataInputStream(stream).readFully(bytes)
            require(stream.read() == -1) { "Размер DEX не соответствует ZIP: " + entry.name }
        }
        require(CRC32().apply { update(bytes) }.value == entry.crc) { "Ошибка CRC: " + entry.name }
        require(bytes[0] == 100.toByte() && bytes[1] == 101.toByte() &&
            bytes[2] == 120.toByte() && bytes[3] == 10.toByte()) { "Некорректный заголовок DEX: " + entry.name }
        return bytes
    }
    private fun magic(file: File): ByteArray = ByteArray(8).also { bytes ->
        DataInputStream(file.inputStream()).use { it.readFully(bytes) }
    }
    private fun dexDirectory(name: String): String? {
        if (name == "classes.dex") return "smali"
        val number = dexPattern.matchEntire(name)?.groupValues?.get(1) ?: return null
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
        val buffer = transferBuffer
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

    fun decode(input: File, output: File, framework: File, jobs: Int, analysisOnly: Boolean = false,
               analysisOwners: Set<String>? = null, modifyOwners: Set<String>? = null,
               modifyPlan: AndroidDexSelection? = null, binaryPlan: Map<String,BinaryPartition>? = null,
               analysisPlan: AndroidDexSelection? = null,
               log: (String) -> Unit = {}) {
        check(project == null && !output.exists() && framework.isDirectory)
        require(analysisOwners == null || (analysisOnly && analysisOwners.size in 1..4096 &&
            analysisOwners.all { it.length in 3..1024 && it.matches(Regex("L[A-Za-z0-9_/$-]+;")) })) {
            "Некорректный план выборочного анализа DEX"
        }
        require(modifyOwners == null || (!analysisOnly && analysisOwners == null &&
            modifyOwners.size in 1..4096 && modifyOwners.all {
                it.length in 3..1024 && it.matches(Regex("L[A-Za-z0-9_/$-]+;"))
            })) { "Некорректный план выборочной модификации DEX" }
        require(modifyPlan == null || (!analysisOnly && analysisOwners == null && modifyOwners == null))
        require(modifyPlan?.fullDEX.orEmpty().all { dexDirectory(it) != null })
        require(binaryPlan == null || (!analysisOnly && analysisOwners == null && modifyOwners == null && modifyPlan == null &&
            binaryPlan.size in 1..64 && binaryPlan.values.sumOf { it.methods.size } in 1..4096 &&
            binaryPlan.all { (name,part) -> dexDirectory(name) != null &&
                part.sha256.matches(Regex("[0-9a-f]{64}")) &&
                part.methods.all { it.length in 5..4096 && it.startsWith("L") && it.contains(";->") && it.endsWith(")V") }
            }))
        require(analysisPlan == null || (analysisOnly && analysisOwners == null && modifyOwners == null &&
            modifyPlan == null && binaryPlan == null))
        val selection = analysisPlan ?: modifyPlan ?: modifyOwners?.let { AndroidDexSelection(it) }
        // Only the reviewed standalone VK/VK Video plans may omit raw assets.
        // Their shared engine reads Smali and AndroidManifest.xml exclusively.
        val streamResources = !analysisOnly && (selection != null || binaryPlan != null)
        require(input.isFile)
        val root = output.canonicalFile
        check(root.mkdir())
        val scratch = Files.createTempDirectory(framework.toPath(), "mobile-dex-").toFile()
        var done = false
        val startedAt = System.nanoTime()
        try {
            val raw = mutableListOf<Raw>()
            val dex = mutableListOf<Dex>()
            ZipFile(input).use { zip ->
                val entries = zip.entries().toList()
                require(entries.size in 1..65534)
                val names = HashSet<String>(entries.size)
                require(entries.all { names.add(it.name) })
                val dexEntries = entries.filter { !it.isDirectory && dexDirectory(it.name) != null }
                require(dexEntries.any { it.name == "classes.dex" })
                require(binaryPlan == null || binaryPlan.keys == dexEntries.map { it.name }.toSet()) {
                    "План не покрывает все исходные DEX"
                }
                val reserved = dexEntries.map { dexDirectory(it.name)!! }.toSet()
                var expanded = 0L
                var finishedDex = 0
                var skippedBytes = 0L
                var skippedEntries = 0
                var streamedEntries = 0
                var streamedBytes = 0L
                var allClasses = 0L
                var decodedClasses = 0L
                var preservedDex = 0
                var preservedClasses = 0L
                var selectionNanos = 0L
                for (entry in entries) {
                    require(entry.size >= 0 && entry.size < 0xffffffffL && entry.crc in 0..0xffffffffL)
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
                        verifyEntry(zip, entry)
                        continue
                    }
                    val directory = dexDirectory(name)
                    if (directory != null) {
                        val started = System.nanoTime()
                        log("DEX " + (finishedDex + 1) + "/" + dexEntries.size + ": " + name + " · " + (entry.size / 1048576) + " МиБ")
                        val bytes = readDex(zip, entry)
                        val magic = bytes.copyOfRange(0,8)
                        // DexBackedDexFile keeps this exact array and validates
                        // the DEX header/version. One partition at a time.
                        val file = DexBackedDexFile(null, bytes)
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
                        val destinationDir = entryFile(root, directory)
                        var selectedClasses: Set<String>? = null
                        if (binaryPlan != null) {
                            val part = binaryPlan.getValue(name)
                            val digest = MessageDigest.getInstance("SHA-256").digest(bytes)
                                .joinToString("") { "%02x".format(Locale.ROOT,it.toInt() and 255) }
                            require(digest == part.sha256) { "Исходный DEX изменился: " + name }
                            if (part.methods.isNotEmpty()) {
                                require(AndroidDEXInPlace.rewrite(bytes,part.methods.associateWith { AndroidDEXInPlace.Stub.VOID })) {
                                    "Бинарная запись не поддерживается: " + name
                                }
                            }
                            Files.write(destination.toPath(),bytes,StandardOpenOption.CREATE_NEW,StandardOpenOption.WRITE)
                            log("DEX: " + name + " · без Smali, изменено методов " + part.methods.size)
                        } else if (analysisOwners != null) {
                            // Inspect the actual class_def entries, not a raw
                            // string search. Include duplicate owners from
                            // separate DEX so the shared engine can reject ambiguity.
                            val classes = file.classes
                            val targets = classes.map { it.type }.filter { it in analysisOwners }
                            allClasses += classes.size.toLong()
                            decodedClasses += targets.size.toLong()
                            if (targets.isNotEmpty()) {
                                check(Baksmali.disassembleDexFile(file, destinationDir, workerCount, options, targets)) {
                                    "Не удалось декомпилировать выбранные классы " + name
                                }
                                val written = destinationDir.walkTopDown().count { it.isFile && it.extension == "smali" }
                                require(written == targets.size) { "Неполная выборочная декомпиляция " + name }
                            }
                            log("DEX: " + name + " · выбранные классы " + targets.size + "/" + classes.size)
                        } else if (selection != null && name !in modifyPlan?.fullDEX.orEmpty()) {
                            val selectionStart = System.nanoTime()
                            val targets = try {
                                val scoped = selection.forPartition(file)
                                file.classes.filter(scoped::includes).map { it.type }.toSet()
                            } catch (e: Exception) {
                                // A decoder limitation cannot mean that a
                                // class is irrelevant. Full partition fallback.
                                log("DEX: " + name + " · полный анализ после ошибки бинарного отбора")
                                file.classes.map { it.type }.toSet()
                            }
                            val selectionElapsed = System.nanoTime() - selectionStart
                            selectionNanos += selectionElapsed
                            log("DEX: " + name + " · бинарный отбор " + targets.size + "/" + file.classes.size +
                                " классов · " + (selectionElapsed / 1_000_000) + " мс")
                            if (analysisOnly) {
                                allClasses += file.classes.size.toLong()
                                decodedClasses += targets.size.toLong()
                                if (targets.isNotEmpty()) {
                                    check(Baksmali.disassembleDexFile(file, destinationDir, workerCount, options, targets.sorted())) {
                                        "Не удалось декомпилировать выбранные классы " + name
                                    }
                                    require(destinationDir.walkTopDown().count { it.isFile && it.extension == "smali" } == targets.size)
                                }
                            } else if (targets.isEmpty()) {
                                Files.write(destination.toPath(), bytes, StandardOpenOption.CREATE_NEW, StandardOpenOption.WRITE)
                                preservedDex++
                                preservedClasses += file.classes.size.toLong()
                                log("DEX: " + name + " · оригинал без декомпиляции")
                            } else if (targets.size < file.classes.size) {
                                // Keep original binary classes outside the decoded tree.
                                // The rebuild must merge, never publish this subset alone.
                                val original = File(scratch, "original-" + name)
                                Files.write(original.toPath(), bytes, StandardOpenOption.CREATE_NEW, StandardOpenOption.WRITE)
                                check(Baksmali.disassembleDexFile(file, destinationDir, workerCount, options, targets.sorted())) {
                                    "Не удалось декомпилировать выбранные классы " + name
                                }
                                require(destinationDir.walkTopDown().count { it.isFile && it.extension == "smali" } == targets.size)
                                selectedClasses = targets
                                val baseline = File(scratch,"baseline-" + name)
                                try {
                                    AndroidDEXInPlace.snapshot(destinationDir,baseline)
                                } catch (_: Exception) {
                                    baseline.deleteRecursively()
                                    log("DEX: " + name + " · снимок для прямой записи недоступен")
                                }
                                preservedClasses += (file.classes.size - targets.size).toLong()
                                log("DEX: " + name + " · только " + targets.size + "/" + file.classes.size + " классов")
                            } else {
                                check(Baksmali.disassembleDexFile(file, destinationDir, workerCount, options)) {
                                    "Не удалось декомпилировать " + name
                                }
                            }
                        } else {
                            check(Baksmali.disassembleDexFile(file, destinationDir, workerCount, options)) {
                                "Не удалось декомпилировать " + name
                            }
                        }
                        dex += Dex(name, directory, api, magic, entry.method, entry.size, selectedClasses,
                            binaryPlan?.get(name)?.methods?.isNotEmpty() == true)
                        finishedDex++
                        log("DEX " + finishedDex + "/" + dexEntries.size + ": " + name + " готов за " + ((System.nanoTime() - started) / 1000000000) + " с")
                    } else if (signature(name)) {
                        // Excluded from output, not from input verification.
                        verifyEntry(zip, entry)
                    } else if (analysisOnly && name != "AndroidManifest.xml") {
                        verifyEntry(zip, entry)
                        skippedBytes += entry.size
                        skippedEntries++
                    } else if (streamResources && name != "AndroidManifest.xml") {
                        verifyEntry(zip,entry)
                        raw += Raw(name,entry.method,entry.size,entry.crc,sourceOnly = true)
                        streamedEntries++
                        streamedBytes += entry.size
                    } else {
                        extract(zip, entry, destination)
                        raw += Raw(name, entry.method, entry.size, entry.crc)
                    }
                }
                if (analysisOwners != null || analysisPlan != null) log("Выборочный анализ: декомпилировано " + decodedClasses + "/" + allClasses +
                    " классов. Все записи архива проверены по CRC; остальные тела не исследовались.")
                if (selection != null && !analysisOnly) {
                    log("Выборочная модификация: сохранено " + preservedDex + "/" + dexEntries.size + " DEX без декомпиляции.")
                    log("DEX: не создано Smali для " + preservedClasses + " классов. Бинарный отбор: " +
                        (selectionNanos / 1_000_000) + " мс.")
                }
                if (analysisOnly) log("Анализ: CRC подтверждён без записи " + skippedEntries + " ресурсов (" + (skippedBytes / 1048576) + " МиБ).")
                if (streamResources) log("Ресурсы: " + streamedEntries + " записей · " +
                    (streamedBytes / 1048576) + " МиБ без промежуточной распаковки.")
                log("CRC и декомпиляция: " + entries.size + " записей · " + (expanded / 1048576) +
                    " МиБ · " + ((System.nanoTime() - startedAt) / 1000000) + " мс.")
            }
            require(raw.any { it.name == "AndroidManifest.xml" })
            project = Project(root, scratch, raw, dex, analysisOnly,input.canonicalFile)
            done = true
        } finally {
            if (!done) { scratch.deleteRecursively(); root.deleteRecursively() }
        }
    }

    private fun measured(file: File): Pair<Long, Long> =
        file.inputStream().use { copy(it, discard, 0xffffffffL - 1) }

    /** Copy unchanged decompressed bytes from the verified original archive.
     * Retain the compression method and verify the source on the second read.
     * The final shared pipeline still checks all resource entries and CRCs.
     */
    private fun addOriginal(zip: ZipOutputStream, source: ZipFile, raw: Raw) {
        val original = requireNotNull(source.getEntry(raw.name))
        require(!original.isDirectory && original.method == raw.method &&
            original.size == raw.size && original.crc == raw.crc) {
            "Изменился исходный ресурс: " + raw.name
        }
        val entry = ZipEntry(raw.name).apply {
            method = raw.method
            size = raw.size
            crc = raw.crc
            if (method == ZipEntry.STORED) compressedSize = size
        }
        zip.putNextEntry(entry)
        val actual = source.getInputStream(original).use { copy(it,zip,raw.size) }
        require(actual == (raw.size to raw.crc)) { "Ошибка CRC исходного ресурса: " + raw.name }
        zip.closeEntry()
    }

    private fun add(zip: ZipOutputStream, file: File, name: String, method: Int) {
        val size = file.length()
        require(size in 0 until 0xffffffffL)
        // STORED needs CRC before its local header. DEFLATED can write a
        // data descriptor, so it only needs one bounded read.
        val expectedCRC = if (method == ZipEntry.STORED) {
            val (measuredSize, crc) = measured(file)
            require(measuredSize == size)
            crc
        } else null
        val entry = ZipEntry(name).apply {
            this.method = method
            this.size = size
            if (expectedCRC != null) {
                this.crc = expectedCRC
                compressedSize = size
            }
        }
        zip.putNextEntry(entry)
        val (copied, crc) = file.inputStream().use { copy(it, zip, size) }
        require(copied == size && (expectedCRC == null || crc == expectedCRC)) {
            "Файл изменился при пересборке: " + name
        }
        zip.closeEntry()
        // The entire output is independently verified below; unchanged
        // entries also retain Swift's original size/CRC and DEX byte checks.
    }

    private fun declarations(cls: ClassDef): List<String> {
        val result = mutableListOf("class:" + cls.type + ":" + cls.accessFlags + ":" + cls.superclass + ":" +
            cls.interfaces.joinToString(","))
        for (field in cls.fields) result += "field:" + field.name + ":" + field.type + ":" + field.accessFlags
        for (method in cls.methods) result += "method:" + method.name + "(" +
            method.parameterTypes.joinToString("") + ")" + method.returnType + ":" + method.accessFlags
        return result.sorted()
    }

    /** Bound every growth, including the transient old/new array during copy. */
    private class LimitedDexStore(initial: Int, private val limit: Int) : MemoryDataStore(initial) {
        override fun getNewBufferSize(currentSize: Int, newMinSize: Int): Int {
            require(newMinSize in 0..limit) { "Исчерпан лимит буфера DEX" }
            return minOf(limit,super.getNewBufferSize(currentSize,newMinSize))
        }
    }

    private fun mergeSelected(dex: Dex, original: File, replacement: File, output: File,
                              log: (String) -> Unit) {
        val targets = requireNotNull(dex.selectedClasses)
        val before = DexBackedDexFile(null, original.readBytes())
        val edited = DexBackedDexFile(null, replacement.readBytes())
        val originals = before.classes.associateBy { it.type }
        val replacements = edited.classes.associateBy { it.type }
        require(originals.size == before.classes.size && replacements.size == edited.classes.size)
        require(replacements.keys == targets && originals.keys.containsAll(targets)) {
            "Изменился набор выбранных классов"
        }
        // The catalog changes method bodies, not class/member declarations.
        require(replacements.all { (type,cls) -> declarations(cls) == declarations(originals.getValue(type)) }) {
            "Изменились объявления выбранного класса"
        }
        val pool = DexPool(before.opcodes)
        for ((type,cls) in originals) pool.internClass(replacements[type] ?: cls)
        val runtime = Runtime.getRuntime()
        val limit = AndroidWorkerPolicy.dexMemoryWriteLimit(runtime.maxMemory(),
            runtime.totalMemory()-runtime.freeMemory(),dex.size,maxDex)
        if (limit > 0) {
            val store = LimitedDexStore(minOf(limit,dex.size+1024*1024).toInt(),limit.toInt())
            pool.writeTo(store)
            require(store.size.toLong() in 1..maxDex)
            // getBuffer avoids the extra full-array clone in getData().
            Files.newOutputStream(output.toPath(),StandardOpenOption.CREATE_NEW,StandardOpenOption.WRITE).use {
                it.write(store.buffer,0,store.size)
            }
            log("DEX: " + dex.name + " · запись из ОЗУ (" + (store.size/1048576) + " МиБ)")
        } else {
            pool.writeTo(FileDataStore(output))
            log("DEX: " + dex.name + " · запись на накопитель (лимит ART)")
        }
        require(output.length() in 1..maxDex && magic(output).contentEquals(dex.magic))
        val merged = DexBackedDexFile(null, output.readBytes())
        require(merged.classes.size == originals.size && merged.classes.map { it.type }.toSet() == originals.keys)
        require(merged.classes.all { declarations(it) == declarations(originals.getValue(it.type)) }) {
            "Неполная сборка классов DEX"
        }
    }

    private fun assembleSelected(p: Project, dex: Dex, source: File, target: File,
                                 options: SmaliOptions, workers: Int, log: (String) -> Unit) {
        val original = File(p.scratch, "original-" + dex.name)
        val subset = File(p.scratch, "subset-" + dex.name)
        val remaining = File(p.scratch, "remaining-" + dex.name)
        val targets = requireNotNull(dex.selectedClasses)
        require(original.isFile && original.length() == dex.size && magic(original).contentEquals(dex.magic))
        try {
            val baseline = File(p.scratch,"baseline-" + dex.name)
            try {
                val direct = AndroidDEXInPlace.apply(original,source,baseline,target)
                if (direct > 0) {
                    log("DEX: " + dex.name + " · прямая запись " + direct + " тел методов без сборки Smali")
                    return
                }
            } catch (e: Exception) {
                target.delete()
                log("DEX: " + dex.name + " · прямой путь недоступен (" + e.javaClass.simpleName + ")")
            }
            // A conservative ART budget prevents the pool from competing
            // with the assembler when heap headroom is low.
            val runtime = Runtime.getRuntime()
            val free = runtime.maxMemory() - (runtime.totalMemory() - runtime.freeMemory())
            if (free >= maxOf(192L * 1024 * 1024, dex.size * 16)) {
                try {
                    options.outputDexFile = subset.path
                    check(Smali.assemble(options, source.path) && subset.isFile && subset.length() in 1..maxDex)
                    mergeSelected(dex, original, subset, target,log)
                    log("DEX: " + dex.name + " · бинарное объединение " + targets.size + " выбранных классов")
                    return
                } catch (e: Exception) {
                    target.delete()
                    log("DEX: " + dex.name + " · резервная полная сборка (" + e.javaClass.simpleName + ")")
                }
            } else {
                log("DEX: " + dex.name + " · резервная сборка по лимиту памяти")
            }
            // Decode only the omitted originals into a separate directory.
            // Never overwrite the edited Smali, even on case-colliding paths.
            val file = DexBackedDexFile(null, original.readBytes())
            val omitted = file.classes.map { it.type }.filterNot { it in targets }
            require(omitted.isNotEmpty())
            val bak = BaksmaliOptions().apply {
                apiLevel = dex.api; localsDirective = true; debugInfo = true; accessorComments = false
            }
            check(Baksmali.disassembleDexFile(file, remaining, workers, bak, omitted))
            require(remaining.walkTopDown().count { it.isFile && it.extension == "smali" } == omitted.size)
            options.outputDexFile = target.path
            check(Smali.assemble(options, source.path, remaining.path) && target.isFile && target.length() in 1..maxDex)
            val rebuilt = DexBackedDexFile(null,target.readBytes())
            require(rebuilt.classes.size == file.classes.size &&
                rebuilt.classes.map { it.type }.toSet() == file.classes.map { it.type }.toSet())
        } finally {
            subset.delete()
            remaining.deleteRecursively()
        }
    }

    fun rebuild(decoded: File, output: File, framework: File, jobs: Int, log: (String) -> Unit = {}) {
        val p = project ?: error("Нет декомпилированного проекта")
        require(!p.analysisOnly) { "Проект только для анализа: пересборка запрещена." }
        require(decoded.canonicalFile == p.root && p.scratch.parentFile?.canonicalFile == framework.canonicalFile)
        require(!output.exists() && output.parentFile?.isDirectory == true)
        val generated = mutableListOf<Pair<Dex, File>>()
        var created = false
        try {
            val rebuildStarted = System.nanoTime()
            val pending = ArrayList<Dex>()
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
                    // Reuse Swift's staged original directly. It must remain
                    // in decoded for the signed/unsigned byte comparisons.
                    generated += dex to raw
                    log("DEX: " + (if (dex.binaryWritten) "бинарно изменён " else "оригинал ") + dex.name)
                    continue
                }
                require(source.isDirectory)
                pending += dex
            }
            val logLock = Any()
            val safeLog: (String) -> Unit = { message -> synchronized(logLock) { log(message) } }
            fun build(dex: Dex, workerBudget: Int): Pair<Dex,File> {
                val source = entryFile(p.root,dex.directory)
                val target = File(p.scratch,dex.name)
                require(!target.exists() && source.isDirectory)
                val workerCount = AndroidWorkerPolicy.dexLimit(workerBudget,dex.size)
                safeLog("DEX: " + dex.name + " · сборка: " + workerCount + "/" + jobs + " потоков")
                val options = SmaliOptions().apply {
                    apiLevel = dex.api
                    this.jobs = workerCount
                    outputDexFile = target.path
                }
                val rebuildStart = System.nanoTime()
                if (dex.selectedClasses != null) {
                    assembleSelected(p,dex,source,target,options,workerCount,safeLog)
                } else {
                    check(Smali.assemble(options, source.path) && target.isFile && target.length() in 1..maxDex) {
                        "Не удалось собрать " + dex.name
                    }
                }
                require(magic(target).contentEquals(dex.magic)) {
                    "Изменилась версия DEX: " + dex.name
                }
                val elapsed = System.nanoTime() - rebuildStart
                safeLog("DEX: " + dex.directory + " → " + dex.name + " · " + (elapsed / 1_000_000) + " мс")
                return dex to target
            }
            val runtime = Runtime.getRuntime()
            val cpuBudget = minOf(jobs.coerceAtLeast(1),runtime.availableProcessors().coerceAtLeast(1),
                AndroidWorkerPolicy.MAX_WORKERS)
            var cursor = 0
            while (cursor < pending.size) {
                val a = pending[cursor]
                val b = pending.getOrNull(cursor+1)
                val parallel = b != null && AndroidWorkerPolicy.canParallelRebuild(cpuBudget,runtime.maxMemory(),
                    runtime.totalMemory()-runtime.freeMemory(),a.size,b.size)
                if (parallel) {
                    val second = requireNotNull(b)
                    val firstBudget = cpuBudget/2
                    safeLog("DEX: параллельная сборка " + a.name + " + " + second.name +
                        " · общий лимит " + cpuBudget + " потоков")
                    val executor = Executors.newFixedThreadPool(2)
                    try {
                        val tasks = executor.invokeAll(listOf(
                            Callable { build(a,firstBudget) },
                            Callable { build(second,cpuBudget-firstBudget) }))
                        for (task in tasks) {
                            try { generated += task.get() }
                            catch (e: ExecutionException) { throw e.cause ?: e }
                        }
                    } finally { executor.shutdownNow() }
                    cursor += 2
                } else {
                    generated += build(a,cpuBudget)
                    cursor++
                }
            }
            // Preserve original partition ordering independent of execution order.
            val order = p.dex.mapIndexed { i,dex -> dex.name to i }.toMap()
            generated.sortBy { order.getValue(it.first.name) }
            log("DEX: запись/пересборка изменённых разделов · " + ((System.nanoTime()-rebuildStarted) / 1_000_000) + " мс.")
            var predicted = 22L
            for (raw in p.raw) {
                val file = entryFile(p.root, raw.name)
                val size = if (raw.sourceOnly) {
                    require(!file.exists()) { "Неожиданная запись ресурса: " + raw.name }
                    raw.size
                } else if (file.exists()) {
                    require(file.isFile)
                    file.length()
                } else continue
                predicted += size + size / 100 + 256 + 2L * raw.name.toByteArray().size
                require(predicted < 0xffffffffL) { "APK превышает формат ZIP32" }
            }
            for ((dex, file) in generated) {
                predicted += file.length() + file.length() / 100 + 256 + 2L * dex.name.toByteArray().size
                require(predicted < 0xffffffffL)
            }
            val zipStart = System.nanoTime()
            val retained = p.raw.filter { it.sourceOnly }
                .associate { it.name to (it.size to it.crc) }
            val changedZip = File(p.scratch,"replacement-entries.zip")
            fun writeZip(target: File, includeRetained: Boolean) {
                val stream = Files.newOutputStream(target.toPath(), StandardOpenOption.CREATE_NEW, StandardOpenOption.WRITE)
                if (target == output) created = true
                ZipOutputStream(stream.buffered(256*1024)).use { zip ->
                    // Platform zlib performs compression; prefer throughput
                    // over a small size improvement for newly written entries.
                    zip.setLevel(Deflater.BEST_SPEED)
                    for ((dex, file) in generated) add(zip,file,dex.name,dex.method)
                    val original = if (includeRetained && retained.isNotEmpty()) ZipFile(p.original) else null
                    original.use { source ->
                        for (raw in p.raw) {
                            val file = entryFile(p.root,raw.name)
                            if (raw.sourceOnly) {
                                require(!file.exists()) { "Неожиданная запись ресурса: " + raw.name }
                                if (includeRetained) addOriginal(zip,requireNotNull(source),raw)
                            } else if (file.exists()) add(zip,file,raw.name,raw.method)
                        }
                    }
                }
            }
            var rawCopied = false
            if (retained.isNotEmpty()) {
                try {
                    writeZip(changedZip,false)
                    AndroidZipAlign.compose(p.original,changedZip,output,retained)
                    created = true
                    rawCopied = true
                    log("ZIP: " + retained.size + " неизменённых записей перенесено без повторного сжатия.")
                } catch (e: Exception) {
                    require(!output.exists()) { "Не удалось очистить неполный ZIP" }
                    log("ZIP: обычная сборка после отказа переноса сжатых записей (" + e.javaClass.simpleName + ")")
                } finally { changedZip.delete() }
            }
            if (!rawCopied) writeZip(output,true)
            val zipElapsed = System.nanoTime() - zipStart
            val verifyStart = System.nanoTime()
            // compose() already independently verified the complete archive.
            if (!rawCopied) AndroidArchiveTools.verify(output)
            if (rawCopied) log("APK: перенос ZIP и полный контроль CRC · " + (zipElapsed / 1_000_000) + " мс.")
            else log("APK: запись ZIP · " + (zipElapsed / 1_000_000) +
                " мс; контроль CRC · " + ((System.nanoTime() - verifyStart) / 1_000_000) + " мс.")
        } catch (e: Throwable) {
            if (created) output.delete()
            throw e
        } finally {
            // Clean even a partition whose worker failed before registration.
            for (dex in p.dex) File(p.scratch,dex.name).delete()
        }
    }
}
