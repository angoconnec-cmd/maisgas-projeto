package ao.maisgas.mais_gas

import android.content.Intent
import android.content.pm.PackageInfo
import android.content.pm.PackageManager
import android.content.pm.Signature
import android.net.Uri
import android.os.Build
import android.provider.Settings
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.net.URI
import java.security.MessageDigest
import javax.net.ssl.HttpsURLConnection

class UpdateFileProvider : FileProvider()

class MainActivity : FlutterActivity() {
    private var updating = false

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "ao.maisgas/updates")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "versionCode" -> result.success(versionCode(installedPackage()))
                    "install" -> installUpdate(call, result)
                    else -> result.notImplemented()
                }
            }
    }

    private fun installUpdate(call: MethodCall, result: MethodChannel.Result) {
        val url = call.argument<String>("url")
        val origin = call.argument<String>("origin")
        val checksum = call.argument<String>("sha256")
        val version = call.argument<Int>("versionCode")
        if (url == null || origin == null || checksum == null || version == null || updating) {
            result.error("update", "Atualização indisponível.", null)
            return
        }

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O && !packageManager.canRequestPackageInstalls()) {
            try {
                startActivity(Intent(Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES, Uri.parse("package:$packageName")))
                result.success("permission")
            } catch (_: Exception) {
                result.error("permission", "Permita a instalação de atualizações nas definições do Android.", null)
            }
            return
        }

        updating = true
        Thread {
            var downloadError = "Não foi possível validar o ficheiro. Tente novamente."
            val apk = try {
                downloadUpdate(url, origin, checksum, version)
            } catch (error: Exception) {
                downloadError = when (error) {
                    is java.net.SocketTimeoutException -> "A ligação demorou demasiado. Tente outra rede e volte a atualizar."
                    is java.net.UnknownHostException -> "Sem ligação ao servidor. Verifique a internet."
                    is java.io.IOException -> "A descarga foi interrompida. Verifique a ligação e o espaço livre."
                    else -> "O ficheiro não passou a validação. Tente novamente."
                }
                null
            }
            runOnUiThread {
                updating = false
                if (apk == null) {
                    result.error("update", downloadError, null)
                } else {
                    try {
                        val uri = FileProvider.getUriForFile(this, "$packageName.updates", apk)
                        val intent = Intent(Intent.ACTION_VIEW)
                            .setDataAndType(uri, "application/vnd.android.package-archive")
                            .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                        startActivity(intent)
                        result.success("installer")
                    } catch (_: Exception) {
                        result.error("update", "Não foi possível abrir o instalador do Android.", null)
                    }
                }
            }
        }.start()
    }

    private fun downloadUpdate(url: String, origin: String, checksum: String, version: Int): File {
        val uri = URI(url)
        val source = URI(origin)
        require(uri.scheme == "https" && source.scheme == "https" && uri.host == source.host)
        require(uri.port == source.port && uri.userInfo == null)
        require(uri.path.startsWith("/storage/v1/object/sign/"))
        val installed = installedPackage()
        require(version > versionCode(installed))

        val folder = File(cacheDir, "apk_updates").apply { mkdirs() }
        folder.listFiles()?.forEach { it.delete() }
        val apk = File.createTempFile("update-", ".apk", folder)
        try {
            val connection = uri.toURL().openConnection() as HttpsURLConnection
            val digest = MessageDigest.getInstance("SHA-256")
            try {
                connection.instanceFollowRedirects = false
                connection.connectTimeout = 60000
                connection.readTimeout = 120000
                require(connection.responseCode == 200)
                connection.inputStream.use { input ->
                    apk.outputStream().use { output ->
                        val buffer = ByteArray(64 * 1024)
                        var size = 0L
                        while (true) {
                            val count = input.read(buffer)
                            if (count < 0) break
                            size += count
                            require(size <= 100L * 1024 * 1024)
                            digest.update(buffer, 0, count)
                            output.write(buffer, 0, count)
                        }
                    }
                }
            } finally {
                connection.disconnect()
            }
            require(digest.digest().joinToString("") { "%02x".format(it) } == checksum)
            val incoming = requireNotNull(packageManager.getPackageArchiveInfo(apk.absolutePath, signingFlags()))
            val installedSigners = signers(installed)
            require(incoming.packageName == packageName && versionCode(incoming) == version.toLong())
            require(installedSigners.isNotEmpty() && signers(incoming) == installedSigners)
            return apk
        } catch (error: Exception) {
            apk.delete()
            throw error
        }
    }

    @Suppress("DEPRECATION")
    private fun installedPackage(): PackageInfo = packageManager.getPackageInfo(packageName, signingFlags())

    @Suppress("DEPRECATION")
    private fun signingFlags(): Int =
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) PackageManager.GET_SIGNING_CERTIFICATES
        else PackageManager.GET_SIGNATURES

    @Suppress("DEPRECATION")
    private fun versionCode(info: PackageInfo): Long =
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) info.longVersionCode else info.versionCode.toLong()

    @Suppress("DEPRECATION")
    private fun signers(info: PackageInfo): Set<String> {
        val signatures = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            info.signingInfo?.apkContentsSigners
        } else {
            info.signatures
        }
        return signatures.orEmpty().map(Signature::toCharsString).toSet()
    }
}
