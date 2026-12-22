package com.example.onetask

import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.Context
import android.net.Uri
import android.view.View
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetLaunchIntent

class OneTaskWidgetProvider : AppWidgetProvider() {
    override fun onUpdate(
        context: Context,
        manager: AppWidgetManager,
        appWidgetIds: IntArray
    ) {
        for (appWidgetId in appWidgetIds) {
            val prefs = context.getSharedPreferences(
                "HomeWidgetPreferences", Context.MODE_PRIVATE
            )
            val task = prefs.getString("task_text", null)
            val views = RemoteViews(context.packageName, R.layout.widget_onetask)

            if (task.isNullOrEmpty()) {
                views.setViewVisibility(R.id.txt_task, View.GONE)
                views.setViewVisibility(R.id.btn_check, View.GONE)
                views.setViewVisibility(R.id.btn_cancel, View.GONE)
                views.setViewVisibility(R.id.btn_add, View.VISIBLE)
            } else {
                views.setTextViewText(R.id.txt_task, task)
                views.setViewVisibility(R.id.txt_task, View.VISIBLE)
                views.setViewVisibility(R.id.btn_check, View.VISIBLE)
                views.setViewVisibility(R.id.btn_cancel, View.VISIBLE)
                views.setViewVisibility(R.id.btn_add, View.GONE)
            }

            views.setOnClickPendingIntent(
                R.id.btn_check,
                HomeWidgetLaunchIntent.getActivity(
                    context, MainActivity::class.java, Uri.parse("onetask://check")
                )
            )
            views.setOnClickPendingIntent(
                R.id.btn_cancel,
                HomeWidgetLaunchIntent.getActivity(
                    context, MainActivity::class.java, Uri.parse("onetask://cancel")
                )
            )
            views.setOnClickPendingIntent(
                R.id.btn_add,
                HomeWidgetLaunchIntent.getActivity(
                    context, MainActivity::class.java, Uri.parse("onetask://add")
                )
            )

            manager.updateAppWidget(appWidgetId, views)
        }
    }
}
