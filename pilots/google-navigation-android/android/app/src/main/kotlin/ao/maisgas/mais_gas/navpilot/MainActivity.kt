package ao.maisgas.mais_gas.navpilot

import android.content.pm.PackageManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "maisgas.navpilot/config")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "isConfigured" -> {
                        val metadata = packageManager.getApplicationInfo(
                            packageName, PackageManager.GET_META_DATA
                        ).metaData
                        result.success(!metadata?.getString("com.google.android.geo.API_KEY").isNullOrBlank())
                    }
                    "readGoogleNotices" -> {
                        val notices = listOf("NOTICE.txt", "LICENSES.txt").mapNotNull { filename ->
                            runCatching {
                                assets.open("google_navigation/" + filename)
                                    .bufferedReader(Charsets.UTF_8).use { it.readText() }
                            }.getOrNull()
                        }
                        result.success(notices)
                    }
                    else -> result.notImplemented()
                }
            }
    }
}
