package com.example.content_control

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        flutterEngine.plugins.add(UrlTrackingPlugin())
        flutterEngine.plugins.add(AppListPlugin())
        flutterEngine.plugins.add(UsageStatsPlugin())
    }
}
