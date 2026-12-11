package org.redgreenbox.vkpatch

import java.io.File
import java.io.RandomAccessFile
import java.nio.charset.CodingErrorAction
import java.nio.ByteBuffer
import java.nio.file.Files
import java.nio.file.StandardOpenOption

/** Narrow, streaming ZIP32 alignment adapter for the shared APK pipeline. */
internal object AndroidZipAlign {
    private const val LIMIT = 0xffffffffL
    private const val LOCAL = 0x04034b50L
    private const val CENTRAL = 0x02014b50L
    private const val END = 0x06054b50L
    private const val DESCRIPTOR = 0x08074b50L
    private const val ALIGNMENT_EXTRA = 0xd935
    private data class Entry(
        val central: ByteArray, val name: ByteArray, val text: String,
        val offset: Long, val flags: Int, val method: Int,
        val crc: Long, val compressed: Long, val size: Long
    ) {
        val boundary: Int get() = if (method != 0 || text.endsWith('/')) 1 else if (text.endsWith(".so")) 16384 else 4
    }
    private data class Directory(val entries: List<Entry>, val offset: Long, val end: ByteArray)
    private data class Local(val fixed: ByteArray, val extra: ByteArray, val data: Long, val end: Long)
    private fun u16(b: ByteArray, p: Int): Int = (b[p].toInt() and 255) or ((b[p+1].toInt() and 255) shl 8)
    private fun u32(b: ByteArray, p: Int): Long = u16(b,p).toLong() or (u16(b,p+2).toLong() shl 16)
    private fun put16(b: ByteArray, p: Int, value: Int) {
        require(value in 0..65535)
        b[p] = value.toByte(); b[p+1] = (value shr 8).toByte()
    }
    private fun put32(b: ByteArray, p: Int, value: Long) {
        require(value in 0 until LIMIT)
        put16(b,p,(value and 65535).toInt()); put16(b,p+2,(value shr 16).toInt())
    }
    private fun read(f: RandomAccessFile, position: Long, count: Int): ByteArray {
        require(position >= 0 && count >= 0 && position <= f.length() - count) { "Повреждённая структура ZIP" }
        f.seek(position)
        return ByteArray(count).also { f.readFully(it) }
    }
    private fun directory(f: RandomAccessFile): Directory {
        val length = f.length()
        require(length in 22 until LIMIT) { "Поддерживается только ZIP32" }
        val tail = read(f, length - minOf(length,65557), minOf(length,65557).toInt())
        val at = (tail.size - 22 downTo 0).firstOrNull {
            u32(tail,it) == END && it + 22 + u16(tail,it+20) == tail.size
        } ?: error("Не найден конец ZIP")
        val end = tail.copyOfRange(at,tail.size)
        val count = u16(end,10)
        val size = u32(end,12)
        val offset = u32(end,16)
        require(u16(end,4) == 0 && u16(end,6) == 0 && u16(end,8) == count && count in 1..65534)
        require(size <= 64L*1024*1024 && offset + size == length - end.size)
        var cursor = offset
        val names = HashSet<String>()
        val entries = ArrayList<Entry>(count)
        repeat(count) {
            val fixed = read(f,cursor,46)
            require(u32(fixed,0) == CENTRAL)
            val nameSize = u16(fixed,28)
            val n = 46 + nameSize + u16(fixed,30) + u16(fixed,32)
            require(nameSize > 0 && cursor+n <= offset+size && u16(fixed,34) == 0)
            val row = read(f,cursor,n)
            val name = row.copyOfRange(46,46+nameSize)
            val text = Charsets.UTF_8.newDecoder().onMalformedInput(CodingErrorAction.REPORT)
                .onUnmappableCharacter(CodingErrorAction.REPORT).decode(ByteBuffer.wrap(name)).toString()
            require(names.add(text))
            val flags = u16(row,8)
            val method = u16(row,10)
            val compressed = u32(row,20)
            val expanded = u32(row,24)
            val local = u32(row,42)
            require(flags and 0x2041 == 0 && method in listOf(0,8))
            require(compressed < LIMIT && expanded < LIMIT && local + 30 <= offset)
            require(method != 0 || compressed == expanded)
            require((u32(row,38) shr 16) and 0xf000L != 0xa000L) { "Символьная ссылка в ZIP" }
            entries += Entry(row,name,text,local,flags,method,u32(row,16),compressed,expanded)
            cursor += n
        }
        require(cursor == offset+size)
        return Directory(entries,offset,end)
    }

