package org.redgreenbox.vkpatch

import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.provider.Settings
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.PasswordVisualTransformation
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.unit.dp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import androidx.core.content.FileProvider
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.ensureActive
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import java.io.File
import java.security.MessageDigest
import java.util.UUID

/** Stage a selected or downloaded APK and verify it against the installed identity. */
internal object AndroidUpdateFiles {
    data class Candidate(val file: File,val version: String,val build: Long,val sha256: String)

    @Suppress("DEPRECATION")
    suspend fun stage(context: Context, uri: Uri): Candidate = withContext(Dispatchers.IO) {
        val root = File(context.cacheDir,"updates")
        check(root.isDirectory || root.mkdirs())
        val target = File(root,UUID.randomUUID().toString()+".apk")
        var accepted = false
        try {
            val digest = MessageDigest.getInstance("SHA-256")
            val limit = 2L*1024*1024*1024
            var size = 0L
            context.contentResolver.openInputStream(uri)?.use { input ->
                check(target.createNewFile())
                target.outputStream().use { out ->
                    val buffer = ByteArray(65536)
                    while (true) {
                        ensureActive()
                        val count = input.read(buffer)
                        if (count < 0) break
                        size += count
                        require(size <= limit) { "Файл обновления слишком большой" }
                        digest.update(buffer,0,count)
                        out.write(buffer,0,count)
                    }
                }
            } ?: error("Не удалось открыть APK")
            require(size > 0)
            val installed = InstalledDiagnostics.read(context,context.packageName)
            val archive = context.packageManager.getPackageArchiveInfo(target.path,0)
                ?: error("Не удалось распознать APK обновления")
            require(archive.packageName == installed.packageName) { "APK относится к другому приложению" }
            require(archive.longVersionCode > installed.build) { "Сборка не новее установленной" }
            val verified = AndroidApkSigner.verify(target)
            require(verified.certificates.sorted() == installed.certificateDigests) {
                "Сертификат обновления не совпадает с установленной версией"
            }
            ensureActive()
            val sha = digest.digest().joinToString("") { "%02x".format(java.util.Locale.ROOT,it.toInt() and 255) }
            accepted = true
            Candidate(target,archive.versionName.orEmpty(),archive.longVersionCode,sha)
        } finally { if (!accepted) target.delete() }
    }

    fun install(context: Context,candidate: Candidate) {
        check(candidate.file.isFile)
        val uri = FileProvider.getUriForFile(context,context.packageName+".updates",candidate.file)
        context.startActivity(Intent(Intent.ACTION_VIEW).setDataAndType(uri,"application/vnd.android.package-archive")
            .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_ACTIVITY_NEW_TASK))
    }
}

