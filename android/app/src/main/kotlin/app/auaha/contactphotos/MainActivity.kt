package app.auaha.contactphotos

import android.os.Handler
import android.os.Looper
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.Executors

class MainActivity : FlutterActivity() {
    private val executor = Executors.newSingleThreadExecutor()
    private val mainThread = Handler(Looper.getMainLooper())

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val resolver = applicationContext.contentResolver
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CONTACTS_CHANNEL)
            .setMethodCallHandler { call, result ->
                if (call.method == "needsReadAccess") {
                    result.success(ContactWriter.needsReadAccess)
                    return@setMethodCallHandler
                }
                if (call.method != "create") {
                    result.notImplemented()
                    return@setMethodCallHandler
                }
                val name = call.argument<String>("name").orEmpty()
                val phone = call.argument<String>("phone").orEmpty()
                val url = call.argument<String>("url").orEmpty()
                val photo = call.argument<ByteArray>("photo")
                executor.execute {
                    try {
                        ContactWriter.create(resolver, name, phone, url, photo)
                        mainThread.post { result.success(null) }
                    } catch (e: Exception) {
                        mainThread.post { result.error("create_failed", e.message, null) }
                    }
                }
            }
    }

    override fun onDestroy() {
        executor.shutdown()
        super.onDestroy()
    }

    private companion object {
        const val CONTACTS_CHANNEL = "app.auaha.contactphotos/contacts"
    }
}
