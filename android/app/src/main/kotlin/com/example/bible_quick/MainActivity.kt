package com.example.bible_quick

import android.app.Activity
import android.content.Intent
import android.content.pm.ShortcutInfo
import android.content.pm.ShortcutManager
import android.graphics.drawable.Icon
import android.os.Build
import android.os.Bundle
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.nio.charset.StandardCharsets

class MainActivity : FlutterActivity() {
    companion object {
        private const val CHANNEL_NAME = "com.example.bible_quick/android_launcher"
        private const val MAX_DYNAMIC_SHORTCUTS = 4
        private const val REQUEST_CODE_CREATE_DOCUMENT = 4102
    }

    private var launcherChannel: MethodChannel? = null
    private var pendingLaunchPassage: Map<String, Int>? = null
    private var pendingSaveContent: String? = null
    private var pendingSaveResult: MethodChannel.Result? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val initial = extractPassageFromIntent(intent)
        if (initial != null) {
            pendingLaunchPassage = initial
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        val passage = extractPassageFromIntent(intent) ?: return
        val channel = launcherChannel
        if (channel != null) {
            channel.invokeMethod("onOpenPassageFromIntent", passage)
        } else {
            pendingLaunchPassage = passage
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL_NAME)
        launcherChannel = channel
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "updateLastPassageWidget" -> {
                    val bookId = call.argument<Int>("bookId")
                    val chapter = call.argument<Int>("chapter")
                    val verse = call.argument<Int>("verse") ?: 1
                    val referenceLabel = call.argument<String>("referenceLabel")
                    val bookName = call.argument<String>("bookName") ?: ""
                    if (bookId == null ||
                        bookId !in 1..66 ||
                        chapter == null ||
                        chapter < 1 ||
                        referenceLabel.isNullOrBlank()
                    ) {
                        result.error("INVALID_ARGS", "Invalid widget passage payload", null)
                        return@setMethodCallHandler
                    }
                    LastPassageWidgetProvider.saveAndRefresh(
                        context = this,
                        bookId = bookId,
                        chapter = chapter,
                        verse = if (verse >= 1) verse else 1,
                        referenceLabel = referenceLabel,
                        bookName = bookName,
                    )
                    result.success(true)
                }

                "pinChapterShortcut" -> {
                    val shortcutId = call.argument<String>("shortcutId")
                    val bookId = call.argument<Int>("bookId")
                    val chapter = call.argument<Int>("chapter")
                    val shortLabel = call.argument<String>("shortLabel")
                    val longLabel = call.argument<String>("longLabel")
                    if (shortcutId.isNullOrBlank() ||
                        bookId == null ||
                        bookId !in 1..66 ||
                        chapter == null ||
                        chapter < 1 ||
                        shortLabel.isNullOrBlank() ||
                        longLabel.isNullOrBlank()
                    ) {
                        result.error("INVALID_ARGS", "Invalid chapter shortcut payload", null)
                        return@setMethodCallHandler
                    }
                    val ok = pinChapterShortcut(
                        shortcutId = shortcutId,
                        bookId = bookId,
                        chapter = chapter,
                        shortLabel = shortLabel,
                        longLabel = longLabel,
                    )
                    result.success(ok)
                }

                "consumeInitialLaunchPassage" -> {
                    val pending = pendingLaunchPassage
                    pendingLaunchPassage = null
                    result.success(pending)
                }

                "shareText" -> {
                    val text = call.argument<String>("text")
                    val subject = call.argument<String>("subject")
                    if (text.isNullOrEmpty()) {
                        result.success(false)
                        return@setMethodCallHandler
                    }
                    val shareIntent = Intent(Intent.ACTION_SEND).apply {
                        type = "text/plain"
                        putExtra(Intent.EXTRA_TEXT, text)
                        if (!subject.isNullOrBlank()) {
                            putExtra(Intent.EXTRA_SUBJECT, subject)
                        }
                    }
                    val chooser = Intent.createChooser(
                        shareIntent,
                        subject ?: "Экспорт заметок и выделений",
                    )
                    startActivity(chooser)
                    result.success(true)
                }

                "saveTextDocument" -> {
                    val fileName = call.argument<String>("fileName") ?: "bible_notes.md"
                    val mimeType = call.argument<String>("mimeType") ?: "text/plain"
                    val content = call.argument<String>("content")
                    if (content == null || pendingSaveResult != null) {
                        result.success(false)
                        return@setMethodCallHandler
                    }
                    pendingSaveContent = content
                    pendingSaveResult = result
                    val createIntent = Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
                        addCategory(Intent.CATEGORY_OPENABLE)
                        type = mimeType
                        putExtra(Intent.EXTRA_TITLE, fileName)
                    }
                    try {
                        @Suppress("DEPRECATION")
                        startActivityForResult(createIntent, REQUEST_CODE_CREATE_DOCUMENT)
                    } catch (_: Exception) {
                        pendingSaveContent = null
                        pendingSaveResult = null
                        result.success(false)
                    }
                }

