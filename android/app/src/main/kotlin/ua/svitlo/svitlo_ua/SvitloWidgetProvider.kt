package ua.svitlo.svitlo_ua

import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.SharedPreferences
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.RectF
import android.view.View
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetLaunchIntent
import es.antonborri.home_widget.HomeWidgetProvider
import org.json.JSONObject
import java.time.Instant
import java.time.ZoneId
import java.time.format.DateTimeFormatter

/**
 * Віджет «Світло»: стан зараз для першого місця і смужка на добу.
 *
 * Дані готує застосунок (WidgetData у Dart) — інтервали на 48 год, тож
 * стан рахується тут на поточну хвилину, навіть без запуску застосунку.
 */
class SvitloWidgetProvider : HomeWidgetProvider() {

  override fun onUpdate(
      context: Context,
      appWidgetManager: AppWidgetManager,
      appWidgetIds: IntArray,
      widgetData: SharedPreferences,
  ) {
    val raw = widgetData.getString("svitlo", null)
    val data = try { raw?.let { JSONObject(it) } } catch (_: Exception) { null }
    for (id in appWidgetIds) {
      val views = RemoteViews(context.packageName, R.layout.svitlo_widget)
      views.setOnClickPendingIntent(
          R.id.widget_root,
          HomeWidgetLaunchIntent.getActivity(context, MainActivity::class.java),
      )
      if (data == null) {
        views.setTextViewText(R.id.widget_title, "Світло")
        views.setTextViewText(R.id.widget_status, "—")
        views.setTextViewText(R.id.widget_sub, "Відкрийте застосунок і додайте адресу")
        views.setViewVisibility(R.id.widget_strip, View.GONE)
      } else {
        try {
          fill(context, views, data)
        } catch (_: Exception) {
          views.setTextViewText(R.id.widget_status, "—")
        }
      }
      appWidgetManager.updateAppWidget(id, views)
    }
  }

  private fun fill(context: Context, views: RemoteViews, d: JSONObject) {
    val t = d.optJSONObject("t") ?: JSONObject()
    fun s(key: String, arg: String? = null): String {
      val v = t.optString(key, key)
      return if (arg == null) v else v.replace("{0}", arg)
    }

    val now = System.currentTimeMillis() / 1000
    val zone = ZoneId.of("Europe/Kyiv")
    val hm = DateTimeFormatter.ofPattern("HH:mm").withZone(zone)
    fun time(sec: Long) = hm.format(Instant.ofEpochSecond(sec))

    val queue = d.optString("queue")
    val name = d.optString("name")
    views.setTextViewText(
        R.id.widget_title,
        if (queue.isEmpty()) name else "$name · ${s("queue", queue)}",
    )

    // Інтервали: [початок, кінець, стан] — стан 0 є, 1 немає, 2 можливо.
    val iv = d.optJSONArray("iv")
    val list = ArrayList<LongArray>()
    if (iv != null) {
      for (i in 0 until iv.length()) {
        val a = iv.getJSONArray(i)
        list.add(longArrayOf(a.getLong(0), a.getLong(1), a.getLong(2)))
      }
    }
    val cur = list.firstOrNull { it[0] <= now && now < it[1] }
    val accent = try { Color.parseColor(d.optString("accent", "#F2B705")) } catch (_: Exception) { Color.YELLOW }

    when {
      cur == null && d.optBoolean("empty") -> {
        views.setTextViewText(R.id.widget_status, s("on"))
        views.setTextViewText(R.id.widget_sub, s("none"))
      }
      cur == null -> {
        views.setTextViewText(R.id.widget_status, "—")
        views.setTextViewText(R.id.widget_sub, s("unknown"))
      }
      else -> {
        val power = cur[2].toInt()
        // Кінець поточного стану: склеюємо сусідні інтервали з тим самим станом.
        var end = cur[1]
        for (x in list) if (x[2] == cur[2] && x[0] == end) end = x[1]
        val endTxt = if (end >= list.last()[1] && end - now > 86400) "" else time(end)
        views.setTextViewText(
            R.id.widget_status,
            when (power) { 0 -> s("on"); 1 -> s("off"); else -> s("maybe") },
        )
        views.setTextViewText(
            R.id.widget_sub,
            when {
              endTxt.isEmpty() -> ""
              power == 0 -> s("next", endTxt)
              power == 1 -> s("back", endTxt)
              else -> s("until", endTxt)
            },
        )
      }
    }
    views.setTextColor(
        R.id.widget_status,
        if (cur != null && cur[2] == 1L) context.getColor(R.color.widget_ink) else accent,
    )

    if (list.isEmpty()) {
      views.setViewVisibility(R.id.widget_strip, View.GONE)
    } else {
      views.setViewVisibility(R.id.widget_strip, View.VISIBLE)
      views.setImageViewBitmap(R.id.widget_strip, strip(context, list, now, accent))
    }
  }

  /** Смужка на 24 год від початку поточної години. */
  private fun strip(context: Context, list: List<LongArray>, now: Long, accent: Int): Bitmap {
    val w = 720
    val h = 56
    val bmp = Bitmap.createBitmap(w, h, Bitmap.Config.ARGB_8888)
    val c = Canvas(bmp)
    val from = now - now % 3600
    val span = 24 * 3600L
    val off = context.getColor(R.color.widget_off)
    val p = Paint(Paint.ANTI_ALIAS_FLAG)
    val barTop = 8f
    val barBottom = h - 8f
    val slots = 48
    val gap = 3f
    val slotW = (w - gap * (slots - 1)) / slots
    for (i in 0 until slots) {
      val mid = from + i * 1800L + 900
      val x = list.firstOrNull { it[0] <= mid && mid < it[1] }
      p.color = when (x?.get(2)?.toInt()) {
        0 -> accent
        1 -> off
        2 -> blend(accent, off)
        else -> context.getColor(R.color.widget_line)
      }
      val left = i * (slotW + gap)
      c.drawRoundRect(RectF(left, barTop, left + slotW, barBottom), 4f, 4f, p)
    }
    // Мітка «зараз».
    p.color = context.getColor(R.color.widget_ink)
    val nx = ((now - from).toFloat() / span) * w
    c.drawRoundRect(RectF(nx - 2.5f, 0f, nx + 2.5f, h.toFloat()), 2.5f, 2.5f, p)
    return bmp
  }

  private fun blend(a: Int, b: Int): Int = Color.rgb(
      (Color.red(a) + Color.red(b)) / 2,
      (Color.green(a) + Color.green(b)) / 2,
      (Color.blue(a) + Color.blue(b)) / 2,
  )
}
