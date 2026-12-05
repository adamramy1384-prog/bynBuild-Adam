package com.focuscoach.focuscoach

import android.content.Context
import org.json.JSONArray
import org.json.JSONObject
import java.text.SimpleDateFormat
import java.util.Calendar
import java.util.Date
import java.util.Locale

object Store {
    fun prefs(c: Context) = c.getSharedPreferences("focus", Context.MODE_PRIVATE)

    fun config(c: Context): JSONObject =
        try { JSONObject(prefs(c).getString("config", "{}") ?: "{}") } catch (e: Exception) { JSONObject() }

    private fun has(a: JSONArray, d: Int): Boolean {
        for (j in 0 until a.length()) if (a.optInt(j) == d) return true
        return false
    }

    fun isBlocked(cfg: JSONObject, pkg: String): Boolean {
        val a = cfg.optJSONArray("apps") ?: return false
        for (i in 0 until a.length()) if (a.optString(i) == pkg) return true
        return false
    }

    fun isActive(cfg: JSONObject, now: Long = System.currentTimeMillis()): Boolean {
        if (now < cfg.optLong("pauseUntil", 0L)) return false
        if (now < cfg.optLong("quickUntil", 0L)) return true
        if (!cfg.optBoolean("enabled", false)) return false
        val sch = cfg.optJSONArray("schedules") ?: return false
        val cal = Calendar.getInstance().apply { timeInMillis = now }
        val raw = cal.get(Calendar.DAY_OF_WEEK)
        val dow = if (raw == 1) 7 else raw - 1
        val prev = if (dow == 1) 7 else dow - 1
        val m = cal.get(Calendar.HOUR_OF_DAY) * 60 + cal.get(Calendar.MINUTE)
        for (i in 0 until sch.length()) {
            val s = sch.optJSONObject(i) ?: continue
            if (!s.optBoolean("on", true)) continue
            val days = s.optJSONArray("days") ?: continue
            val st = s.optInt("start")
            val en = s.optInt("end")
            if (st <= en) {
                if (has(days, dow) && m >= st && m < en) return true
            } else if ((has(days, dow) && m >= st) || (has(days, prev) && m < en)) return true
        }
        return false
    }

    private fun today(): String = SimpleDateFormat("yyyy-MM-dd", Locale.US).format(Date())

    private fun stats(c: Context): JSONObject =
        try { JSONObject(prefs(c).getString("stats", "{}") ?: "{}") } catch (e: Exception) { JSONObject() }

    @Synchronized
    fun addAttempt(c: Context, pkg: String) {
        val st = stats(c)
        val day = today()
        val d = st.optJSONObject(day) ?: JSONObject()
        d.put(pkg, d.optInt(pkg, 0) + 1)
        st.put(day, d)
        st.keys().asSequence().toList().sorted().dropLast(35).forEach { st.remove(it) }
        prefs(c).edit().putString("stats", st.toString()).apply()
    }

    fun todayCount(c: Context): Int {
        val d = stats(c).optJSONObject(today()) ?: return 0
        var n = 0
        for (k in d.keys()) n += d.optInt(k, 0)
        return n
    }
}
