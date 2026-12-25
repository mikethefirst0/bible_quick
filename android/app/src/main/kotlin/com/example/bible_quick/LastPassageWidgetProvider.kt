package com.example.bible_quick

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.os.Build
import android.widget.RemoteViews

/**
 * Android home screen widget ("Последнее место") showing the most recently
 * opened Bible reference and launching straight to it when tapped.
 */
class LastPassageWidgetProvider : AppWidgetProvider() {

    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
    ) {
        for (appWidgetId in appWidgetIds) {
            updateAppWidget(context, appWidgetManager, appWidgetId)
        }
    }

    companion object {
        const val PREFS_NAME = "bible_quick_widget"
        const val KEY_BOOK_ID = "book_id"
        const val KEY_CHAPTER = "chapter"
        const val KEY_VERSE = "verse"
        const val KEY_REF_LABEL = "ref_label"
        const val KEY_BOOK_NAME = "book_name"

        const val EXTRA_BOOK_ID = "open_book_id"
        const val EXTRA_CHAPTER = "open_chapter"
        const val EXTRA_VERSE = "open_verse"
        const val ACTION_OPEN_PASSAGE = "com.example.bible_quick.ACTION_OPEN_PASSAGE"

        fun saveAndRefresh(
            context: Context,
            bookId: Int,
            chapter: Int,
            verse: Int,
            referenceLabel: String,
            bookName: String,
        ) {
            val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            prefs.edit()
                .putInt(KEY_BOOK_ID, bookId)
                .putInt(KEY_CHAPTER, chapter)
                .putInt(KEY_VERSE, verse)
                .putString(KEY_REF_LABEL, referenceLabel)
                .putString(KEY_BOOK_NAME, bookName)
                .apply()

            updateAll(context)
        }

        fun updateAll(context: Context) {
            val appWidgetManager = AppWidgetManager.getInstance(context)
            val component = ComponentName(context, LastPassageWidgetProvider::class.java)
            val ids = appWidgetManager.getAppWidgetIds(component)
            if (ids.isEmpty()) {
                return
            }
            for (id in ids) {
                updateAppWidget(context, appWidgetManager, id)
            }
        }

        fun updateAppWidget(
            context: Context,
            appWidgetManager: AppWidgetManager,
            appWidgetId: Int,
        ) {
            val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            val bookId = prefs.getInt(KEY_BOOK_ID, -1)
            val chapter = prefs.getInt(KEY_CHAPTER, 1)
            val verse = prefs.getInt(KEY_VERSE, 1)
            val refLabel = prefs.getString(KEY_REF_LABEL, null)
            val bookName = prefs.getString(KEY_BOOK_NAME, null)

            val views = RemoteViews(context.packageName, R.layout.widget_last_passage)
            views.setTextViewText(
                R.id.widget_title,
                context.getString(R.string.widget_last_passage_label),
            )

            if (bookId in 1..66 && !refLabel.isNullOrBlank()) {
                views.setTextViewText(R.id.widget_reference, refLabel)
                views.setTextViewText(
                    R.id.widget_book_name,
                    if (!bookName.isNullOrBlank()) {
                        bookName
                    } else {
                        context.getString(R.string.widget_last_passage_empty_book)
                    },
                )
            } else {
                views.setTextViewText(
                    R.id.widget_reference,
                    context.getString(R.string.widget_last_passage_empty_ref),
                )
                views.setTextViewText(
                    R.id.widget_book_name,
                    context.getString(R.string.widget_last_passage_empty_book),
                )
            }

            val launchIntent = Intent(context, MainActivity::class.java).apply {
                flags = Intent.FLAG_ACTIVITY_NEW_TASK or
                    Intent.FLAG_ACTIVITY_CLEAR_TOP or
                    Intent.FLAG_ACTIVITY_SINGLE_TOP
                if (bookId in 1..66 && chapter >= 1) {
                    action = ACTION_OPEN_PASSAGE
                    putExtra(EXTRA_BOOK_ID, bookId)
                    putExtra(EXTRA_CHAPTER, chapter)
                    putExtra(EXTRA_VERSE, if (verse >= 1) verse else 1)
                } else {
                    action = Intent.ACTION_MAIN
                }
            }

            val flags = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            } else {
                PendingIntent.FLAG_UPDATE_CURRENT
            }
            val pendingIntent = PendingIntent.getActivity(
                context,
                appWidgetId,
                launchIntent,
                flags,
            )
            views.setOnClickPendingIntent(R.id.widget_root, pendingIntent)

            appWidgetManager.updateAppWidget(appWidgetId, views)
        }
    }
}
