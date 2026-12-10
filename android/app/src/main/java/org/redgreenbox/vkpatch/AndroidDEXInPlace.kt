package org.redgreenbox.vkpatch

import com.android.tools.smali.dexlib2.dexbacked.DexBackedDexFile
import java.io.File
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.security.MessageDigest
import java.util.zip.Adler32

/**
 * Same-size code_item edits for already approved Smali replacements.
 * No table is relocated, no member is added, and no new reference is interned.
 * Every uncertain shape returns to the ordinary assembler.
 */
internal object AndroidDEXInPlace {
    private const val MAX_UNITS = 256
    private const val MAX_SNAPSHOT = 16L * 1024 * 1024
    private const val MAX_FILES = 512
    internal enum class Stub { VOID, FALSE }
    private data class Source(val owner: String, val skeleton: List<String>, val bodies: Map<String,List<String>>)

    fun snapshot(source: File, baseline: File): Boolean {
        val files = source.walkTopDown().filter { it.isFile && it.extension == "smali" }.take(MAX_FILES+1).toList()
        if (files.isEmpty() || files.size > MAX_FILES || files.sumOf { it.length() } > MAX_SNAPSHOT) return false
        require(baseline.mkdir())
        for (file in files) {
            val target = File(baseline,file.relativeTo(source).path)
            file.copyTo(target)
        }
        return true
    }

    private fun readSource(bytes: ByteArray): Source {
        require(bytes.size.toLong() in 1..MAX_SNAPSHOT)
        // Reject malformed UTF-8 rather than accepting replacement characters.
        val lines = Charsets.UTF_8.newDecoder().decode(ByteBuffer.wrap(bytes)).toString().split('\n')
        val owner = lines.first { it.trimStart().startsWith(".class ") }.trim().substringAfterLast(' ')
        require(owner.startsWith("L") && owner.endsWith(";"))
        val skeleton = mutableListOf<String>()
        val methods = linkedMapOf<String,List<String>>()
        var i = 0
        while (i < lines.size) {
            val line = lines[i]
            skeleton += line
            if (!line.trimStart().startsWith(".method ")) { i++; continue }
            val key = line.trim().substringAfterLast(' ')
            val start = ++i
            while (i < lines.size && lines[i].trim() != ".end method") {
                require(!lines[i].trimStart().startsWith(".method "))
                i++
            }
            require(i < lines.size && methods.put(key,lines.subList(start,i)) == null)
            skeleton += lines[i]
            i++
        }
        return Source(owner,skeleton,methods)
    }

    private fun edits(source: File, baseline: File): Map<String,Stub>? {
        if (!baseline.isDirectory) return null
        fun files(root: File) = root.walkTopDown().filter { it.isFile && it.extension == "smali" }
            .take(MAX_FILES+1).associateBy { it.relativeTo(root).path }
        val original = files(baseline)
        val current = files(source)
        if (original.isEmpty() || original.size > MAX_FILES || original.keys != current.keys ||
            current.values.sumOf { it.length() } > MAX_SNAPSHOT) return null
        val changes = linkedMapOf<String,Stub>()
        for ((path,oldFile) in original) {
            val newFile = current.getValue(path)
            require(oldFile.length() in 1..MAX_SNAPSHOT && newFile.length() in 1..MAX_SNAPSHOT)
            val oldBytes = oldFile.readBytes()
            val newBytes = newFile.readBytes()
            // Most selected classes are merely candidates. Skip all parsing
            // and String allocations for byte-identical files.
            if (oldBytes.contentEquals(newBytes)) continue
            val old = readSource(oldBytes)
            val new = readSource(newBytes)
            if (old.owner != new.owner || old.skeleton != new.skeleton || old.bodies.keys != new.bodies.keys) return null
            for ((signature,body) in old.bodies) {
                val replacement = new.bodies.getValue(signature)
                if (body == replacement) continue
                // No metadata that the Smali rewrite intended to delete.
                if (body.any { line ->
                        val s = line.trim()
                        s.startsWith(".annotation") || s.startsWith(".param") || s.startsWith(".local ") ||
                            s.startsWith(".line ") || s.startsWith(".end local") || s.startsWith(".restart") ||
                            s.startsWith(".prologue") || s.startsWith(".epilogue") || s.startsWith(".catch")
                    }) return null
                val stub = when (replacement.map { it.trim() }.filter { it.isNotEmpty() }) {
                    listOf(".locals 0","return-void") -> if (signature.endsWith(")V")) Stub.VOID else return null
                    listOf(".locals 1","const/4 v0, 0x0","return v0") -> if (signature.endsWith(")Z")) Stub.FALSE else return null
                    else -> return null
                }
                if (signature.startsWith("<") || changes.put(old.owner+"->"+signature,stub) != null) return null
            }
        }
        return changes.takeIf { it.isNotEmpty() }
    }

    /** Return the number of edited methods, or zero without creating output. */
    fun apply(original: File, source: File, baseline: File, output: File): Int {
        require(!output.exists())
        val changes = edits(source,baseline) ?: return 0
        val bytes = original.readBytes()
        if (!rewrite(bytes,changes)) return 0
        output.writeBytes(bytes)
        return changes.size
    }

