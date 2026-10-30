package com.subwatch.subwatch

import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.SharedPreferences
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetLaunchIntent
import es.antonborri.home_widget.HomeWidgetProvider

/**
 * The home-screen widget: this month's total and the next renewal. The app
 * writes the three lines (lib/services/widget_sync.dart) whenever a
 * subscription changes; tapping the widget opens SubWatch.
 */
class SubWatchWidgetProvider : HomeWidgetProvider() {
    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
        widgetData: SharedPreferences,
    ) {
        for (id in appWidgetIds) {
            val views = RemoteViews(context.packageName, R.layout.subwatch_widget).apply {
                // Before the app has written anything: the phone-language words from res/values{,-hi,-pa}.
                setTextViewText(R.id.widget_total, widgetData.getString("sw_total", null) ?: context.getString(R.string.widget_total))
                setTextViewText(R.id.widget_next, widgetData.getString("sw_next", null) ?: context.getString(R.string.widget_none))
                setTextViewText(R.id.widget_label, widgetData.getString("sw_label", null) ?: context.getString(R.string.widget_label))
                setOnClickPendingIntent(
                    R.id.widget_root,
                    HomeWidgetLaunchIntent.getActivity(context, MainActivity::class.java),
                )
            }
            appWidgetManager.updateAppWidget(id, views)
        }
    }
}
