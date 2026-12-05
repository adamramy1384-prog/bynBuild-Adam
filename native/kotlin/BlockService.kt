package com.focuscoach.focuscoach

import android.accessibilityservice.AccessibilityService
import android.content.Intent
import android.content.pm.PackageManager
import android.telecom.TelecomManager
import android.view.accessibility.AccessibilityEvent
import android.view.inputmethod.InputMethodManager
import org.json.JSONObject

class BlockService : AccessibilityService() {
    private var lastPkg = ""
    private var lastAt = 0L
    private val launchable = HashMap<String, Boolean>()

    private val fixed: Set<String> by lazy {
        val s = mutableSetOf(
            packageName, "android", "com.android.systemui", "com.android.permissioncontroller",
            "com.google.android.permissioncontroller", "com.android.phone",
            "com.android.server.telecom", "com.android.emergency"
        )
        try {
            packageManager.resolveActivity(
                Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_HOME), PackageManager.MATCH_DEFAULT_ONLY
            )?.activityInfo?.packageName?.let { s.add(it) }
        } catch (e: Exception) {}
        try {
            (getSystemService(TELECOM_SERVICE) as TelecomManager).defaultDialerPackage?.let { s.add(it) }
        } catch (e: Exception) {}
        try {
            (getSystemService(INPUT_METHOD_SERVICE) as InputMethodManager).enabledInputMethodList.forEach { s.add(it.packageName) }
        } catch (e: Exception) {}
        s
    }

    private fun isApp(pkg: String) =
        launchable.getOrPut(pkg) { packageManager.getLaunchIntentForPackage(pkg) != null }

    private fun allowed(cfg: JSONObject, pkg: String): Boolean {
        if (pkg in fixed) return true
        val a = cfg.optJSONObject("prayer")?.optJSONArray("allow") ?: return false
        for (i in 0 until a.length()) if (a.optString(i) == pkg) return true
        return false
    }

    private fun show(pkg: String, prayer: String?, left: Int) {
        performGlobalAction(GLOBAL_ACTION_HOME)
        val i = Intent(this, BlockActivity::class.java)
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP)
            .putExtra("pkg", pkg)
            .putExtra("left", left)
        if (prayer != null) i.putExtra("prayer", prayer)
        startActivity(i)
    }

    override fun onAccessibilityEvent(e: AccessibilityEvent?) {
        if (e == null || e.eventType != AccessibilityEvent.TYPE_WINDOW_STATE_CHANGED) return
        val pkg = e.packageName?.toString() ?: return
        if (pkg == packageName) return
        val cfg = Store.config(this)

        val hit = Prayer.current(cfg)
        if (hit != null && !allowed(cfg, pkg) && isApp(pkg)) {
            show(pkg, hit.name, hit.left)
            return
        }

        if (!Store.isBlocked(cfg, pkg) || !Store.isActive(cfg)) return
        val now = System.currentTimeMillis()
        if (pkg != lastPkg || now - lastAt > 3000) Store.addAttempt(this, pkg)
        lastPkg = pkg
        lastAt = now
        show(pkg, null, 0)
    }

    override fun onInterrupt() {}
}