    /** All validation and planning precede the first mutation of the array. */
    internal fun rewrite(bytes: ByteArray, changes: Map<String,Stub>): Boolean {
        if (changes.isEmpty() || changes.size > 4096 || bytes.size < 112) return false
        val version = bytes.copyOfRange(4,7).toString(Charsets.US_ASCII)
        if (bytes[0] != 100.toByte() || bytes[1] != 101.toByte() || bytes[2] != 120.toByte() ||
            bytes[3] != 10.toByte() || bytes[7] != 0.toByte() ||
            version !in setOf("035","037","038","039","040")) return false
        val b = ByteBuffer.wrap(bytes).order(ByteOrder.LITTLE_ENDIAN)
        fun u16(at: Int) = b.getShort(at).toInt() and 0xffff
        fun u32(at: Int) = b.getInt(at).also { require(it >= 0) }
        fun hash() = MessageDigest.getInstance("SHA-1").apply { update(bytes,32,bytes.size-32) }.digest()
        fun checksum() = Adler32().apply { update(bytes,12,bytes.size-12) }.value.toInt()
        data class Code(val index: Int,val flags: Int,val offset: Int)
        data class Edit(val offset: Int,val units: Int,val stub: Stub)
        val planned = mutableListOf<Edit>()
        try {
            require(u32(32) == bytes.size && u32(36) == 112 && b.getInt(40) == 0x12345678)
            require(hash().contentEquals(bytes.copyOfRange(12,32)) && checksum() == b.getInt(8))
            val map = u32(52)
            require(map in 112..bytes.size-4 && map % 4 == 0)
            val mapCount = u32(map)
            require(mapCount in 1..256 && mapCount <= (bytes.size-map-4)/12)
            val sections = (0 until mapCount).map { i ->
                val at = map+4+i*12
                Triple(u16(at),u32(at+4),u32(at+8))
            }
            require(sections.all { it.third < bytes.size } && sections.map { it.third }.toSet().size == sections.size)
            val codeSection = sections.single { it.first == 0x2001 }
            val codeEnd = sections.map { it.third }.filter { it > codeSection.third }.minOrNull() ?: bytes.size
            val classes = u32(96)
            val classOffset = u32(100)
            val methodCount = u32(88)
            require(classes in 1..65535 && methodCount in 1..65535 &&
                classOffset in 112..bytes.size && classes <= (bytes.size-classOffset)/32)
            val codes = mutableListOf<Code>()
            val seenMethods = HashSet<Int>()
            for (i in 0 until classes) {
                var cursor = u32(classOffset+i*32+24)
                if (cursor == 0) continue
                fun leb(): Int {
                    var value = 0L
                    for (shift in 0..28 step 7) {
                        require(cursor in 0 until bytes.size)
                        val octet = bytes[cursor++].toInt() and 255
                        value = value or ((octet and 127).toLong() shl shift)
                        if (octet and 128 == 0) {
                            require(value <= Int.MAX_VALUE)
                            return value.toInt()
                        }
                    }
                    error("ULEB128")
                }
                val staticFields = leb(); val instanceFields = leb()
                val direct = leb(); val virtual = leb()
                require(staticFields <= 65535 && instanceFields <= 65535 &&
                    direct <= methodCount && virtual <= methodCount && direct+virtual <= methodCount)
                repeat(staticFields+instanceFields) { leb(); leb() }
                for (count in listOf(direct,virtual)) {
                    var index = 0
                    repeat(count) {
                        val delta = leb()
                        require(delta < methodCount && index <= methodCount-1-delta)
                        index += delta
                        require(seenMethods.add(index))
                        val flags = leb()
                        val offset = leb()
                        if (offset != 0) {
                            require(offset % 4 == 0 && offset >= codeSection.third && offset <= codeEnd-16)
                            codes += Code(index,flags,offset)
                        }
                    }
                }
            }
            require(codes.isNotEmpty() && codes.size <= methodCount)
            val byOffset = codes.groupingBy { it.offset }.eachCount()
            require(byOffset.size == codeSection.second)
            val offsets = byOffset.keys.sorted()
            val upper = offsets.zipWithNext().toMap() + (offsets.last() to codeEnd)
            val file = DexBackedDexFile(null,bytes)
            val found = mutableSetOf<String>()
            // Resolve full method prototypes only for target owners/names.
            // Other code_item offsets were already validated above.
            val owners = changes.keys.groupBy { it.substringBefore("->") }
                .mapValues { (_,keys) -> keys.map { it.substringAfter("->").substringBefore('(') }.toSet() }
            for (code in codes) {
                val method = file.methodSection[code.index]
                val owner = method.definingClass
                val names = owners[owner] ?: continue
                val name = method.name
                if (name !in names) continue
                val key = owner+"->"+name+"("+method.parameterTypes.joinToString("")+")"+method.returnType
                val stub = changes[key] ?: continue
                require(found.add(key) && byOffset[code.offset] == 1)
                require(code.flags and 0x20520 == 0)
                val registers = u16(code.offset)
                val incoming = u16(code.offset+2)
                val tries = u16(code.offset+6)
                val debug = u32(code.offset+8)
                val units = u32(code.offset+12)
                val start = code.offset+16
                require(tries == 0 && debug == 0 && registers >= incoming &&
                    units in 1..MAX_UNITS && units <= (upper.getValue(code.offset)-start)/2)
                when (stub) {
                    Stub.VOID -> require(method.returnType == "V")
                    Stub.FALSE -> require(method.returnType == "Z" && registers > incoming && units >= 2)
                }
                planned += Edit(start,units,stub)
            }
            require(found == changes.keys && planned.size == changes.size)
        } catch (_: Exception) {
            return false
        }
        // Every old instruction is replaced. Keep the existing frame and
        // insns_size; the straight-line body ends with the requested return.
        for (edit in planned) {
            for (i in 0 until edit.units) b.putShort(edit.offset+i*2,0)
            when (edit.stub) {
                Stub.VOID -> b.putShort(edit.offset+(edit.units-1)*2,0x000e)
                Stub.FALSE -> {
                    b.putShort(edit.offset+(edit.units-2)*2,0x0012)
                    b.putShort(edit.offset+(edit.units-1)*2,0x000f)
                }
            }
        }
        hash().copyInto(bytes,12)
        b.putInt(8,checksum())
        return true
    }
}
