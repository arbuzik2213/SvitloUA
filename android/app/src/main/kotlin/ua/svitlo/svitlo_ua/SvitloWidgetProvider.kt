package ua.svitlo.svitlo_ua

import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.SharedPreferences
import android.content.res.Configuration
import android.os.Bundle
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetLaunchIntent
import es.antonborri.home_widget.HomeWidgetPlugin
import es.antonborri.home_widget.HomeWidgetProvider
import org.json.JSONObject

/**
 * Віджет «Світло». Малюється цілком однією картинкою (WidgetRenderer),
 * тож виглядає як застосунок: ті самі шрифти, тема й колір.
 *
 * Три розміри — три пункти у списку віджетів; кожен ще й розтягується,
 * і вигляд підлаштовується під фактичний розмір.
 */
open class SvitloWidgetProvider : HomeWidgetProvider() {

  /** Розмір за замовчуванням (dp), поки лаунчер не повідомив справжній. */
  open val defaultSize = Pair(250f, 120f)

  override fun onUpdate(
      context: Context,
      appWidgetManager: AppWidgetManager,
      appWidgetIds: IntArray,
      widgetData: SharedPreferences,
  ) {
    for (id in appWidgetIds) draw(context, appWidgetManager, id, widgetData)
  }

  override fun onAppWidgetOptionsChanged(
      context: Context,
      appWidgetManager: AppWidgetManager,
      appWidgetId: Int,
      newOptions: Bundle,
  ) {
    super.onAppWidgetOptionsChanged(context, appWidgetManager, appWidgetId, newOptions)
    draw(context, appWidgetManager, appWidgetId, HomeWidgetPlugin.getData(context))
  }

  private fun draw(context: Context, manager: AppWidgetManager, id: Int, prefs: SharedPreferences) {
    val raw = prefs.getString("svitlo", null)
    val data = try { raw?.let { JSONObject(it) } } catch (_: Exception) { null }
    val (w, h) = sizeOf(context, manager, id)
    val views = RemoteViews(context.packageName, R.layout.svitlo_widget)
    try {
      val r = WidgetRenderer(context, data, w, h)
      views.setImageViewBitmap(R.id.widget_image, r.render())
      views.setContentDescription(R.id.widget_image, r.description)
    } catch (_: Throwable) {
      // Не малюємо нічого дивного — лаунчер покаже попередній стан.
      return
    }
    views.setOnClickPendingIntent(
        R.id.widget_image,
        HomeWidgetLaunchIntent.getActivity(context, MainActivity::class.java),
    )
    manager.updateAppWidget(id, views)
  }

  /** Фактичний розмір віджета в dp з урахуванням орієнтації. */
  private fun sizeOf(context: Context, manager: AppWidgetManager, id: Int): Pair<Float, Float> {
    val o = manager.getAppWidgetOptions(id)
    val minW = o.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH)
    val maxW = o.getInt(AppWidgetManager.OPTION_APPWIDGET_MAX_WIDTH)
    val minH = o.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_HEIGHT)
    val maxH = o.getInt(AppWidgetManager.OPTION_APPWIDGET_MAX_HEIGHT)
    val land = context.resources.configuration.orientation == Configuration.ORIENTATION_LANDSCAPE
    val w = if (land) maxW else minW
    val h = if (land) minH else maxH
    return if (w <= 0 || h <= 0) defaultSize else Pair(w.toFloat(), h.toFloat())
  }
}

class SvitloWidgetSmall : SvitloWidgetProvider() {
  override val defaultSize = Pair(150f, 150f)
}

class SvitloWidgetLarge : SvitloWidgetProvider() {
  override val defaultSize = Pair(300f, 300f)
}
