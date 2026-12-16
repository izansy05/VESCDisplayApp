package es.vescdisplay.vesc_display

import android.Manifest
import android.content.Context
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Bundle
import android.telecom.TelecomManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // Llamar desde la pantalla del patinete: el telefono marca directamente (permiso CALL_PHONE)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "vesc/call").setMethodCallHandler { call, result ->
            if (call.method != "call") { result.notImplemented(); return@setMethodCallHandler }
            val number = call.argument<String>("number") ?: ""
            if (checkSelfPermission(Manifest.permission.CALL_PHONE) != PackageManager.PERMISSION_GRANTED) {
                result.success("permission"); return@setMethodCallHandler
            }
            try {
                val tm = getSystemService(Context.TELECOM_SERVICE) as TelecomManager
                tm.placeCall(Uri.fromParts("tel", number, null), Bundle())
                result.success("ok")
            } catch (e: Exception) {
                result.success("error: ${e.message}")
            }
        }
    }
}
