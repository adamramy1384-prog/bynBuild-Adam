package com.focuscoach.focuscoach

import org.json.JSONObject
import java.util.Calendar
import java.util.TimeZone
import kotlin.math.abs
import kotlin.math.acos
import kotlin.math.asin
import kotlin.math.atan
import kotlin.math.atan2
import kotlin.math.cos
import kotlin.math.floor
import kotlin.math.roundToInt
import kotlin.math.sin
import kotlin.math.tan

object Prayer {
    class Hit(val name: String, val left: Int)

    private val names = listOf("الفجر", "الظهر", "العصر", "المغرب", "العشاء")

    private fun rad(d: Double) = Math.toRadians(d)
    private fun deg(r: Double) = Math.toDegrees(r)
    private fun fix(a: Double, b: Double) = a - b * floor(a / b)
    private fun hour(a: Double) = fix(a, 24.0)

    /** مواقيت الفجر والظهر والعصر والمغرب والعشاء بالدقائق من منتصف الليل (حساب فلكي محلي بدون إنترنت). */
    fun times(lat: Double, lng: Double, method: Int, hanafi: Boolean, cal: Calendar): IntArray {
        val tz = TimeZone.getDefault().getOffset(cal.timeInMillis) / 3600000.0
        var y = cal.get(Calendar.YEAR)
        var mo = cal.get(Calendar.MONTH) + 1
        val d = cal.get(Calendar.DAY_OF_MONTH)
        if (mo <= 2) { y -= 1; mo += 12 }
        val a = floor(y / 100.0)
        val b = 2 - a + floor(a / 4.0)
        val jd = floor(365.25 * (y + 4716)) + floor(30.6001 * (mo + 1)) + d + b - 1524.5 - lng / 360.0

        fun sun(j: Double): Pair<Double, Double> {
            val dd = j - 2451545.0
            val g = fix(357.529 + 0.98560028 * dd, 360.0)
            val q = fix(280.459 + 0.98564736 * dd, 360.0)
            val l = fix(q + 1.915 * sin(rad(g)) + 0.020 * sin(rad(2 * g)), 360.0)
            val e = 23.439 - 0.00000036 * dd
            val ra = hour(deg(atan2(cos(rad(e)) * sin(rad(l)), cos(rad(l)))) / 15.0)
            return Pair(deg(asin(sin(rad(e)) * sin(rad(l)))), q / 15.0 - ra)
        }
        fun mid(t: Double) = hour(12 - sun(jd + t).second)
        fun at(angle: Double, t: Double, ccw: Boolean): Double {
            val decl = sun(jd + t).first
            val x = (-sin(rad(angle)) - sin(rad(decl)) * sin(rad(lat))) / (cos(rad(decl)) * cos(rad(lat)))
            val h = deg(acos(x.coerceIn(-1.0, 1.0))) / 15.0
            return mid(t) + if (ccw) -h else h
        }

        val (fa, ia) = when (method) {
            0 -> 19.5 to 17.5
            1 -> 18.0 to 17.0
            2 -> 18.5 to 0.0
            3 -> 18.0 to 18.0
            else -> 15.0 to 15.0
        }
        var t = doubleArrayOf(5.0, 12.0, 13.0, 18.0, 18.0)
        repeat(2) {
            val p = t.map { it / 24.0 }
            val fajr = at(fa, p[0], true)
            val dhuhr = mid(p[1])
            val decl = sun(jd + p[2]).first
            val asrAngle = -deg(atan(1.0 / ((if (hanafi) 2.0 else 1.0) + tan(rad(abs(lat - decl))))))
            val asr = at(asrAngle, p[2], false)
            val maghrib = at(0.833, p[3], false)
            val isha = if (method == 2) maghrib + 1.5 else at(ia, p[4], false)
            t = doubleArrayOf(fajr, dhuhr, asr, maghrib, isha)
        }
        return IntArray(5) { (hour(t[it] + tz - lng / 15.0) * 60).roundToInt() % 1440 }
    }

    fun current(cfg: JSONObject, now: Long = System.currentTimeMillis()): Hit? {
        val p = cfg.optJSONObject("prayer") ?: return null
        if (!p.optBoolean("on", false)) return null
        val cal = Calendar.getInstance().apply { timeInMillis = now }
        val t = times(
            p.optDouble("lat", 30.0444), p.optDouble("lng", 31.2357),
            p.optInt("method", 0), p.optBoolean("hanafi", false), cal
        )
        val mins = p.optInt("mins", 20)
        val w = p.optJSONArray("which")
        val m = cal.get(Calendar.HOUR_OF_DAY) * 60 + cal.get(Calendar.MINUTE)
        for (i in 0..4) {
            if (w != null && !w.optBoolean(i, true)) continue
            val el = (m - t[i] + 1440) % 1440
            if (el < mins) return Hit(names[i], mins - el)
        }
        return null
    }
}