    private fun local(f: RandomAccessFile, entry: Entry, limit: Long): Local {
        val h = read(f,entry.offset,30)
        require(u32(h,0) == LOCAL && u16(h,6) == entry.flags && u16(h,8) == entry.method)
        require(u16(h,26) == entry.name.size)
        require(read(f,entry.offset+30,entry.name.size).contentEquals(entry.name))
        val extra = read(f,entry.offset+30+entry.name.size,u16(h,28))
        val data = entry.offset + 30 + entry.name.size + extra.size
        val compressedEnd = data + entry.compressed
        require(compressedEnd <= limit)
        val fields = listOf(u32(h,14),u32(h,18),u32(h,22))
        val expected = listOf(entry.crc,entry.compressed,entry.size)
        var end = compressedEnd
        if (entry.flags and 8 != 0) {
            require(fields.zip(expected).all { (actual,wanted) -> actual == 0L || actual == wanted })
            val available = minOf(16L,limit-compressedEnd).toInt()
            require(available >= 12)
            val d = read(f,compressedEnd,available)
            val plain = listOf(u32(d,0),u32(d,4),u32(d,8)) == expected
            val signed = available >= 16 && u32(d,0) == DESCRIPTOR &&
                listOf(u32(d,4),u32(d,8),u32(d,12)) == expected
            require(plain != signed) { "Неоднозначный дескриптор ZIP" }
            end += if (signed) 16 else 12
        } else require(fields == expected)
        return Local(h,extra,data,end)
    }

    /** APK v2/v3 signature block is the only supported gap before the directory. */
    private fun signingGap(f: RandomAccessFile, start: Long, end: Long) {
        if (start == end) return
        require(end-start >= 32) { "Неизвестный промежуток ZIP" }
        val footer = read(f,end-24,24)
        require(footer.copyOfRange(8,24).contentEquals("APK Sig Block 42".toByteArray(Charsets.US_ASCII)))
        // apksig can prepend zero padding before the signing block (verity).
        // Derive the actual block start from the footer rather than assuming
        // it immediately follows the last local ZIP entry.
        val length = u32(footer,0)
        require(u32(footer,4) == 0L && length >= 24 && length <= end-start-8)
        val blockStart = end-length-8
        val head = read(f,blockStart,8)
        require(u32(head,0) == length && u32(head,4) == 0L)
        val padding = blockStart-start
        require(padding in 0..16383L) { "Слишком большой промежуток перед подписью APK" }
        if (padding != 0L) {
            require(blockStart % 4096L == 0L && read(f,start,padding.toInt()).all { it == 0.toByte() }) {
                "Некорректное заполнение перед подписью APK"
            }
        }
    }

    private fun validated(f: RandomAccessFile, d: Directory): List<Pair<Entry,Local>> {
        val entries = d.entries.sortedBy { it.offset }
        var previous = 0L
        var extraBytes = 0L
        val result = ArrayList<Pair<Entry,Local>>(entries.size)
        entries.forEachIndexed { index, e ->
            require(e.offset == previous) { "Перекрытие или промежуток записей ZIP" }
            val limit = entries.getOrNull(index+1)?.offset ?: d.offset
            val l = local(f,e,limit)
            previous = l.end
            extraBytes += l.extra.size
            require(extraBytes <= 64L * 1024 * 1024) { "Слишком много дополнительных полей ZIP" }
            result += e to l
        }
        signingGap(f,previous,d.offset)
        return result
    }

    private fun padding(extra: ByteArray, base: Long, boundary: Int): ByteArray {
        if (boundary == 1 || (base + extra.size) % boundary == 0L) return extra
        // Preserve structured non-alignment fields, remove old Android padding
        // and conventional trailing zero padding before creating a new field.
        val out = java.io.ByteArrayOutputStream(extra.size)
        var p = 0
        while (p < extra.size) {
            if (extra[p] == 0.toByte() && (p until extra.size).all { extra[it] == 0.toByte() }) break
            require(p+4 <= extra.size)
            val id = u16(extra,p)
            val n = u16(extra,p+2)
            require(p+4+n <= extra.size && id != 1) { "Неподдерживаемое дополнительное поле ZIP" }
            if (id != ALIGNMENT_EXTRA) out.write(extra,p,4+n)
            p += 4+n
        }
        val kept = out.toByteArray()
        if ((base+kept.size)%boundary == 0L) return kept
        val zero = ((boundary - (base+kept.size+6)%boundary)%boundary).toInt()
        val field = ByteArray(6+zero)
        put16(field,0,ALIGNMENT_EXTRA); put16(field,2,2+zero); put16(field,4,boundary)
        require(kept.size + field.size <= 65535)
        return kept+field
    }

    private fun transfer(input: RandomAccessFile, output: RandomAccessFile, start: Long, size: Long, block: ByteArray) {
        var offset = start
        var remaining = size
        // FileChannel can use an OS-assisted file-to-file transfer. Keep the
        // bounded buffered path for small entries and unsupported filesystems.
        while (remaining >= 256 * 1024) {
            val sent = try {
                input.channel.transferTo(offset,minOf(remaining,8L*1024*1024),output.channel)
            } catch (_: UnsupportedOperationException) { 0L }
            if (sent <= 0L) break
            require(sent <= remaining)
            offset += sent; remaining -= sent
        }
        input.seek(offset)
        while (remaining > 0) {
            val n = minOf(remaining,block.size.toLong()).toInt()
            input.readFully(block,0,n); output.write(block,0,n); remaining -= n
        }
    }