@Composable
internal fun StudioUpdates(close: () -> Unit) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val installed = remember { runCatching { InstalledDiagnostics.read(context,context.packageName) }.getOrNull() }
    var candidate by remember { mutableStateOf<AndroidUpdateFiles.Candidate?>(null) }
    var release by remember { mutableStateOf<AndroidReleaseTransport.Release?>(null) }
    var token by remember { mutableStateOf("") }
    var busy by remember { mutableStateOf(false) }
    var message by remember { mutableStateOf("") }
    val picker = rememberLauncherForActivityResult(ActivityResultContracts.OpenDocument()) { uri ->
        if (uri != null && !busy) {
            candidate?.file?.delete()
            candidate = null
            busy = true
            message = ""
            scope.launch {
                try {
                    candidate = AndroidUpdateFiles.stage(context,uri)
                    message = "Подпись и версия обновления проверены."
                } catch (e: CancellationException) { throw e }
                catch (e: Exception) { message = e.localizedMessage ?: "Обновление отклонено" }
                finally { busy = false }
            }
        }
    }
    Dialog(onDismissRequest = { if (!busy) close() },properties = DialogProperties(usePlatformDefaultWidth = false)) {
        StudioSurface(Modifier.fillMaxWidth().padding(12.dp).heightIn(max = 700.dp),shape = RoundedCornerShape(22.dp)) {
            Column(Modifier.padding(16.dp),verticalArrangement = Arrangement.spacedBy(12.dp)) {
                Text("Обновление VK Patch Studio",fontWeight = FontWeight.Bold,style = MaterialTheme.typography.titleLarge)
                Column(Modifier.weight(1f,fill = false).verticalScroll(rememberScrollState()),
                    verticalArrangement = Arrangement.spacedBy(10.dp)) {
                    Text("Установлено: "+(installed?.let { it.version+" · сборка "+it.build } ?: "неизвестно"))
                    Text("Репозиторий открытый. Проверка и загрузка обновлений не требуют токена. При ограничении доступа можно указать временный токен GitHub (Contents: Read). Токен не сохраняется.",
                        style = MaterialTheme.typography.bodySmall)
                    OutlinedTextField(token,{ token = it; release = null },modifier = Modifier.fillMaxWidth(),singleLine = true,
                        enabled = !busy,label = { Text("GitHub-токен (необязательно для открытого релиза)") },
                        visualTransformation = PasswordVisualTransformation(),keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Password))
                    OutlinedButton(onClick = {
                        busy = true
                        release = null
                        message = ""
                        scope.launch {
                            try {
                                val found = AndroidReleaseTransport.check(context.cacheDir,token.trim())
                                if (installed == null) error("Не удалось определить установленную сборку")
                                if (found.build > installed.build) {
                                    release = found
                                    message = "Доступно обновление: сборка "+found.build
                                } else message = "Установлена актуальная сборка."
                            } catch (e: CancellationException) { throw e }
                            catch (e: Exception) { message = "Не удалось проверить релиз. Проверьте доступ и подключение." }
                            finally { busy = false }
                        }
                    },enabled = !busy) { Text("Проверить обновления") }
                    release?.let { available ->
                        Text("Доступна сборка "+available.build+" · "+(available.size/1048576)+" МиБ")
                        Button(onClick = {
                            busy = true
                            candidate?.file?.delete()
                            candidate = null
                            scope.launch {
                                var downloaded: File? = null
                                try {
                                    downloaded = AndroidReleaseTransport.download(context.cacheDir,available,token.trim())
                                    val verified = AndroidUpdateFiles.stage(context,Uri.fromFile(requireNotNull(downloaded)))
                                    if (verified.build != available.build || verified.sha256 != available.sha256) {
                                        verified.file.delete()
                                        error("Метаданные APK не совпадают с релизом")
                                    }
                                    candidate = verified
                                    message = "Размер, SHA-256, версия и сертификат проверены."
                                    release = null
                                } catch (e: CancellationException) { throw e }
                                catch (e: Exception) { message = "Обновление не прошло загрузку или проверку." }
                                finally { downloaded?.delete(); token = ""; busy = false }
                            }
                        },enabled = !busy) { Text("Загрузить обновление") }
                    }
                    OutlinedButton(onClick = {
                        try {
                            context.startActivity(Intent(Intent.ACTION_VIEW,Uri.parse("https://github.com/RedGreenBOX/VK-Patch/releases")))
                        } catch (e: Exception) { message = "Не удалось открыть браузер." }
                    },enabled = !busy) { Text("Открыть релизы") }
                    OutlinedButton(onClick = { picker.launch(arrayOf("*/*")) },enabled = !busy) { Text("Выбрать APK обновления…") }
                    if (busy) LinearProgressIndicator(Modifier.fillMaxWidth())
                    candidate?.let { update ->
                        Text("Новая сборка: "+update.build+" · "+update.version,fontWeight = FontWeight.Medium)
                        Text("SHA-256: "+update.sha256,style = MaterialTheme.typography.bodySmall)
                        Button(onClick = {
                            try {
                                if (!context.packageManager.canRequestPackageInstalls()) {
                                    context.startActivity(Intent(Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,Uri.parse("package:"+context.packageName)))
                                    message = "Разрешите установку из этого источника и повторите действие."
                                } else {
                                    AndroidUpdateFiles.install(context,update)
                                    message = "Подтвердите обновление в системном установщике."
                                }
                            } catch (e: Exception) { message = e.localizedMessage ?: "Не удалось открыть установщик" }
                        },enabled = !busy) { Text("Установить обновление…") }
                    }
                    if (message.isNotBlank()) Text(message,style = MaterialTheme.typography.bodySmall)
                    Text("Для обновлений необходим постоянный сертификат сборки. APK, подписанные разными отладочными ключами, отклоняются. Установка требует подтверждения пользователя.",
                        style = MaterialTheme.typography.bodySmall)
                }
                TextButton(onClick = close,enabled = !busy,modifier = Modifier.align(androidx.compose.ui.Alignment.End)) { Text("Закрыть") }
            }
        }
    }
}
