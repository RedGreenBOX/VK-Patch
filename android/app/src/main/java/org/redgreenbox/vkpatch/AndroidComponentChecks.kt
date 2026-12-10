package org.redgreenbox.vkpatch

import java.io.File
import java.io.ByteArrayOutputStream
import com.android.tools.smali.smali.Smali
import com.android.tools.smali.smali.SmaliOptions
import com.android.tools.smali.dexlib2.dexbacked.DexBackedDexFile
import com.android.tools.smali.dexlib2.iface.instruction.NarrowLiteralInstruction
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

    private fun isolated(cache: File, action: (File) -> String): String {
        val root = Files.createTempDirectory(cache.toPath(), "mobile-component-").toFile()
        try { return action(root) } finally { root.deleteRecursively() }
    }

    private fun entry(zip: ZipOutputStream, name: String, data: ByteArray, stored: Boolean = false) {
        zip.putNextEntry(ZipEntry(name).apply {
            if (stored) {
                method = ZipEntry.STORED
                size = data.size.toLong()
                compressedSize = size
                crc = CRC32().apply { update(data) }.value
            }
        })
        zip.write(data)
        zip.closeEntry()
    }

    fun checkDex(cache: File): String = isolated(cache) { root ->
        val source = File(root, "Probe.smali")
        source.writeText("""
            .class public LProbe;
            .super Ljava/lang/Object;
            .method public static value()I
                .locals 1
                const/4 v0, 0x1
                return v0
            .end method
        """.trimIndent())
        val dex = File(root, "initial.dex")
        val opts = SmaliOptions().apply { apiLevel = 23; jobs = 1; outputDexFile = dex.path }
        check(Smali.assemble(opts, source.path))
        val input = File(root, "input.apk")
        val binaryManifest = manifest(28)
        // Opaque resource bytes: this checks exact preservation, not AAPT2 compilation.
        val resources = ByteArray(257) { it.toByte() }
        ZipOutputStream(input.outputStream()).use {
            entry(it, "classes.dex", dex.readBytes())
            entry(it, "AndroidManifest.xml", binaryManifest, true)
            entry(it, "resources.arsc", resources, true)
        }
        val framework = File(root, "framework").apply { check(mkdir()) }
        val decoded = File(root, "decoded")
        val adapter = AndroidDexTools()
        adapter.decode(input, decoded, framework, 1)
        val smali = File(decoded, "smali/Probe.smali")
        val before = smali.readText()
        check(before.contains("const/4 v0, 0x1"))
        smali.writeText(before.replace("const/4 v0, 0x1", "const/4 v0, 0x2"))
        val rebuilt = File(root, "rebuilt.apk")
        adapter.rebuild(decoded, rebuilt, framework, 1)
        check(AndroidArchiveTools.verify(rebuilt) == 3)
        ZipFile(rebuilt).use { zip ->
            fun read(name: String) = zip.getInputStream(requireNotNull(zip.getEntry(name))).use { it.readBytes() }
            val result = DexBackedDexFile(null, read("classes.dex"))
            val instruction = result.classes.single().methods.single().implementation!!.instructions.first()
            check((instruction as NarrowLiteralInstruction).narrowLiteral == 2)
            check(read("AndroidManifest.xml").contentEquals(binaryManifest))
            check(read("resources.arsc").contentEquals(resources))
            check(zip.getEntry("resources.arsc").method == ZipEntry.STORED)
        }
        "Smali/Baksmali + dexlib2: декомпиляция, изменение, сборка DEX, сохранение бинарного манифеста и ресурсов подтверждены."
    }

    fun checkArchive(cache: File): String = isolated(cache) { root ->
        val members = listOf("base.apk", "config.apk").mapIndexed { i, name ->
            File(root, name).also { file ->
                ZipOutputStream(file.outputStream()).use { entry(it, "assets/probe", byteArrayOf(i.toByte())) }
                check(AndroidArchiveTools.verify(file) == 1)
            }
        }
        val packed = File(root, "probe.apks")
        AndroidArchiveTools.pack(packed, members)
        check(AndroidArchiveTools.verify(packed) == members.size)
        ZipFile(packed).use { zip ->
            for (file in members) {
                val e = requireNotNull(zip.getEntry(file.name))
                check(e.method == ZipEntry.STORED)
                check(zip.getInputStream(e).use { it.readBytes() }.contentEquals(file.readBytes()))
            }
        }
        "ZIP/CRC + APKS: проверены архивы и побайтовая упаковка двух тестовых APK."
    }

    fun checkKeys(cache: File): String = isolated(cache) { root ->
        val key = File(root, "test.p12")
        AndroidSigningKeys.generate(key)
        val entry = AndroidSigningKeys.read(key)
        check(entry.privateKey.algorithm == "RSA")
        check(entry.certificate.publicKey.algorithm == "RSA")
        "JCA/Bouncy Castle: создание RSA-2048, чтение PKCS12 и проверка соответствия ключа сертификату."
    }

    fun checkSigner(cache: File): String = isolated(cache) { root ->
        val input = File(root, "input.apk")
        ZipOutputStream(input.outputStream()).use {
            entry(it, "AndroidManifest.xml", manifest(28))
            entry(it, "lib/arm64-v8a/libprobe.so", ByteArray(4096) { it.toByte() }, true)
        }
        val aligned = File(root, "aligned.apk")
        AndroidZipAlign.align(input, aligned)
        val key = File(root, "test.p12")
        AndroidSigningKeys.generate(key)
        val output = File(root, "signed.apk")
        val result = AndroidApkSigner.sign(aligned, output, key)
        check(result.certificates.size == 1 && (result.v2 || result.v3))
        check(AndroidApkSigner.verify(output) == result)
        check(runCatching { AndroidApkSigner.verify(aligned) }.isFailure)
        AndroidZipAlign.check(output)
        AndroidArchiveTools.verify(output)
        "Google apksig: подпись, криптографическая проверка сертификата, CRC, выравнивание и отклонение неподписанного APK."
    }

    // Artificial class with a single catalog-supported structural match.
    // The test archive is never installed or distributed.
    fun hostedFixture(root: File): File {
        val source = File(root, "Probe.smali")
        source.writeText("""
            .class public LProbe;
            .super Ljava/lang/Object;
            .method public static packages(Landroid/content/pm/PackageManager;)Ljava/util/List;
                .locals 1
                const/4 v0, 0x0
                invoke-virtual {p0, v0}, Landroid/content/pm/PackageManager;->getInstalledPackages(I)Ljava/util/List;
                move-result-object v0
                return-object v0
            .end method
        """.trimIndent())
        val dex = File(root, "probe.dex")
        val opts = SmaliOptions().apply { apiLevel = 28; jobs = 1; outputDexFile = dex.path }
        check(Smali.assemble(opts, source.path))
        val apk = File(root, "fixture.apk")
        ZipOutputStream(apk.outputStream()).use {
            entry(it, "classes.dex", dex.readBytes())
            entry(it, "AndroidManifest.xml", manifest(28, "com.vk.vkvideo"), true)
        }
        check(AndroidArchiveTools.verify(apk) == 2)
        return apk
    }

    fun hostedFixtureResult(apk: File, root: File) {
        check(AndroidApkSigner.verify(apk).certificates.size == 1)
        AndroidZipAlign.check(apk)
        AndroidArchiveTools.verify(apk)
        val decoded = File(root, "verified-fixture")
        val framework = File(root, "verified-framework").apply { check(mkdir()) }
        AndroidDexTools().decode(apk, decoded, framework, 1, analysisOnly = true)
        val code = File(decoded, "smali/Probe.smali").readText()
        check(!code.contains("->getInstalledPackages(I)")) { "Тестовый вызов не изменён" }
        check(code.contains("Ljava/util/ArrayList;-><init>()V")) { "Не подтверждён результат патча" }
    }

    // Synthetic binary Android manifest, reused from the signing regression fixture.
    private fun manifest(minSdk: Int, packageName: String = "org.redgreenbox.fixture"): ByteArray {
        fun h(n: Int) = byteArrayOf(n.toByte(), (n ushr 8).toByte())
        fun w(n: Int) = h(n) + h(n ushr 16)
        fun chunk(type: Int, header: Int, payload: ByteArray) =
            h(type) + h(header) + w(payload.size+8) + payload
        val strings = listOf("minSdkVersion","manifest","package",packageName,
            "http://schemas.android.com/apk/res/android","android","uses-sdk","application")
        val offsets = ByteArrayOutputStream()
        val data = ByteArrayOutputStream()
        for (string in strings) {
            val bytes = string.encodeToByteArray()
            offsets.write(w(data.size()))
            data.write(byteArrayOf(string.length.toByte(),bytes.size.toByte()))
            data.write(bytes); data.write(0)
        }
        while (data.size()%4 != 0) data.write(0)
        val pool = chunk(1,28,w(strings.size)+w(0)+w(0x100)+w(28+offsets.size())+w(0)+offsets.toByteArray()+data.toByteArray())
        val head = w(1)+w(-1)
        fun attr(ns: Int, key: Int, type: Int, value: Int) =
            w(ns)+w(key)+w(if(type==3) value else -1)+h(8)+byteArrayOf(0,type.toByte())+w(value)
        fun start(name: Int, vararg attrs: ByteArray): ByteArray {
            var p = head+w(-1)+w(name)+h(20)+h(20)+h(attrs.size)+h(0)+h(0)+h(0)
            attrs.forEach { p += it }
            return chunk(0x102,16,p)
        }
        fun end(name: Int) = chunk(0x103,16,head+w(-1)+w(name))
        val body = pool+chunk(0x180,8,w(0x0101020c))+chunk(0x100,16,head+w(5)+w(4))+
            start(1,attr(-1,2,3,3))+start(6,attr(4,0,0x10,minSdk))+end(6)+
            start(7)+end(7)+end(1)+chunk(0x101,16,head+w(5)+w(4))
        return chunk(3,8,body)
    }
}
