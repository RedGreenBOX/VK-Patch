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
            entry(zip, "assets/deflated.bin", resource)
            entry(zip, "lib/arm64-v8a/libexample.so", lib, true)
            entry(zip, "META-INF/OLD.SF", byteArrayOf(1))
        }
        val framework = File(root, "framework").apply { mkdir() }
        val decoded = File(root, "decoded")
        val tools = AndroidDexTools()
        tools.decode(input, decoded, framework, 1)
        assertTrue(framework.listFiles()!!.single().listFiles()!!.isEmpty())
        val smali = File(decoded, "smali/Primary.smali")
        assertTrue(smali.isFile)
        assertTrue(File(decoded, "smali_classes2/Secondary.smali").isFile)
        val text = smali.readText()
        assertTrue(text.contains("const/4 v0, 0x1"))
        smali.writeText(text.replace("const/4 v0, 0x1", "const/4 v0, 0x2"))
        val output = File(root, "rebuilt.apk")
        tools.rebuild(decoded, output, framework, 1)
        ZipFile(output).use { zip ->
            assertEquals(6, zip.size())
            fun read(name: String) = zip.getInputStream(zip.getEntry(name)).use { it.readBytes() }
            assertArrayEquals(manifest, read("AndroidManifest.xml"))
            assertArrayEquals(resource, read("resources.arsc"))
            assertArrayEquals(resource, read("assets/deflated.bin"))
            assertEquals(ZipEntry.DEFLATED, zip.getEntry("assets/deflated.bin").method)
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

    @Test fun copiesUntouchedDexExactlyAndRebuildsOnlyChangedPartition() = temp { root ->
        val input = File(root, "selective.apk")
        val primary = makeDex(root, "Primary")
        val secondary = makeDex(root, "Secondary")
        ZipOutputStream(input.outputStream()).use { zip ->
            entry(zip, "classes.dex", primary, true)
            entry(zip, "classes2.dex", secondary)
            entry(zip, "AndroidManifest.xml", byteArrayOf(3,0,8,0,8,0,0,0), true)
        }
        val framework = File(root, "framework").apply { mkdir() }
        val decoded = File(root, "decoded")
        val tools = AndroidDexTools()
        tools.decode(input, decoded, framework, 1)
        // The shared core stages an unchanged DEX and removes its Smali directory.
        File(decoded, "classes.dex").writeBytes(primary)
        assertTrue(File(decoded, "smali").deleteRecursively())
        val changed = File(decoded, "smali_classes2/Secondary.smali")
        val before = changed.readText()
        assertTrue(before.contains("const/4 v0, 0x1"))
        changed.writeText(before.replace("const/4 v0, 0x1", "const/4 v0, 0x2"))
        val output = File(root, "rebuilt.apk")
        tools.rebuild(decoded, output, framework, 1)
        ZipFile(output).use { zip ->
            fun read(name: String) = zip.getInputStream(zip.getEntry(name)).use { it.readBytes() }
            assertArrayEquals(primary, read("classes.dex"))
            assertEquals(ZipEntry.STORED, zip.getEntry("classes.dex").method)
            val split = DexBackedDexFile(null, read("classes2.dex"))
            val instruction = split.classes.single().methods.single().implementation!!.instructions.first()
            assertEquals(2, (instruction as com.android.tools.smali.dexlib2.iface.instruction.NarrowLiteralInstruction).narrowLiteral)
        }
        assertArrayEquals(primary, File(decoded, "classes.dex").readBytes())
        assertTrue(framework.listFiles()!!.single().listFiles()!!.isEmpty())
    }

    @Test fun ownerScopedModificationPreservesUnrelatedPartitionWithoutSmali() = temp { root ->
        val input = File(root,"targeted.apk")
        val primary = makeDex(root,"Primary")
        val secondary = makeDex(root,"Secondary")
        ZipOutputStream(input.outputStream()).use { zip ->
            entry(zip,"classes.dex",primary)
            entry(zip,"classes2.dex",secondary)
            entry(zip,"AndroidManifest.xml",byteArrayOf(3,0,8,0,8,0,0,0),true)
        }
        val framework = File(root,"framework").apply { mkdir() }
        val decoded = File(root,"decoded")
        val tools = AndroidDexTools()
        val messages = mutableListOf<String>()
        tools.decode(input,decoded,framework,1,modifyOwners = setOf("LSecondary;")) { messages += it }
        assertFalse(File(decoded,"smali").exists())
        assertArrayEquals(primary,File(decoded,"classes.dex").readBytes())
        val changed = File(decoded,"smali_classes2/Secondary.smali")
        assertTrue(changed.isFile)
        changed.writeText(changed.readText().replace("const/4 v0, 0x1","const/4 v0, 0x2"))
        val output = File(root,"rebuilt.apk")
        tools.rebuild(decoded,output,framework,1)
        ZipFile(output).use { zip ->
            assertArrayEquals(primary,zip.getInputStream(zip.getEntry("classes.dex")).use { it.readBytes() })
            val result = zip.getInputStream(zip.getEntry("classes2.dex")).use { it.readBytes() }
            val instruction = DexBackedDexFile(null,result).classes.single().methods.single().implementation!!.instructions.first()
            assertEquals(2,(instruction as com.android.tools.smali.dexlib2.iface.instruction.NarrowLiteralInstruction).narrowLiteral)
        }
        assertTrue(messages.any { it.contains("сохранено 1/2 DEX") })
    }

    @Test fun fullPartitionAcceptsAddedClassAndKeepsOtherDexUnchanged() = temp { root ->
        val input = File(root, "injected.apk")
        val primary = makeDex(root, "Primary")
        val secondary = makeDex(root, "Secondary")
        makeDex(root, "Added")
        ZipOutputStream(input.outputStream()).use { zip ->
            entry(zip, "classes.dex", primary)
            entry(zip, "classes2.dex", secondary)
            entry(zip, "AndroidManifest.xml", byteArrayOf(3, 0, 8, 0, 8, 0, 0, 0), true)
        }
        val framework = File(root, "framework").apply { mkdir() }
        val decoded = File(root, "decoded")
        val tools = AndroidDexTools()
        tools.decode(input, decoded, framework, 1,
            modifyPlan = AndroidDexSelection(emptySet(), fullDEX = setOf("classes2.dex")))
        File(root, "Added.smali").copyTo(File(decoded, "smali_classes2/Added.smali"))
        val output = File(root, "rebuilt.apk")
        tools.rebuild(decoded, output, framework, 1)
        ZipFile(output).use { zip ->
            assertArrayEquals(primary, zip.getInputStream(zip.getEntry("classes.dex")).use { it.readBytes() })
            val edited = zip.getInputStream(zip.getEntry("classes2.dex")).use { it.readBytes() }
            assertEquals(setOf("LSecondary;", "LAdded;"), DexBackedDexFile(null, edited).classes.map { it.type }.toSet())
        }
    }

    @Test fun selectedClassesMergeWithUntouchedClassesInSameDex() = temp { root ->
        makeDex(root,"Primary")
        makeDex(root,"Secondary")
        val combined = File(root,"combined.dex")
        val options = SmaliOptions().apply { apiLevel = 23; jobs = 1; outputDexFile = combined.path }
        assertTrue(Smali.assemble(options,File(root,"Primary.smali").path,File(root,"Secondary.smali").path))
        val input = File(root,"selected.apk")
        ZipOutputStream(input.outputStream()).use { zip ->
            entry(zip,"classes.dex",combined.readBytes())
            entry(zip,"AndroidManifest.xml",byteArrayOf(3,0,8,0,8,0,0,0),true)
        }
        val framework = File(root,"framework").apply { mkdir() }
        val decoded = File(root,"decoded")
        val tools = AndroidDexTools()
        tools.decode(input,decoded,framework,1,modifyOwners = setOf("LSecondary;"))
        assertFalse(File(decoded,"smali/Primary.smali").exists())
        val changed = File(decoded,"smali/Secondary.smali")
        changed.writeText(changed.readText().replace("const/4 v0, 0x1","const/4 v0, 0x2"))
        val output = File(root,"rebuilt.apk")
        tools.rebuild(decoded,output,framework,1)
        ZipFile(output).use { zip ->
            val bytes = zip.getInputStream(zip.getEntry("classes.dex")).use { it.readBytes() }
            val result = DexBackedDexFile(null,bytes)
            assertEquals(setOf("LPrimary;","LSecondary;"),result.classes.map { it.type }.toSet())
            for (cls in result.classes) {
                val op = cls.methods.single().implementation!!.instructions.first()
                assertEquals(if (cls.type == "LSecondary;") 2 else 1,
                    (op as com.android.tools.smali.dexlib2.iface.instruction.NarrowLiteralInstruction).narrowLiteral)
            }
        }
    }

    @Test fun binaryCandidateSelectionFindsExactOwnersFlagsAndReferences() = temp { root ->
        makeDex(root,"Unrelated")
        val callers = File(root,"Caller.smali")
        callers.writeText("""
            .class public LCaller;
            .super Ljava/lang/Object;
            .method public static collect(Landroid/content/pm/PackageManager;)V
                .locals 1
                const/4 v0, 0x0
                invoke-virtual {p0, v0}, Landroid/content/pm/PackageManager;->getInstalledApplications(I)Ljava/util/List;
                return-void
            .end method
        """.trimIndent())
        val flag = File(root,"Flag.smali")
        flag.writeText("""
            .class public LFlag;
            .super Ljava/lang/Object;
            .method public static adFlag()Z
                .locals 1
                const/4 v0, 0x1
                return v0
            .end method
        """.trimIndent())
        val combined = File(root,"combined.dex")
        val options = SmaliOptions().apply { apiLevel = 23; jobs = 1; outputDexFile = combined.path }
        assertTrue(Smali.assemble(options,File(root,"Unrelated.smali").path,callers.path,flag.path))
        val classes = DexBackedDexFile(null,combined.readBytes()).classes
        val selection = AndroidDexSelection(emptySet(),setOf("adFlag"),setOf("Landroid/content/pm/PackageManager;"))
        assertEquals(setOf("LCaller;","LFlag;"),classes.filter(selection::includes).map { it.type }.toSet())
        val dex = DexBackedDexFile(null,combined.readBytes())
        val scoped = AndroidDexSelection(emptySet(),setOf("adFlag","missingFlag"),
            setOf("Landroid/content/pm/PackageManager;","Lmissing/Owner;")).forPartition(dex)
        assertEquals(setOf("adFlag"),scoped.flags)
        assertEquals(setOf("Landroid/content/pm/PackageManager;"),scoped.references)
        assertEquals(setOf("LCaller;","LFlag;"),classes.filter(scoped::includes).map { it.type }.toSet())
        val empty = AndroidDexSelection(emptySet(),setOf("missingFlag"),setOf("Lmissing/Owner;")).forPartition(dex)
        assertTrue(empty.flags.isEmpty() && empty.references.isEmpty())
        assertTrue(classes.none(empty::includes))
        assertEquals(setOf("LUnrelated;"),classes.filter(AndroidDexSelection(setOf("LUnrelated;"))::includes).map { it.type }.toSet())
    }

    @Test fun inPlaceStubPreservesDexSizeAndOtherClass() = temp { root ->
        makeDex(root,"Primary")
        val stub = File(root,"Stub.smali")
        stub.writeText("""
            .class public LStub;
            .super Ljava/lang/Object;
            .method public static report()V
                .locals 1
                const/4 v0, 0x1
                return-void
            .end method
        """.trimIndent())
        val original = File(root,"original.dex")
        val opts = SmaliOptions().apply { apiLevel = 23; jobs = 1; outputDexFile = original.path }
        assertTrue(Smali.assemble(opts,File(root,"Primary.smali").path,stub.path))
        val before = original.readBytes()
        val after = before.copyOf()
        assertTrue(AndroidDEXInPlace.rewrite(after,mapOf("LStub;->report()V" to AndroidDEXInPlace.Stub.VOID)))
        assertEquals(before.size,after.size)
        val result = DexBackedDexFile(null,after)
        val primary = result.classes.first { it.type == "LPrimary;" }.methods.single()
        assertEquals(1,(primary.implementation!!.instructions.first() as com.android.tools.smali.dexlib2.iface.instruction.NarrowLiteralInstruction).narrowLiteral)
        val report = result.classes.first { it.type == "LStub;" }.methods.single()
        assertEquals(listOf(com.android.tools.smali.dexlib2.Opcode.NOP,com.android.tools.smali.dexlib2.Opcode.RETURN_VOID),
            report.implementation!!.instructions.map { it.opcode })
        val rejected = before.copyOf()
        assertFalse(AndroidDEXInPlace.rewrite(rejected,mapOf("LStub;->missing()V" to AndroidDEXInPlace.Stub.VOID)))
        assertArrayEquals(before,rejected)
        val corrupt = before.copyOf().also { it[8] = (it[8].toInt() xor 1).toByte() }
        val saved = corrupt.copyOf()
        assertFalse(AndroidDEXInPlace.rewrite(corrupt,mapOf("LStub;->report()V" to AndroidDEXInPlace.Stub.VOID)))
        assertArrayEquals(saved,corrupt)
    }

    @Test fun selectedSimpleStubUsesDirectWriterWithoutAssemblingPartition() = temp { root ->
        makeDex(root,"Primary")
        val stub = File(root,"Stub.smali")
        stub.writeText("""
            .class public LStub;
            .super Ljava/lang/Object;
            .method public static enabled()Z
                .locals 1
                const/4 v0, 0x1
                return v0
            .end method
        """.trimIndent())
        val original = File(root,"original.dex")
        val opts = SmaliOptions().apply { apiLevel = 23; jobs = 1; outputDexFile = original.path }
        assertTrue(Smali.assemble(opts,File(root,"Primary.smali").path,stub.path))
        val input = File(root,"input.apk")
        ZipOutputStream(input.outputStream()).use { zip ->
            entry(zip,"classes.dex",original.readBytes())
            entry(zip,"AndroidManifest.xml",byteArrayOf(3,0,8,0,8,0,0,0))
        }
        val framework = File(root,"framework").apply { mkdir() }
        val decoded = File(root,"decoded")
        val tools = AndroidDexTools()
        tools.decode(input,decoded,framework,1,modifyOwners = setOf("LStub;"))
        val source = File(decoded,"smali/Stub.smali")
        source.writeText(source.readText().replace("const/4 v0, 0x1","const/4 v0, 0x0"))
        val output = File(root,"output.apk")
        val messages = mutableListOf<String>()
        tools.rebuild(decoded,output,framework,1) { messages += it }
        assertTrue(messages.toString(),messages.any { it.contains("прямая запись 1 тел") })
        ZipFile(output).use { zip ->
            val bytes = zip.getInputStream(zip.getEntry("classes.dex")).use { it.readBytes() }
            assertEquals(original.length(),bytes.size.toLong())
            val method = DexBackedDexFile(null,bytes).classes.first { it.type == "LStub;" }.methods.single()
            assertEquals(0,(method.implementation!!.instructions.first() as com.android.tools.smali.dexlib2.iface.instruction.NarrowLiteralInstruction).narrowLiteral)
        }
    }

    @Test fun selectedRebuildStreamsUnchangedResources() = temp { root ->
        val primary = makeDex(root,"Primary")
        val secondary = makeDex(root,"Secondary")
        val asset = ByteArray(16384) { (it % 239).toByte() }
        val input = File(root,"input.apk")
        ZipOutputStream(input.outputStream()).use { zip ->
            entry(zip,"classes.dex",primary)
            entry(zip,"classes2.dex",secondary)
            entry(zip,"AndroidManifest.xml",byteArrayOf(3,0,8,0,8,0,0,0),true)
            entry(zip,"assets/stored.bin",asset,true)
            entry(zip,"assets/compressed.bin",asset,false)
        }
        val framework = File(root,"framework").apply { mkdir() }
        val decoded = File(root,"decoded")
        val tools = AndroidDexTools()
        tools.decode(input,decoded,framework,1,modifyOwners = setOf("LSecondary;"))
        assertFalse(File(decoded,"assets").exists())
        val changed = File(decoded,"smali_classes2/Secondary.smali")
        changed.writeText(changed.readText().replace("const/4 v0, 0x1","const/4 v0, 0x2"))
        val result = File(root,"output.apk")
        tools.rebuild(decoded,result,framework,1)
        ZipFile(result).use { zip ->
            assertArrayEquals(asset,zip.getInputStream(zip.getEntry("assets/stored.bin")).use { it.readBytes() })
            assertArrayEquals(asset,zip.getInputStream(zip.getEntry("assets/compressed.bin")).use { it.readBytes() })
            assertEquals(ZipEntry.STORED,zip.getEntry("assets/stored.bin").method)
            assertEquals(ZipEntry.DEFLATED,zip.getEntry("assets/compressed.bin").method)
            assertArrayEquals(primary,zip.getInputStream(zip.getEntry("classes.dex")).use { it.readBytes() })
        }
    }

    @Test fun analysisPlanDoesNotStageDexOrResources() = temp { root ->
        val primary = makeDex(root,"Primary")
        val secondary = makeDex(root,"Secondary")
        val input = File(root,"input.apk")
        ZipOutputStream(input.outputStream()).use { zip ->
            entry(zip,"classes.dex",primary)
            entry(zip,"classes2.dex",secondary)
            entry(zip,"AndroidManifest.xml",byteArrayOf(3,0,8,0,8,0,0,0))
            entry(zip,"assets/large.bin",ByteArray(8192))
        }
        val framework = File(root,"framework").apply { mkdir() }
        val decoded = File(root,"decoded")
        val tools = AndroidDexTools()
        tools.decode(input,decoded,framework,1,analysisOnly = true,
            analysisPlan = AndroidDexSelection(setOf("LSecondary;")))
        assertFalse(File(decoded,"classes.dex").exists())
        assertFalse(File(decoded,"classes2.dex").exists())
        assertFalse(File(decoded,"smali").exists())
        assertFalse(File(decoded,"assets").exists())
        assertTrue(File(decoded,"smali_classes2/Secondary.smali").isFile)
        assertTrue(File(decoded,"AndroidManifest.xml").isFile)
        try {
            tools.rebuild(decoded,File(root,"output.apk"),framework,1)
            fail("Analysis project must not be rebuildable")
        } catch (_: IllegalStateException) {}
        catch (_: IllegalArgumentException) {}
    }

    @Test fun directBinaryPlanNeedsNoSmaliAndRejectsChangedSource() = temp { root ->
        val stub = File(root,"Stub.smali")
        stub.writeText("""
            .class public LStub;
            .super Ljava/lang/Object;
            .method public static report()V
                .locals 1
                const/4 v0, 0x1
                return-void
            .end method
        """.trimIndent())
        val raw = File(root,"stub.dex")
        val opts = SmaliOptions().apply { apiLevel = 23; jobs = 1; outputDexFile = raw.path }
        assertTrue(Smali.assemble(opts,stub.path))
        val first = raw.readBytes()
        val second = makeDex(root,"Secondary")
        fun sha(data: ByteArray) = java.security.MessageDigest.getInstance("SHA-256").digest(data)
            .joinToString("") { "%02x".format(it.toInt() and 255) }
        val input = File(root,"input.apk")
        ZipOutputStream(input.outputStream()).use { zip ->
            entry(zip,"classes.dex",first)
            entry(zip,"classes2.dex",second)
            entry(zip,"AndroidManifest.xml",byteArrayOf(3,0,8,0,8,0,0,0))
        }
        val plan = mapOf("classes.dex" to AndroidDexTools.BinaryPartition(sha(first),setOf("LStub;->report()V")),
            "classes2.dex" to AndroidDexTools.BinaryPartition(sha(second),emptySet()))
        val framework = File(root,"framework").apply { mkdir() }
        val decoded = File(root,"decoded")
        val tools = AndroidDexTools()
        try {
            tools.decode(input,decoded,framework,1,binaryPlan = plan +
                ("classes2.dex" to AndroidDexTools.BinaryPartition("0".repeat(64),emptySet())))
            fail("Expected digest rejection")
        } catch (_: IllegalArgumentException) {
            assertFalse(decoded.exists())
        }
        tools.decode(input,decoded,framework,1,binaryPlan = plan)
        assertFalse(File(decoded,"smali").exists())
        assertFalse(File(decoded,"smali_classes2").exists())
        val result = File(root,"output.apk")
        tools.rebuild(decoded,result,framework,1)
        ZipFile(result).use { zip ->
            assertArrayEquals(second,zip.getInputStream(zip.getEntry("classes2.dex")).use { it.readBytes() })
            val data = zip.getInputStream(zip.getEntry("classes.dex")).use { it.readBytes() }
            assertEquals(first.size,data.size)
            val method = DexBackedDexFile(null,data).classes.single().methods.single()
            assertEquals(listOf(com.android.tools.smali.dexlib2.Opcode.NOP,com.android.tools.smali.dexlib2.Opcode.RETURN_VOID),
                method.implementation!!.instructions.map { it.opcode })
        }
    }

    @Test fun rejectsAmbiguousRawAndSmaliPartition() = temp { root ->
        val input = File(root, "ambiguous.apk")
        val primary = makeDex(root, "Primary")
        ZipOutputStream(input.outputStream()).use { zip ->
            entry(zip, "classes.dex", primary)
            entry(zip, "AndroidManifest.xml", byteArrayOf(3,0,8,0,8,0,0,0))
        }
        val framework = File(root, "framework").apply { mkdir() }
        val decoded = File(root, "decoded")
        val tools = AndroidDexTools()
        tools.decode(input, decoded, framework, 1)
        File(decoded, "classes.dex").writeBytes(primary)
        val output = File(root, "rebuilt.apk")
        assertThrows(IllegalArgumentException::class.java) {
            tools.rebuild(decoded, output, framework, 1)
        }
        assertFalse(output.exists())
    }

    @Test fun analysisOnlySkipsOpaqueResourcesAndCannotRebuild() = temp { root ->
        val input = File(root, "analysis.apk")
        val primary = makeDex(root, "Primary")
        val secondary = makeDex(root, "Secondary")
        val manifest = byteArrayOf(3,0,8,0,8,0,0,0)
        ZipOutputStream(input.outputStream()).use { zip ->
            entry(zip, "classes.dex", primary)
            entry(zip, "classes2.dex", secondary)
            entry(zip, "AndroidManifest.xml", manifest, true)
            entry(zip, "resources.arsc", ByteArray(4096))
            entry(zip, "assets/example", ByteArray(8192))
            entry(zip, "lib/arm64-v8a/libexample.so", ByteArray(4096), true)
        }
        val framework = File(root, "framework").apply { mkdir() }
        val decoded = File(root, "decoded")
        val tools = AndroidDexTools()
        assertEquals(6, AndroidArchiveTools.verify(input))
        val messages = mutableListOf<String>()
        tools.decode(input, decoded, framework, 1, analysisOnly = true) { messages += it }
        assertTrue(File(decoded, "smali/Primary.smali").isFile)
        assertTrue(File(decoded, "smali_classes2/Secondary.smali").isFile)
        assertArrayEquals(manifest, File(decoded, "AndroidManifest.xml").readBytes())
        assertFalse(File(decoded, "resources.arsc").exists())
        assertFalse(File(decoded, "assets").exists())
        assertFalse(File(decoded, "lib").exists())
        assertTrue(messages.any { it.contains("DEX 2/2") })
        assertTrue(messages.any { it.contains("CRC и декомпиляция: 6 записей") })
        val output = File(root, "rebuilt.apk")
        assertThrows(IllegalArgumentException::class.java) { tools.rebuild(decoded, output, framework, 1) }
        assertFalse(output.exists())
    }

    @Test fun ownerScopedAnalysisDecodesOnlyExactClassesAndForbidsRebuild() = temp { root ->
        val input = File(root, "select.apk")
        val primary = makeDex(root, "Primary")
        val secondary = makeDex(root, "Secondary")
        ZipOutputStream(input.outputStream()).use { zip ->
            entry(zip, "classes.dex", primary)
            entry(zip, "classes2.dex", secondary)
            entry(zip, "AndroidManifest.xml", byteArrayOf(3,0,8,0,8,0,0,0), true)
        }
        val framework = File(root, "framework").apply { mkdir() }
        val decoded = File(root, "decoded")
        val full = File(root, "full")
        AndroidDexTools().decode(input, full, framework, 1, analysisOnly = true)
        val tools = AndroidDexTools()
        val messages = mutableListOf<String>()
        tools.decode(input, decoded, framework, 1, analysisOnly = true,
            analysisOwners = setOf("LSecondary;","LMissing;")) { messages += it }
        assertFalse(File(decoded, "smali/Primary.smali").exists())
        assertEquals(File(full, "smali_classes2/Secondary.smali").readText(),
            File(decoded, "smali_classes2/Secondary.smali").readText())
        assertTrue(messages.any { it.contains("декомпилировано 1/2") })
        assertThrows(IllegalArgumentException::class.java) {
            tools.rebuild(decoded, File(root, "out.apk"), framework, 1)
        }
        assertThrows(IllegalArgumentException::class.java) {
            AndroidDexTools().decode(input, File(root,"bad"), framework,1,
                analysisOwners = setOf("LPrimary;"))
        }
    }

    @Test fun decodeChecksCRCOfDiscardedResourcesAndSignatures() = temp { root ->
        val dex = makeDex(root, "Primary")
        val payload = byteArrayOf(91, 82, 73, 64, 55, 46, 37, 28, 19, 10)
        for ((name, analysis) in listOf(
            "assets/ignored.bin" to true,
            "META-INF/OLD.SF" to true,
            "META-INF/OLD.SF" to false,
            "resources.arsc" to false
        )) {
            val input = File(root, "bad.apk")
            ZipOutputStream(input.outputStream()).use { zip ->
                entry(zip, "classes.dex", dex)
                entry(zip, "AndroidManifest.xml", byteArrayOf(3,0,8,0,8,0,0,0))
                entry(zip, name, payload, true)
            }
            val bytes = input.readBytes()
            val offsets = (0..bytes.size-payload.size).filter { offset ->
                payload.indices.all { bytes[offset + it] == payload[it] }
            }
            assertEquals(1, offsets.size)
            val offset = offsets.single()
            bytes[offset] = (bytes[offset].toInt() xor 1).toByte()
            input.writeBytes(bytes)
            val framework = File(root, "framework").apply { check(mkdir()) }
            val decoded = File(root, "decoded")
            val failure = assertThrows(IllegalArgumentException::class.java) {
                AndroidDexTools().decode(input, decoded, framework, 1, analysisOnly = analysis)
            }
            assertTrue(failure.message.orEmpty().contains("CRC"))
            assertFalse(decoded.exists())
            assertTrue(framework.listFiles()!!.isEmpty())
            framework.delete()
        }
    }

    @Test fun rejectsTruncatedDexWithoutLeavingWorkspace() = temp { root ->
        val input = File(root, "bad-dex.apk")
        ZipOutputStream(input.outputStream()).use { zip ->
            entry(zip, "classes.dex", byteArrayOf(100,101,120,10,48,51,53,0))
            entry(zip, "AndroidManifest.xml", byteArrayOf(3,0,8,0,8,0,0,0))
        }
        val framework = File(root, "framework").apply { mkdir() }
        val decoded = File(root, "decoded")
        assertThrows(Exception::class.java) {
            AndroidDexTools().decode(input, decoded, framework, 1)
        }
        assertFalse(decoded.exists())
        assertTrue(framework.listFiles()!!.isEmpty())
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