    /** Unchanged archive entries were already CRC-checked by the decoder.
     * Copy their compressed streams, not their inflated contents. The new
     * central directory contains only explicit retained/replacement entries.
     * Validate the result independently before publishing it.
     */
    fun compose(original: File, replacements: File, output: File,
                retained: Map<String,Pair<Long,Long>>): Int {
        require(original.isFile && replacements.isFile && !output.exists() &&
            original.canonicalFile != replacements.canonicalFile &&
            output.canonicalFile != original.canonicalFile &&
            output.canonicalFile != replacements.canonicalFile)
        require(retained.isNotEmpty())
        var created = false
        try {
            RandomAccessFile(original,"r").use { source ->
                RandomAccessFile(replacements,"r").use { changed ->
                    val old = directory(source)
                    val new = directory(changed)
                    val oldEntries = validated(source,old).associateBy { it.first.text }
                    val newEntries = validated(changed,new)
                    require(newEntries.none { it.first.text in retained })
                    require(newEntries.size + retained.size in 1..65534)
                    for ((name,meta) in retained) {
                        val entry = requireNotNull(oldEntries[name]).first
                        require(!entry.text.endsWith('/') && entry.size == meta.first && entry.crc == meta.second)
                    }
                    Files.newOutputStream(output.toPath(),StandardOpenOption.CREATE_NEW,StandardOpenOption.WRITE).use { created = true }
                    RandomAccessFile(output,"rw").use { target ->
                        val block = ByteArray(256*1024)
                        val rows = ArrayList<ByteArray>(newEntries.size+retained.size)
                        fun append(from: RandomAccessFile, entry: Entry, local: Local) {
                            val offset = target.filePointer
                            // This is a new archive; original extra fields,
                            // comments and alignment are not inherited.
                            val header = local.fixed.copyOf()
                            put16(header,28,0)
                            require(offset+30+entry.name.size+local.end-local.data < LIMIT)
                            target.write(header)
                            target.write(entry.name)
                            transfer(from,target,local.data,local.end-local.data,block)
                            val row = entry.central.copyOfRange(0,46+entry.name.size)
                            put16(row,30,0); put16(row,32,0); put32(row,42,offset)
                            rows += row
                        }
                        for ((entry,local) in newEntries) append(changed,entry,local)
                        for (name in retained.keys) {
                            val (entry,local) = oldEntries.getValue(name)
                            append(source,entry,local)
                        }
                        val centralOffset = target.filePointer
                        for (row in rows) target.write(row)
                        val end = ByteArray(22)
                        put32(end,0,END)
                        put16(end,8,rows.size); put16(end,10,rows.size)
                        put32(end,12,target.filePointer-centralOffset); put32(end,16,centralOffset)
                        require(target.filePointer+end.size < LIMIT)
                        target.write(end)
                    }
                }
            }
            return AndroidArchiveTools.verify(output)
        } catch (e: Throwable) {
            if (created) output.delete()
            throw e
        }
    }

    fun check(input: File): Int = RandomAccessFile(input,"r").use { f ->
        val d = directory(f)
        val entries = validated(f,d)
        for ((entry,local) in entries)
            require(local.data % entry.boundary == 0L) { "Неверное выравнивание: " + entry.text }
        entries.count { it.first.boundary > 1 }
    }

    fun align(input: File, output: File): Int {
        require(input.isFile && !output.exists() && input.canonicalFile != output.canonicalFile)
        AndroidArchiveTools.verify(input)
        var created = false
        try {
            RandomAccessFile(input,"r").use { source ->
                val d = directory(source)
                val entries = validated(source,d)
                Files.newOutputStream(output.toPath(),StandardOpenOption.CREATE_NEW,StandardOpenOption.WRITE).use { created = true }
                RandomAccessFile(output,"rw").use { target ->
                    val offsets = HashMap<Long,Long>()
                    val block = ByteArray(256 * 1024)
                    for ((entry,local) in entries) {
                        val offset = target.filePointer
                        offsets[entry.offset] = offset
                        val extra = padding(local.extra,offset+30+entry.name.size,entry.boundary)
                        val h = local.fixed.copyOf()
                        put16(h,28,extra.size)
                        require(offset+30+entry.name.size+extra.size+local.end-local.data < LIMIT)
                        target.write(h); target.write(entry.name); target.write(extra)
                        require(target.filePointer % entry.boundary == 0L)
                        transfer(source,target,local.data,local.end-local.data,block)
                    }
                    val centralOffset = target.filePointer
                    for (entry in d.entries) {
                        val row = entry.central.copyOf()
                        put32(row,42,offsets.getValue(entry.offset))
                        target.write(row)
                    }
                    val end = d.end.copyOf()
                    put32(end,12,target.filePointer-centralOffset)
                    put32(end,16,centralOffset)
                    require(target.filePointer+end.size < LIMIT)
                    target.write(end)
                }
            }
            val count = check(output)
            AndroidArchiveTools.verify(output)
            return count
        } catch (e: Throwable) {
            if (created) output.delete()
            throw e
        }
    }
}
