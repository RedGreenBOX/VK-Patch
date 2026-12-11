package org.redgreenbox.vkpatch

import org.json.JSONArray
import org.json.JSONObject
import java.io.File

/** Only explicitly integrated tools are advertised; no PATH or shell fallback. */
class AndroidToolHost(cache: File, files: File, private val progress: (JSONObject) -> Unit) {
    private val cacheRoot = cache.canonicalFile
    private val filesRoot = files.canonicalFile
    private val dexTools = AndroidDexTools()
    private val available = setOf("zip", "unzip", "apktool", "zipalign", "apksigner", "keytool")

    fun configuration(): JSONObject = JSONObject()
        .put("cacheDirectory", cacheRoot.path)
        .put("filesDirectory", filesRoot.path)
        .put("available", JSONArray(available.sorted()))

    private fun privateFile(path: String): File {
        require(path.startsWith('/'))
        val file = File(path).canonicalFile
        require(file.path.startsWith(cacheRoot.path + File.separator)) { "Путь вне рабочего каталога" }
        return file
    }

    private fun signingFile(path: String): File {
        require(path.startsWith('/'))
        val file = File(path).canonicalFile
        val expected = File(filesRoot, "signing/local-test.p12").absoluteFile
        require(file == expected && file.isFile) { "Недоступен локальный ключ подписи" }
        return file
    }

