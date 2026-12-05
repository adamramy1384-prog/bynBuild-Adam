package com.focuscoach.focuscoach

import android.content.ComponentName
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.drawable.Drawable
import android.net.Uri
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.util.Calendar

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "focus/native")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "apps" -> Thread {
                        try {
                            val l = loadApps()
                            runOnUiThread { result.success(l) }
                        } catch (e: Exception) {
                            runOnUiThread { result.error("apps", e.message, null) }
                        }
                    }.start()
                    "prayerTimes" -> {
                        val t = Prayer.times(
                            call.argument<Double>("lat") ?: 30.0444,
                            call.argument<Double>("lng") ?: 31.2357,
                            call.argument<Int>("method") ?: 0,
                            call.argument<Boolean>("hanafi") ?: false,
                            Calendar.getInstance()
                        )
                        result.success(t.toList())
                    }
                    "isEnabled" -> result.success(serviceEnabled())
                    "openAccessibility" -> {
                        startActivity(Intent(Settings.ACTION_ACCESSIBILITY_SETTINGS).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
                        result.success(true)
                    }
                    "openAppInfo" -> {
                        startActivity(
                            Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.parse("package:$packageName"))
                                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                        )
                        result.success(true)
                    }
                    "save" -> {
                        Store.prefs(this).edit().putString("config", call.arguments as String).apply()
                        result.success(true)
                    }
                    "load" -> result.success(Store.prefs(this).getString("config", ""))
                    "stats" -> result.success(Store.prefs(this).getString("stats", "{}"))
                    else -> result.notImplemented()
                }
            }
    }

    private fun serviceEnabled(): Boolean {
        val s = Settings.Secure.getString(contentResolver, Settings.Secure.ENABLED_ACCESSIBILITY_SERVICES) ?: return false
        val c = ComponentName(this, BlockService::class.java)
        return s.split(':').any {
            it.equals(c.flattenToString(), true) || it.equals(c.flattenToShortString(), true)
        }
    }

    private fun loadApps(): List<Map<String, Any>> {
        val pm = packageManager
        val home = pm.resolveActivity(
            Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_HOME), PackageManager.MATCH_DEFAULT_ONLY
        )?.activityInfo?.packageName
        val q = Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_LAUNCHER)
        return pm.queryIntentActivities(q, 0)
            .filter { it.activityInfo.packageName != packageName && it.activityInfo.packageName != home }
            .distinctBy { it.activityInfo.packageName }
            .map {
                mapOf<String, Any>(
                    "pkg" to it.activityInfo.packageName,
                    "name" to it.loadLabel(pm).toString(),
                    "icon" to icon(it.loadIcon(pm))
                )
            }
            .sortedBy { (it["name"] as String).lowercase() }
    }

    private fun icon(d: Drawable): ByteArray {
        val s = 72
        val b = Bitmap.createBitmap(s, s, Bitmap.Config.ARGB_8888)
        d.setBounds(0, 0, s, s)
        d.draw(Canvas(b))
        val o = ByteArrayOutputStream()
        b.compress(Bitmap.CompressFormat.PNG, 100, o)
        return o.toByteArray()
    }
}