                else -> result.notImplemented()
            }
        }
    }

    @Suppress("DEPRECATION")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode != REQUEST_CODE_CREATE_DOCUMENT) {
            return
        }
        val callback = pendingSaveResult
        val content = pendingSaveContent
        pendingSaveResult = null
        pendingSaveContent = null
        if (callback == null) {
            return
        }
        val uri = data?.data
        if (resultCode != Activity.RESULT_OK || uri == null || content == null) {
            callback.success(false)
            return
        }
        try {
            contentResolver.openOutputStream(uri)?.use { stream ->
                stream.write(content.toByteArray(StandardCharsets.UTF_8))
                stream.flush()
            } ?: run {
                callback.success(false)
                return
            }
            callback.success(true)
        } catch (_: Exception) {
            callback.success(false)
        }
    }

    private fun pinChapterShortcut(
        shortcutId: String,
        bookId: Int,
        chapter: Int,
        shortLabel: String,
        longLabel: String,
    ): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) {
            return false
        }
        val shortcutManager = getSystemService(ShortcutManager::class.java) ?: return false

        val launchIntent = Intent(this, MainActivity::class.java).apply {
            action = LastPassageWidgetProvider.ACTION_OPEN_PASSAGE
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or
                Intent.FLAG_ACTIVITY_CLEAR_TOP or
                Intent.FLAG_ACTIVITY_SINGLE_TOP
            putExtra(LastPassageWidgetProvider.EXTRA_BOOK_ID, bookId)
            putExtra(LastPassageWidgetProvider.EXTRA_CHAPTER, chapter)
            putExtra(LastPassageWidgetProvider.EXTRA_VERSE, 1)
        }

        val shortcut = ShortcutInfo.Builder(this, shortcutId)
            .setShortLabel(shortLabel)
            .setLongLabel(longLabel)
            .setIcon(Icon.createWithResource(this, R.mipmap.ic_launcher))
            .setIntent(launchIntent)
            .build()

        // Also expose recent favorite chapters via app icon long-press dynamic shortcuts.
        val limit = minOf(MAX_DYNAMIC_SHORTCUTS, shortcutManager.maxShortcutCountPerActivity)
        if (limit > 0) {
            val updatedDynamic = mutableListOf(shortcut)
            for (existing in shortcutManager.dynamicShortcuts) {
                if (existing.id != shortcutId && updatedDynamic.size < limit) {
                    updatedDynamic.add(existing)
                }
            }
            shortcutManager.dynamicShortcuts = updatedDynamic
        }

        if (!shortcutManager.isRequestPinShortcutSupported) {
            return false
        }
        return shortcutManager.requestPinShortcut(shortcut, null)
    }

    private fun extractPassageFromIntent(intent: Intent?): Map<String, Int>? {
        if (intent == null) {
            return null
        }
        val bookId = intent.getIntExtra(LastPassageWidgetProvider.EXTRA_BOOK_ID, -1)
        val chapter = intent.getIntExtra(LastPassageWidgetProvider.EXTRA_CHAPTER, -1)
        val verse = intent.getIntExtra(LastPassageWidgetProvider.EXTRA_VERSE, 1)
        if (bookId !in 1..66 || chapter < 1) {
            return null
        }

        // Consume extras so activity recreation/rotation does not re-open the same passage.
        intent.removeExtra(LastPassageWidgetProvider.EXTRA_BOOK_ID)
        intent.removeExtra(LastPassageWidgetProvider.EXTRA_CHAPTER)
        intent.removeExtra(LastPassageWidgetProvider.EXTRA_VERSE)

        return mapOf(
            "bookId" to bookId,
            "chapter" to chapter,
            "verse" to if (verse >= 1) verse else 1,
        )
    }
}
