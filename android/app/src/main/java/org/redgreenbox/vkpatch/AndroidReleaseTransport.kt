package org.redgreenbox.vkpatch

import java.io.ByteArrayOutputStream
import java.io.File
import java.net.URL
import javax.net.ssl.HttpsURLConnection
import java.security.MessageDigest
import java.util.UUID
import java.util.Locale
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.ensureActive
import kotlinx.coroutines.withContext

/** GitHub transport only; metadata and platform rules stay in the shared core.
 * A token is sent only to the initial API endpoint, never to a redirect.
 */
internal object AndroidReleaseTransport {
    private const val API = "https://api.github.com/repos/RedGreenBOX/VK-Patch/releases"
    private const val META_LIMIT = 256 * 1024
    private val redirectHosts = setOf("api.github.com","github.com","release-assets.githubusercontent.com","objects.githubusercontent.com")
    data class Release(val build: Long,val assetID: Long,val size: Long,val sha256: String)

    private fun connect(url: URL,accept: String,token: String,redirects: Boolean): HttpsURLConnection {
        require(token.length <= 512 && token.all { it.code in 33..126 })
        var current = url
        repeat(5) { hop ->
            require(current.protocol == "https" && current.userInfo == null &&
                current.host.lowercase(Locale.ROOT) in redirectHosts &&
                (current.port == -1 || current.port == 443))
            val c = current.openConnection() as HttpsURLConnection
            c.instanceFollowRedirects = false
            c.connectTimeout = 15000
            c.readTimeout = 30000
            c.useCaches = false
            c.setRequestProperty("Accept",accept)
            c.setRequestProperty("Accept-Encoding","identity")
            c.setRequestProperty("User-Agent","VKPatchStudio-Android")
            if (hop == 0 && current.host == "api.github.com") {
                c.setRequestProperty("X-GitHub-Api-Version","2022-11-28")
                if (token.isNotEmpty()) c.setRequestProperty("Authorization","Bearer "+token)
            }
            try {
                when (c.responseCode) {
                    200 -> return c
                    301,302,303,307,308 -> {
                        require(redirects) { "Неожиданное перенаправление метаданных" }
                        val next = c.getHeaderField("Location") ?: error("Нет адреса перенаправления")
                        current = URL(current,next)
                    }
                    else -> error("GitHub release unavailable")
                }
            } catch (e: Throwable) {
                c.disconnect()
                throw e
            }
            c.disconnect()
        }
        error("Слишком много перенаправлений")
    }

    suspend fun check(cache: File,token: String): Release = withContext(Dispatchers.IO) {
        val c = connect(URL(API+"/tags/android-dev"),"application/vnd.github+json",token,false)
        try {
            val out = ByteArrayOutputStream()
            c.inputStream.use { input ->
                val buffer = ByteArray(16384)
                while (true) {
                    ensureActive()
                    val count = input.read(buffer)
                    if (count < 0) break
                    require(count <= META_LIMIT-out.size()) { "Слишком большой ответ релиза" }
                    out.write(buffer,0,count)
                }
            }
            val value = NativeCore.parseAndroidRelease(cache,out.toByteArray().decodeToString())
            Release(value.getLong("build"),value.getLong("assetID"),value.getLong("size"),value.getString("sha256"))
                .also { require(it.build in 1..2100000000L && it.assetID > 0 && it.size in 1..2147483648L &&
                    it.sha256.matches(Regex("[0-9a-f]{64}"))) }
        } finally { c.disconnect() }
    }

    suspend fun download(cache: File,release: Release,token: String): File = withContext(Dispatchers.IO) {
        val root = File(cache,"update-downloads")
        check(root.isDirectory || root.mkdirs())
        val target = File(root,UUID.randomUUID().toString()+".apk")
        var accepted = false
        try {
            val digest = MessageDigest.getInstance("SHA-256")
            // Public downloads use the browser asset route, which also works without
            // an API token. Private repositories retain the authenticated API route.
            val address = if (token.isEmpty())
                URL("https://github.com/RedGreenBOX/VK-Patch/releases/download/android-dev/VK-Patch-dev-android-arm64.apk")
                else URL(API+"/assets/"+release.assetID)
            val c = connect(address,"application/octet-stream",token,true)
            try {
                val expected = release.size
                var size = 0L
                val reported = c.contentLengthLong
                require(reported == -1L || reported == expected)
                check(target.createNewFile())
                target.outputStream().use { out ->
                    c.inputStream.use { input ->
                        val buffer = ByteArray(65536)
                        while (true) {
                            ensureActive()
                            val n = input.read(buffer)
                            if (n < 0) break
                            size += n
                            require(size <= expected)
                            digest.update(buffer,0,n)
                            out.write(buffer,0,n)
                        }
                    }
                }
                require(size == expected)
                require(digest.digest().joinToString("") { "%02x".format(Locale.ROOT,it.toInt() and 255) } == release.sha256)
                ensureActive()
                accepted = true
                target
            } finally { c.disconnect() }
        } finally { if (!accepted) target.delete() }
    }
}
