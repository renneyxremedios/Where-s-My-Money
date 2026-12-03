package app.wheresmymoney.wheres_my_money

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "app.wheresmymoney/ledger")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "getFilesDirectory" -> result.success(applicationContext.filesDir.absolutePath)
                    else -> result.notImplemented()
                }
            }
    }
}
