package ua.svitlo.svitlo_ua

import android.content.Context
import android.content.res.Configuration
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.RectF
import android.graphics.Typeface
import android.os.Build
import android.text.TextPaint
import android.text.TextUtils
import org.json.JSONObject
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import kotlin.math.max
import kotlin.math.min

/** Малює віджет у Bitmap розміру [wDp]×[hDp]. */
class WidgetRenderer(
    private val context: Context,
    private val d: JSONObject?,
    private val wDp: Float,
    private val hDp: Float,
) {
  private val zone = ZoneId.of("Europe/Kyiv")
  private val hm = DateTimeFormatter.ofPattern("HH:mm").withZone(zone)
  private val now = System.currentTimeMillis() / 1000

  // Масштаб: щільність екрана, але не більше ~1.6 Мп на картинку.
  private val density = context.resources.displayMetrics.density
  private val scale = min(density, kotlin.math.sqrt(1_600_000f / (wDp * hDp)))
  private fun dp(v: Float) = v * scale

  private class Iv(val start: Long, val end: Long, val power: Int)

  private fun parseIv(a: org.json.JSONArray?): List<Iv> = buildList {
    if (a == null) return@buildList
    for (i in 0 until a.length()) {
      val x = a.getJSONArray(i)
      add(Iv(x.getLong(0), x.getLong(1), x.getInt(2)))
    }
  }

  private val iv: List<Iv> = parseIv(d?.optJSONArray("iv"))

  /** Усі збережені місця (якщо їх кілька — віджет показує список). */
  private class PlaceRow(val name: String, val queue: String, val street: String, val iv: List<Iv>, val empty: Boolean, val em: Boolean)

  private val places: List<PlaceRow> = buildList {
    val a = d?.optJSONArray("places") ?: return@buildList
    for (i in 0 until a.length()) {
      val o = a.getJSONObject(i)
      add(PlaceRow(o.optString("name"), o.optString("queue"), o.optString("street"), parseIv(o.optJSONArray("iv")), o.optBoolean("empty"), o.optBoolean("em")))
    }
  }

  private fun at(t: Long) = iv.firstOrNull { it.start <= t && t < it.end }

  private val cur = at(now)

  // ---------- Тема ----------

  private val night: Boolean = when (d?.optString("mode")) {
    "light" -> false
    "dark" -> true
    else -> (context.resources.configuration.uiMode and Configuration.UI_MODE_NIGHT_MASK) ==
        Configuration.UI_MODE_NIGHT_YES
  }
  private val pal: JSONObject = d?.optJSONObject(if (night) "night" else "day") ?: JSONObject()
  private fun c(key: String, fallback: String) = try {
    Color.parseColor(pal.optString(key, fallback))
  } catch (_: Exception) { Color.parseColor(fallback) }

  private val style = d?.optString("style") ?: "solid"
  private val accent = c("on", if (night) "#F5C02A" else "#F2B705")
  private val offColor = c("off", if (night) "#57534B" else "#2B2A26")
  private val maybeColor = c("maybe", if (night) "#6B6455" else "#C9BFA8")

  // «Кольоровий» стиль: тло — колір акценту, коли світло є, і темне, коли немає.
  private val colorful = style == "color"
  private val colorOn = colorful && (cur == null || cur.power != 1)
  private val bg: Int = when {
    colorful && colorOn -> accent
    colorful -> Color.parseColor("#1C1B18")
    style == "glass" -> withAlpha(c("bg", if (night) "#12110F" else "#F3EFE6"), if (night) 0.62f else 0.70f)
    else -> c("bg", if (night) "#12110F" else "#F3EFE6")
  }
  private val ink: Int = when {
    colorful && colorOn -> c("onAccent", "#1C1B18")
    colorful -> Color.parseColor("#EFEBE2")
    else -> c("ink", if (night) "#EFEBE2" else "#1C1B18")
  }
  private val muted: Int = if (colorful) withAlpha(ink, 0.62f) else c("muted", if (night) "#8D877C" else "#78736A")
  private val line: Int = if (colorful) withAlpha(ink, 0.16f) else c("line", if (night) "#2E2C28" else "#DCD6C9")
  /** Колір «світло є» на смужці (на кольоровому тлі — темний, щоб видно). */
  private val barOn: Int = if (colorful && colorOn) ink else accent
  private val barOff: Int = if (colorful && colorOn) withAlpha(ink, 0.22f) else offColor
  private val barMaybe: Int = if (colorful && colorOn) withAlpha(ink, 0.5f) else maybeColor

  private fun withAlpha(color: Int, a: Float) =
      Color.argb((a * 255).toInt(), Color.red(color), Color.green(color), Color.blue(color))

  // ---------- Шрифти застосунку (змінні: Unbounded, Golos) ----------

  private fun font(file: String, weight: Int): Typeface {
    val key = "$file/$weight"
    fontCache[key]?.let { return it }
    val tf = try {
      if (Build.VERSION.SDK_INT >= 26) {
        Typeface.Builder(context.assets, "flutter_assets/assets/fonts/$file")
            .setFontVariationSettings("'wght' $weight")
            .build()
      } else {
        Typeface.createFromAsset(context.assets, "flutter_assets/assets/fonts/$file")
      }
    } catch (_: Exception) {
      Typeface.create(Typeface.DEFAULT, if (weight >= 600) Typeface.BOLD else Typeface.NORMAL)
    }
    fontCache[key] = tf
    return tf
  }

  private fun display(size: Float, color: Int, weight: Int = 600) = TextPaint(Paint.ANTI_ALIAS_FLAG).apply {
    typeface = font("Unbounded.ttf", weight); textSize = dp(size); this.color = color
  }

  private fun body(size: Float, color: Int, weight: Int = 450) = TextPaint(Paint.ANTI_ALIAS_FLAG).apply {
    typeface = font("GolosText.ttf", weight); textSize = dp(size); this.color = color
  }

  private fun label(size: Float, color: Int) = body(size, color, 600).apply { letterSpacing = 0.08f }

  // ---------- Тексти ----------

  private val t = d?.optJSONObject("t") ?: JSONObject()
  private fun s(key: String, arg: String? = null): String {
    val v = t.optString(key, "")
    return if (arg == null) v else v.replace("{0}", arg)
  }

  private fun time(sec: Long) = hm.format(Instant.ofEpochSecond(sec))

  /** Кінець поточного стану (склеюючи сусідні проміжки), або null, якщо невідомо. */
  private val curEnd: Long? = cur?.let { c0 ->
    var end = c0.end
    for (x in iv) if (x.power == c0.power && x.start == end) end = x.end
    if (end >= iv.last().end && end - now > 86400) null else end
  }

  /** Екстрені відключення: графіки зараз можуть не діяти. */
  private val emergency = d?.optBoolean("em") == true
  private val red = Color.parseColor("#D9442E")

  private val statusText: String = when {
    d == null -> "Є Світло"
    emergency && cur == null -> s("emOff")
    cur == null -> if (d.optBoolean("empty")) s("noSched") else "—"
    cur.power == 0 -> s("on")
    cur.power == 1 -> s("off")
    else -> s("maybe")
  }

  private val subText: String = when {
    emergency && cur == null -> s("emSub")
    d == null -> "Відкрийте застосунок і додайте адресу"
    cur == null -> if (d.optBoolean("empty")) s("noSchedSub") else s("unknown")
    curEnd == null -> ""
    cur.power == 0 -> s("next", time(curEnd))
    cur.power == 1 -> s("back", time(curEnd))
    else -> s("until", time(curEnd))
  }

  val description: String get() = "$statusText. $subText"

  private val header: String = run {
    if (d == null) return@run ""
    val name = d.optString("name")
    val street = d.optString("street")
    if (street.isEmpty()) name else "$name · $street"
  }
  private val queueLabel: String = d?.optString("queue")?.takeIf { it.isNotEmpty() }?.let { s("queue", it) } ?: ""

  // ---------- Малювання ----------

  fun render(): Bitmap {
    val w = dp(wDp)
    val h = dp(hDp)
    val bmp = Bitmap.createBitmap(max(1, w.toInt()), max(1, h.toInt()), Bitmap.Config.ARGB_8888)
    val cv = Canvas(bmp)
    val radius = dp(24f)
    val p = Paint(Paint.ANTI_ALIAS_FLAG)
    p.color = bg
    cv.drawRoundRect(RectF(0f, 0f, w, h), radius, radius, p)
    if (style != "color") {
      p.style = Paint.Style.STROKE
      p.strokeWidth = dp(1f)
      p.color = if (style == "glass") withAlpha(if (night) Color.WHITE else Color.BLACK, 0.08f) else line
      cv.drawRoundRect(RectF(dp(0.5f), dp(0.5f), w - dp(0.5f), h - dp(0.5f)), radius, radius, p)
      p.style = Paint.Style.FILL
    }

    val pad = dp(if (wDp < 170) 14f else 18f)
    val area = RectF(pad, pad, w - pad, h - pad)
    when {
      places.size > 1 && wDp >= 200 -> drawList(cv, area)
      hDp >= 250 && wDp >= 250 -> drawLarge(cv, area)
      wDp < 200 -> drawSmall(cv, area)
      else -> drawMedium(cv, area)
    }
    return bmp
  }

  /** Крапка стану + підпис зверху. Повертає нижню межу. */
  private fun drawHeader(cv: Canvas, a: RectF): Float {
    val paint = label(10.5f, muted)
    val dot = dp(7f)
    val cy = a.top + dp(7f)
    val p = Paint(Paint.ANTI_ALIAS_FLAG)
    when {
      cur == null && d?.optBoolean("empty") != true -> { p.color = line; cv.drawCircle(a.left + dot / 2, cy, dot / 2, p) }
      cur?.power == 1 -> {
        p.style = Paint.Style.STROKE; p.strokeWidth = dp(1.8f); p.color = ink
        cv.drawCircle(a.left + dot / 2, cy, dot / 2 - dp(0.9f), p)
      }
      else -> { p.color = barOn; cv.drawCircle(a.left + dot / 2, cy, dot / 2, p) }
    }
    val x = a.left + dot + dp(8f)
    val base = cy - (paint.ascent() + paint.descent()) / 2
    // Черга праворуч, назва й вулиця — скільки влізе.
    var right = a.right
    if (queueLabel.isNotEmpty() && wDp >= 170) {
      val qp = label(10.5f, ink)
      val qw = qp.measureText(queueLabel.uppercase())
      cv.drawText(queueLabel.uppercase(), a.right - qw, base, qp)
      right = a.right - qw - dp(10f)
    }
    val headerPaint = body(12f, muted, 500)
    val txt = TextUtils.ellipsize(header, headerPaint, right - x, TextUtils.TruncateAt.END).toString()
    cv.drawText(txt, x, base, headerPaint)
    return cy + dp(10f)
  }

  /** Текст, що зменшується, поки не влізе в ширину. Повертає базову лінію. */
  private fun fitText(cv: Canvas, text: String, paint: TextPaint, x: Float, top: Float, width: Float, minSize: Float): Float {
    while (paint.measureText(text) > width && paint.textSize > dp(minSize)) paint.textSize -= dp(0.5f)
    val txt = TextUtils.ellipsize(text, paint, width, TextUtils.TruncateAt.END).toString()
    val base = top - paint.ascent()
    cv.drawText(txt, x, base, paint)
    return base
  }

  /** Маленький червоний напис унизу замість смужки. Повертає true, якщо намальовано. */
  private fun drawEmergencyFooter(cv: Canvas, a: RectF): Boolean {
    if (!emergency) return false
    val p = body(12f, if (colorful) ink else red, 600)
    val txt = TextUtils.ellipsize(s("em"), p, a.width(), TextUtils.TruncateAt.END).toString()
    cv.drawText(txt, a.left, a.bottom - p.descent(), p)
    return true
  }

  private fun statusColor() = when {
    emergency && cur == null && !colorful -> red
    cur?.power == 1 || colorful -> ink
    else -> barOn
  }

  private fun drawSmall(cv: Canvas, a: RectF) {
    var y = drawHeader(cv, a) + dp(10f)
    val st = display(15f, statusColor())
    y = fitText(cv, statusText, st, a.left, y, a.width(), 11f) + st.descent()
    val end = if (emergency) null else curEnd
    if (end != null) {
      // Великий час — коли зміниться стан.
      val tmpl = when (cur?.power) { 0 -> s("next"); 1 -> s("back"); else -> s("until") }
      val pre = tmpl.replace("{0}", "").trim()
      val big = display(min(34f, hDp / 4.6f), ink, 500)
      y = fitText(cv, time(end), big, a.left, y + dp(6f), a.width(), 18f) + big.descent()
      if (pre.isNotEmpty()) fitText(cv, pre, body(12f, muted), a.left, y + dp(1f), a.width(), 9f)
    } else if (subText.isNotEmpty()) {
      wrap(cv, subText, body(12.5f, muted), a.left, y + dp(6f), a.width(), 3)
    }
    if (drawEmergencyFooter(cv, a)) return
    // 12 годин наперед від поточної години.
    val from = now - now % 3600
    drawStrip(cv, RectF(a.left, a.bottom - dp(12f), a.right, a.bottom), from, 12 * 3600, 24, marker = true)
  }

  private fun drawMedium(cv: Canvas, a: RectF) {
    var y = drawHeader(cv, a) + dp(12f)
    val st = display(min(24f, hDp / 5.2f), statusColor())
    y = fitText(cv, statusText, st, a.left, y, a.width(), 13f) + st.descent()
    if (subText.isNotEmpty()) fitText(cv, subText, body(14f, muted), a.left, y + dp(4f), a.width(), 10f)
    if (drawEmergencyFooter(cv, a)) return
    // 24 години від поточної, з мітками годин.
    val labels = body(10f, muted, 500)
    val labelsH = labels.descent() - labels.ascent()
    val barTop = a.bottom - labelsH - dp(6f) - dp(14f)
    val from = now - now % 3600
    drawStrip(cv, RectF(a.left, barTop, a.right, barTop + dp(14f)), from, 24 * 3600, 48, marker = true)
    drawHourLabels(cv, a.left, a.right, barTop + dp(14f) + dp(6f), from, 24 * 3600, labels)
  }

  private fun drawLarge(cv: Canvas, a: RectF) {
    var y = drawHeader(cv, a) + dp(14f)
    val st = display(26f, statusColor())
    y = fitText(cv, statusText, st, a.left, y, a.width(), 14f) + st.descent()
    if (subText.isNotEmpty()) y = fitText(cv, subText, body(14.5f, muted), a.left, y + dp(4f), a.width(), 10f) + dp(4f)
    y += dp(16f)
    if (drawEmergencyFooter(cv, a)) return

    val today = LocalDate.now(zone).atStartOfDay(zone).toEpochSecond()
    val tomorrow = LocalDate.now(zone).plusDays(1).atStartOfDay(zone).toEpochSecond()
    val labels = body(10f, muted, 500)
    val labelsH = labels.descent() - labels.ascent()
    for ((name, start) in listOf(s("today") to today, s("tomorrow") to tomorrow)) {
      val lp = label(10.5f, muted)
      cv.drawText(name.uppercase(), a.left, y - lp.ascent(), lp)
      y += lp.descent() - lp.ascent() + dp(6f)
      val known = iv.any { it.start < start + 86400 && it.end > start }
      drawStrip(cv, RectF(a.left, y, a.right, y + dp(16f)), start, 86400, 48,
          marker = start == today, dimPast = true, known = known)
      if (!known && start == tomorrow) {
        // Графік на завтра ще не опублікували — без підписів годин.
        y += dp(16f) + dp(14f)
        continue
      }
      y += dp(16f) + dp(5f)
      drawHourLabels(cv, a.left, a.right, y, start, 86400, labels)
      y += labelsH + dp(12f)
    }

    // Найближчі відключення.
    val next = mergedOutages().filter { it.second > now }.take(3)
    val room = a.bottom - y
    if (next.isNotEmpty() && room > dp(40f)) {
      val lp = label(10.5f, muted)
      cv.drawText(s("upcoming").uppercase(), a.left, y - lp.ascent(), lp)
      y += lp.descent() - lp.ascent() + dp(6f)
      val row = body(14f, ink, 500)
      val rowH = row.descent() - row.ascent() + dp(5f)
      for ((st0, en, power) in next) {
        if (y + rowH > a.bottom) break
        val day = if (st0 >= tomorrow) s("tomorrow") else s("today")
        val txt = "${time(max(st0, now - now % 60))}–${time(en)}"
        val p = Paint(Paint.ANTI_ALIAS_FLAG).apply { color = if (power == 2) barMaybe else barOff }
        val cy = y + rowH / 2 - dp(2f)
        cv.drawRoundRect(RectF(a.left, cy - dp(5f), a.left + dp(10f), cy + dp(5f)), dp(3f), dp(3f), p)
        cv.drawText(txt, a.left + dp(18f), y - row.ascent(), row)
        val dp0 = body(13f, muted)
        cv.drawText(day, a.right - dp0.measureText(day), y - row.ascent(), dp0)
        y += rowH
      }
    } else if (next.isEmpty() && d?.optBoolean("empty") != true && iv.isNotEmpty() && room > dp(24f)) {
      fitText(cv, s("clear"), body(14f, muted), a.left, y, a.width(), 10f)
    }
  }

  /** Кілька місць: назва, великий стан, коли зміниться, смужка на 12 год з годинами. */
  private fun drawList(cv: Canvas, a: RectF) {
    val n = places.size
    val gap = dp(14f)
    val minRow = dp(64f)
    val fit = max(1, min(n, ((a.height() + gap) / (minRow + gap)).toInt()))
    val rowH = (a.height() - gap * (fit - 1)) / fit
    val from = now - now % 3600
    for (k in 0 until fit) {
      val pl = places[k]
      val top = a.top + k * (rowH + gap)
      val bottom = top + rowH
      val c0 = pl.iv.firstOrNull { it.start <= now && now < it.end }
      var end = c0?.end
      if (c0 != null) for (x in pl.iv) if (x.power == c0.power && x.start == end) end = x.end
      val known = end != null && !(end >= (pl.iv.lastOrNull()?.end ?: 0) && end - now > 86400)
      val status = when {
        pl.em && c0 == null -> s("emOff")
        c0 == null -> if (pl.empty) s("noSched") else "—"
        c0.power == 0 -> s("on")
        c0.power == 1 -> s("off")
        else -> s("maybe")
      }
      val sub = when {
        pl.em && c0 == null -> s("emSub")
        c0 == null -> if (pl.empty) s("noSchedSub") else s("unknown")
        !known -> ""
        else -> {
          val tm = time(end!!)
          val left = formatLeft(end - now)
          when (c0.power) {
            0 -> s("next", tm)
            1 -> s("back", tm)
            else -> s("until", tm)
          } + " · " + left
        }
      }
      val statusColor = when {
        pl.em && c0 == null && !colorful -> red
        c0?.power == 1 || colorful -> ink
        else -> barOn
      }

      // 1. Назва · вулиця · черга — дрібно.
      val nameP = body(11.5f, muted, 500)
      var y = top - nameP.ascent()
      val title = listOf(pl.name, pl.street, if (pl.queue.isEmpty()) "" else s("queue", pl.queue))
          .filter { it.isNotEmpty() }.joinToString(" · ")
      cv.drawText(TextUtils.ellipsize(title, nameP, a.width(), TextUtils.TruncateAt.END).toString(), a.left, y, nameP)
      y += nameP.descent() + dp(4f)

      // 2. Великий стан.
      val roomy = rowH > dp(96f)
      val stP = display(if (roomy) 20f else 16f, statusColor)
      y = fitText(cv, status, stP, a.left, y, a.width(), 12f) + stP.descent()

      // 3. Коли зміниться — окремим рядком, без обрізання часу.
      if (sub.isNotEmpty()) {
        val subP = body(if (roomy) 13.5f else 12.5f, ink, 500)
        y = fitText(cv, sub, subP, a.left, y + dp(2f), a.width(), 10f) + subP.descent()
      }

      // 4. Внизу: смужка на 12 год з годинами або червоний напис.
      if (pl.em) {
        val ep = body(11.5f, if (colorful) ink else red, 600)
        cv.drawText(TextUtils.ellipsize(s("em"), ep, a.width(), TextUtils.TruncateAt.END).toString(),
            a.left, bottom - ep.descent(), ep)
      } else if (pl.iv.isNotEmpty()) {
        val labels = body(9.5f, muted, 500)
        val labelsH = labels.descent() - labels.ascent()
        val withLabels = bottom - y > dp(10f) + labelsH + dp(14f)
        val barH = dp(10f)
        val barBottom = if (withLabels) bottom - labelsH - dp(3f) else bottom
        if (barBottom - barH > y + dp(4f)) {
          drawStripFor(cv, RectF(a.left, barBottom - barH, a.right, barBottom), pl.iv, from, 12 * 3600, 24, true)
          if (withLabels) drawListLabels(cv, a.left, a.right, barBottom + dp(3f), from, labels)
        }
      }
    }
    if (fit < n) {
      val more = "+${n - fit}"
      val mp = body(11f, muted, 600)
      cv.drawText(more, a.right - mp.measureText(more), a.bottom + dp(10f), mp)
    }
  }

  /** «зараз», +3, +6, +9, +12 год під смужкою. */
  private fun drawListLabels(cv: Canvas, left: Float, right: Float, top: Float, from: Long, paint: TextPaint) {
    for (i in 0..4) {
      val t0 = from + 3 * 3600L * i
      val txt = if (i == 0) s("now") else hm.format(Instant.ofEpochSecond(t0))
      val x = left + (right - left) * i / 4
      val tw = paint.measureText(txt)
      val tx = when (i) { 0 -> x; 4 -> x - tw; else -> x - tw / 2 }
      cv.drawText(txt, tx, top - paint.ascent(), paint)
    }
  }

  /** «2 год 30 хв» / «45 хв». */
  private fun formatLeft(sec: Long): String {
    val m = (sec + 59) / 60
    val h = m / 60
    val mm = m % 60
    val hs = s("h").ifEmpty { "год" }
    val ms = s("m").ifEmpty { "хв" }
    return when {
      h == 0L -> "$mm $ms"
      mm == 0L -> "$h $hs"
      else -> "$h $hs $mm $ms"
    }
  }

  private fun drawStripFor(cv: Canvas, r: RectF, list: List<Iv>, from: Long, span: Int, slots: Int, marker: Boolean) {
    val p = Paint(Paint.ANTI_ALIAS_FLAG)
    val gap = dp(2f)
    val sw = (r.width() - gap * (slots - 1)) / slots
    val step = span / slots
    val rad = min(dp(3f), sw / 2)
    for (i in 0 until slots) {
      val mid = from + i.toLong() * step + step / 2
      val x = list.firstOrNull { it.start <= mid && mid < it.end }
      p.color = when (x?.power) { 0 -> barOn; 1 -> barOff; 2 -> barMaybe; else -> line }
      val l = r.left + i * (sw + gap)
      cv.drawRoundRect(RectF(l, r.top, l + sw, r.bottom), rad, rad, p)
    }
    if (marker && now in from until from + span) {
      val nx = r.left + r.width() * (now - from).toFloat() / span
      p.color = ink
      cv.drawRoundRect(RectF(nx - dp(1.5f), r.top - dp(2f), nx + dp(1.5f), r.bottom + dp(2f)), dp(1.5f), dp(1.5f), p)
    }
  }

  /** Відключення (немає/можливо), склеєні в суцільні проміжки. */
  private fun mergedOutages(): List<Triple<Long, Long, Int>> {
    val out = ArrayList<Triple<Long, Long, Int>>()
    for (x in iv) {
      if (x.power == 0) continue
      val last = out.lastOrNull()
      if (last != null && last.second == x.start && last.third == x.power) {
        out[out.size - 1] = Triple(last.first, x.end, x.power)
      } else {
        out.add(Triple(x.start, x.end, x.power))
      }
    }
    return out
  }

  private fun drawStrip(
      cv: Canvas, r: RectF, from: Long, span: Int, slots: Int,
      marker: Boolean, dimPast: Boolean = false, known: Boolean = true,
  ) {
    val p = Paint(Paint.ANTI_ALIAS_FLAG)
    val gap = dp(if (slots > 30) 2f else 3f)
    val sw = (r.width() - gap * (slots - 1)) / slots
    val step = span / slots
    val rad = min(dp(3.5f), sw / 2)
    for (i in 0 until slots) {
      val t0 = from + i.toLong() * step
      val x = if (known) at(t0 + step / 2) else null
      var col = when (x?.power) {
        0 -> barOn
        1 -> barOff
        2 -> barMaybe
        else -> line
      }
      if (dimPast && t0 + step <= now) col = withAlpha(col, Color.alpha(col) / 255f * 0.35f)
      p.color = col
      val l = r.left + i * (sw + gap)
      cv.drawRoundRect(RectF(l, r.top, l + sw, r.bottom), rad, rad, p)
    }
    if (marker && now in from until from + span) {
      val nx = r.left + r.width() * (now - from).toFloat() / span
      p.color = ink
      cv.drawRoundRect(RectF(nx - dp(1.5f), r.top - dp(3f), nx + dp(1.5f), r.bottom + dp(3f)), dp(1.5f), dp(1.5f), p)
    }
  }

  private fun drawHourLabels(cv: Canvas, left: Float, right: Float, top: Float, from: Long, span: Int, paint: TextPaint) {
    val n = 4
    for (i in 0..n) {
      val t0 = from + span.toLong() * i / n
      val txt = if (i == n && span == 86400 && t0 % 86400 == from % 86400) "24" else
        hm.format(Instant.ofEpochSecond(t0)).substring(0, 2)
      val x = left + (right - left) * i / n
      val tw = paint.measureText(txt)
      val tx = when (i) { 0 -> x; n -> x - tw; else -> x - tw / 2 }
      cv.drawText(txt, tx, top - paint.ascent(), paint)
    }
  }

  /** Перенос тексту в кілька рядків. */
  private fun wrap(cv: Canvas, text: String, paint: TextPaint, x: Float, top: Float, width: Float, maxLines: Int) {
    val words = text.split(' ')
    var lineTxt = ""
    var y = top - paint.ascent()
    var lines = 0
    for (wd in words) {
      val test = if (lineTxt.isEmpty()) wd else "$lineTxt $wd"
      if (paint.measureText(test) <= width || lineTxt.isEmpty()) {
        lineTxt = test
      } else {
        cv.drawText(lineTxt, x, y, paint)
        y += paint.descent() - paint.ascent()
        lineTxt = wd
        if (++lines == maxLines - 1) break
      }
    }
    cv.drawText(TextUtils.ellipsize(lineTxt, paint, width, TextUtils.TruncateAt.END).toString(), x, y, paint)
  }

  companion object {
    private val fontCache = HashMap<String, Typeface>()
  }
}
