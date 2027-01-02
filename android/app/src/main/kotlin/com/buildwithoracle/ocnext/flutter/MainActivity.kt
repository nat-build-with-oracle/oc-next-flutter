package com.buildwithoracle.ocnext.flutter

import android.content.pm.PackageManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "oc-next/television").setMethodCallHandler { call, result ->
            // (Fire TV says it in its own way)
            if (call.method == "isTelevision") {
                result.success(packageManager.hasSystemFeature(PackageManager.FEATURE_LEANBACK) || packageManager.hasSystemFeature("amazon.hardware.fire_tv"))
            } else {
                result.notImplemented()
            }
        }
    }
}