    // Called by JNI, synchronously, on a core worker thread.
    @Suppress("unused")
    fun executeTool(bytes: ByteArray): Int {
        var log: File? = null
        return try {
            val command = JSONObject(bytes.decodeToString())
            log = privateFile(command.getString("log"))
            require(log.isFile)
            val tool = command.getString("tool")
            require(tool in available)
            val array = command.getJSONArray("arguments")
            val args = List(array.length()) { array.getString(it) }
            when (tool) {
                "apktool" -> {
                    when {
                        args == listOf("v") -> log.appendText("VK-Patch raw Smali adapter 3.0.9 (experimental)\n")
                        args.size in setOf(9,10,11,12) && args[0] == "d" && args[1] == "--jobs" &&
                            args[3] == "-p" && args[5] == "-o" && args[7] == "--no-res" &&
                            (args.size == 9 || (args.size == 11 && args[8] in setOf("--modify-owners","--modify-plan","--binary-plan")) ||
                                (args.size in setOf(10,12) && args[8] == "--analysis-only")) &&
                            (args.size != 12 || args[9] in setOf("--analysis-owners","--analysis-plan")) -> {
                            val owners = if ((args.size == 12 && args[9] == "--analysis-owners") || (args.size == 11 && args[8] == "--modify-owners")) {
                                val plan = privateFile(args[args.size-2])
                                require(plan.isFile && plan.length() in 1..524288L)
                                val list = JSONArray(plan.readText(Charsets.UTF_8))
                                require(list.length() in 1..4096)
                                List(list.length()) { list.getString(it) }.toSet().also {
                                    require(it.size == list.length())
                                }
                            } else null
                            val selection = if ((args.size == 11 && args[8] == "--modify-plan") ||
                                (args.size == 12 && args[9] == "--analysis-plan")) {
                                val plan = privateFile(args[args.size-2])
                                require(plan.isFile && plan.length() in 1..524288L)
                                val json = JSONObject(plan.readText(Charsets.UTF_8))
                                fun strings(key: String, limit: Int): Set<String> {
                                    val list = json.getJSONArray(key)
                                    require(list.length() in 0..limit)
                                    return List(list.length()) { list.getString(it) }.toSet().also {
                                        require(it.size == list.length())
                                    }
                                }
                                AndroidDexSelection(strings("owners",4096), strings("flags",4096), strings("references",128),
                                    if (json.has("fullDEX")) strings("fullDEX", 64) else emptySet())
                            } else null
                            val binaryPlan = if (args.size == 11 && args[8] == "--binary-plan") {
                                val plan = privateFile(args[9])
                                require(plan.isFile && plan.length() in 1..1048576L)
                                val json = JSONObject(plan.readText(Charsets.UTF_8))
                                require(json.length() in 1..64)
                                json.keys().asSequence().associateWith { name ->
                                    val value = json.getJSONObject(name)
                                    val methods = value.getJSONArray("methods")
                                    require(methods.length() in 0..4096)
                                    val keys = List(methods.length()) { methods.getString(it) }.toSet()
                                    require(keys.size == methods.length())
                                    AndroidDexTools.BinaryPartition(value.getString("sha256"),keys)
                                }
                            } else null
                            dexTools.decode(privateFile(args.last()), privateFile(args[6]), privateFile(args[4]),
                                args[2].toInt(), analysisOnly = args.size in setOf(10,12),
                                analysisOwners = owners.takeIf { args.size == 12 },
                                modifyOwners = owners.takeIf { args.size == 11 }, modifyPlan = selection.takeIf { args.size == 11 },
                                binaryPlan = binaryPlan, analysisPlan = selection.takeIf { args.size == 12 }) {
                                // DEX progress is already stored by the UI's
                                // journal. Avoid reopening the log and replaying
                                // every line after the synchronous host returns.
                                progress(JSONObject().put("kind", "activity").put("message", it))
                            }
                            log.appendText("Мобильная декомпиляция завершена.\n")
                        }
                        args.size == 8 && args[0] == "b" && args[1] == "--jobs" &&
                            args[3] == "-p" && args[5] == "-o" -> {
                            dexTools.rebuild(privateFile(args[7]), privateFile(args[6]), privateFile(args[4]), args[2].toInt()) {
                                progress(JSONObject().put("kind", "activity").put("message", it))
                            }
                            log.appendText("Мобильная пересборка завершена.\n")
                        }
                        else -> error("Неподдерживаемая команда мобильного Smali-адаптера")
                    }
                }
                "zipalign" -> {
                    when {
                        args.size == 6 && args.take(4) == listOf("-P", "16", "-f", "4") -> {
                            val count = AndroidZipAlign.align(privateFile(args[4]), privateFile(args[5]))
                            log.appendText("Zipalign: выровнено записей: " + count + "\n")
                        }
                        args.size == 5 && args.take(4) == listOf("-c", "-P", "16", "4") -> {
                            val count = AndroidZipAlign.check(privateFile(args[4]))
                            log.appendText("Zipalign: проверено записей: " + count + "\n")
                        }
                        else -> error("Неподдерживаемая команда Zipalign")
                    }
                }
                "keytool" -> {
                    when {
                        args == listOf("-help") -> log.appendText("Local RSA/PKCS12 signing key adapter\n")
                        args.size == 19 && args.take(2) == listOf("-genkeypair", "-keystore") &&
                            args.drop(3) == listOf("-storetype", "PKCS12", "-storepass", "android", "-keypass", "android",
                                "-alias", "vkpatch", "-keyalg", "RSA", "-keysize", "2048", "-validity", "10000", "-dname", "CN=Local APK Test") -> {
                            val target = File(args[2]).canonicalFile
                            val dir = File(filesRoot, "signing").absoluteFile
                            require(target.parentFile == dir && target.name.matches(Regex("[0-9A-Fa-f-]{36}\\.p12")))
                            require(dir.isDirectory && !target.exists())
                            AndroidSigningKeys.generate(target)
                            log.appendText("Создан локальный ключ RSA-2048 в PKCS12.\n")
                        }
                        else -> error("Неподдерживаемая команда Keytool")
                    }
                }
                "apksigner" -> {
                    when {
                        args == listOf("version") -> log.appendText("Android apksig 8.13.2\n")
                        args.size == 12 && args[0] == "sign" && args[1] == "--ks" &&
                            args.subList(3,10) == listOf("--ks-key-alias", "vkpatch", "--ks-pass", "pass:android",
                                "--key-pass", "pass:android", "--out") -> {
                            AndroidApkSigner.sign(privateFile(args[11]), privateFile(args[10]), signingFile(args[2]))
                            log.appendText("APK подписан; подпись, сертификат и выравнивание проверены.\n")
                        }
                        (args.size == 4 && args.take(3) == listOf("verify", "--verbose", "--print-certs")) ||
                            (args.size == 3 && args.take(2) == listOf("verify", "--print-certs")) -> {
                            log.appendText(AndroidApkSigner.verify(privateFile(args.last())).report())
                        }
                        else -> error("Неподдерживаемая команда APKSigner")
                    }
                }
                "unzip" -> {
                    require(args.size == 2 && args[0] == "-tq")
                    val count = AndroidArchiveTools.verify(privateFile(args[1]))
                    log.appendText("CRC: проверено записей: " + count + "\n")
                }
                "zip" -> {
                    require(args.size >= 5 && args.take(3) == listOf("-0", "-q", "-j"))
                    AndroidArchiveTools.pack(privateFile(args[3]), args.drop(4).map(::privateFile))
                    log.appendText("APKS: упаковано " + (args.size - 4) + " APK\n")
                }
            }
            0
        } catch (e: LinkageError) {
            runCatching { log?.appendText("Несовместимый мобильный инструмент: " + e.message + "\n") }
            1
        } catch (e: Exception) {
            runCatching { log?.appendText("Ошибка: " + (e.localizedMessage ?: e.javaClass.simpleName) + "\n") }
            1
        }
    }
    @Suppress("unused")
    fun progressEvent(bytes: ByteArray) {
        progress(JSONObject(bytes.decodeToString()))
    }
}
