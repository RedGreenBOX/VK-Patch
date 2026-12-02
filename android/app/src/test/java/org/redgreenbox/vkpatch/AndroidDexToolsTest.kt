package org.redgreenbox.vkpatch

import com.android.tools.smali.smali.Smali
import com.android.tools.smali.smali.SmaliOptions
import com.android.tools.smali.dexlib2.dexbacked.DexBackedDexFile
import java.io.File
import java.nio.file.Files
import java.util.zip.CRC32
import java.util.zip.ZipEntry
import java.util.zip.ZipFile
import java.util.zip.ZipOutputStream
import org.junit.Assert.*
import org.junit.Test

class AndroidDexToolsTest {
    private fun temp(block: (File) -> Unit) {
        val root = Files.createTempDirectory("vkpatch-dex-test").toFile()
        try { block(root) } finally { root.deleteRecursively() }
    }

    private fun makeDex(root: File, type: String): ByteArray {
        val smali = File(root, "$type.smali")
        smali.writeText("""
            .class public L$type;
            .super Ljava/lang/Object;

            .method public static value()I
                .locals 1
                const/4 v0, 0x1
                return v0
            .end method
        """.trimIndent())
        val dex = File(root, "$type.dex")
        val opts = SmaliOptions().apply { apiLevel = 23; jobs = 1; outputDexFile = dex.path }
        assertTrue(Smali.assemble(opts, smali.path))
        return dex.readBytes()
    }

    private fun entry(zip: ZipOutputStream, name: String, data: ByteArray, stored: Boolean = false) {
        val checksum = CRC32().apply { update(data) }.value
        zip.putNextEntry(ZipEntry(name).apply {
            if (stored) {
                method = ZipEntry.STORED
                size = data.size.toLong()
                compressedSize = size
                crc = checksum
            }
        })
        zip.write(data)
        zip.closeEntry()
    }

    @Test fun multiDexRoundTripPreservesRawResourcesAndCompression() = temp { root ->
        val manifest = byteArrayOf(3, 0, 8, 0, 8, 0, 0, 0)
        val resource = ByteArray(4096) { (it % 127).toByte() }
        val lib = byteArrayOf(1, 2, 3, 4)
        val input = File(root, "sample.apk")
        val primary = makeDex(root, "Primary")
        val secondary = makeDex(root, "Secondary")
        ZipOutputStream(input.outputStream()).use { zip ->
            entry(zip, "classes.dex", primary)
            entry(zip, "classes2.dex", secondary)
            entry(zip, "AndroidManifest.xml", manifest, true)
            entry(zip, "resources.arsc", resource, true)
            entry(zip, "lib/arm64-v8a/libexample.so", lib, true)
            entry(zip, "META-INF/OLD.SF", byteArrayOf(1))
        }
        val framework = File(root, "framework").apply { mkdir() }
        val decoded = File(root, "decoded")
        val tools = AndroidDexTools()
        tools.decode(input, decoded, framework, 1)
        val smali = File(decoded, "smali/Primary.smali")
        assertTrue(smali.isFile)
        assertTrue(File(decoded, "smali_classes2/Secondary.smali").isFile)
        val text = smali.readText()
        assertTrue(text.contains("const/4 v0, 0x1"))
        smali.writeText(text.replace("const/4 v0, 0x1", "const/4 v0, 0x2"))
        val output = File(root, "rebuilt.apk")
        tools.rebuild(decoded, output, framework, 1)
        ZipFile(output).use { zip ->
            assertEquals(5, zip.size())
            fun read(name: String) = zip.getInputStream(zip.getEntry(name)).use { it.readBytes() }
            assertArrayEquals(manifest, read("AndroidManifest.xml"))
            assertArrayEquals(resource, read("resources.arsc"))
            assertArrayEquals(lib, read("lib/arm64-v8a/libexample.so"))
            assertEquals(ZipEntry.STORED, zip.getEntry("resources.arsc").method)
            assertEquals(ZipEntry.STORED, zip.getEntry("lib/arm64-v8a/libexample.so").method)
            assertNull(zip.getEntry("META-INF/OLD.SF"))
            val rebuiltDex = DexBackedDexFile(null, read("classes.dex"))
            assertEquals(setOf("LPrimary;"), rebuiltDex.classes.map { it.type }.toSet())
            val method = rebuiltDex.classes.single().methods.single()
            val instruction = method.implementation!!.instructions.first()
            assertEquals(2, (instruction as com.android.tools.smali.dexlib2.iface.instruction.NarrowLiteralInstruction).narrowLiteral)
            val split = DexBackedDexFile(null, read("classes2.dex"))
            assertEquals(setOf("LSecondary;"), split.classes.map { it.type }.toSet())
        }
        assertThrows(IllegalArgumentException::class.java) {
            tools.rebuild(decoded, output, framework, 1)
        }
    }

    @Test fun rejectsRawSmaliPathCollision() = temp { root ->
        val input = File(root, "bad.apk")
        val dex = makeDex(root, "Primary")
        ZipOutputStream(input.outputStream()).use { zip ->
            entry(zip, "classes.dex", dex)
            entry(zip, "AndroidManifest.xml", byteArrayOf(1))
            entry(zip, "smali/Injected.smali", byteArrayOf(2))
        }
        val framework = File(root, "framework").apply { mkdir() }
        val decoded = File(root, "decoded")
        assertThrows(IllegalArgumentException::class.java) {
            AndroidDexTools().decode(input, decoded, framework, 1)
        }
        assertFalse(decoded.exists())
        assertTrue(framework.listFiles()!!.isEmpty())
    }
}
