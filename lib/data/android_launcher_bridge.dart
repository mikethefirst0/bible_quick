import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../domain/models/book.dart';
import '../domain/models/launch_passage.dart';
import 'web_export_helper.dart';

/// Optional desktop save-file callback used by tests without opening OS dialogs.
typedef DesktopFileSaver = Future<bool> Function({
  required String fileName,
  required String mimeType,
  required String content,
});

/// Platform channel bridge for Android widgets, shortcuts, share sheets,
/// and cross-platform document export (Android SAF, Web Blob, Desktop dialog).
class AndroidLauncherBridge {
  /// Creates an [AndroidLauncherBridge].
  AndroidLauncherBridge({MethodChannel? channel, this.desktopFileSaver})
    : _channel = channel ?? const MethodChannel(channelName);

  /// Method channel identifier shared with Android `MainActivity.kt`.
  static const String channelName = 'com.example.bible_quick/android_launcher';

  final MethodChannel _channel;

  /// Optional desktop file-saver override used in tests.
  final DesktopFileSaver? desktopFileSaver;

  /// Updates the Android home screen widget to show the latest opened passage.
  Future<void> updateLastPassageWidget({
    required Book book,
    required int chapter,
    required int verse,
  }) async {
    try {
      await _channel.invokeMethod<void>(
        'updateLastPassageWidget',
        <String, Object>{
          'bookId': book.id,
          'chapter': chapter,
          'verse': verse,
          'referenceLabel': LaunchPassage.formatWidgetReference(
            book,
            chapter,
            verse,
          ),
          'bookName': book.name,
        },
      );
    } on MissingPluginException {
      // Ignored on desktop/test bindings without Android native implementation.
    } on PlatformException {
      // Non-fatal: widget sync failures must not interrupt reading.
    }
  }

  /// Requests pinning a home screen shortcut for [book] chapter [chapter].
  ///
  /// Returns `true` if the launcher accepted the pin request, or `false` when
  /// pinned shortcuts are unsupported or unavailable.
  Future<bool> pinChapterShortcut({
    required Book book,
    required int chapter,
  }) async {
    try {
      final result = await _channel.invokeMethod<bool>(
        'pinChapterShortcut',
        <String, Object>{
          'shortcutId': LaunchPassage.chapterShortcutId(book.id, chapter),
          'bookId': book.id,
          'chapter': chapter,
          'shortLabel': LaunchPassage.formatChapterShortcutShortLabel(
            book,
            chapter,
          ),
          'longLabel': LaunchPassage.formatChapterShortcutLongLabel(
            book,
            chapter,
          ),
        },
      );
      return result ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  /// Returns and clears any passage target delivered via the launching Android
  /// `Intent` (from the home widget or a chapter shortcut), or `null`.
  Future<LaunchPassage?> consumeInitialLaunchPassage() async {
    try {
      final raw = await _channel.invokeMethod<Object?>(
        'consumeInitialLaunchPassage',
      );
      if (raw is Map<Object?, Object?>) {
        return LaunchPassage.tryFromMap(raw);
      }
      return null;
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }

  /// Registers a listener for warm-start Intent launches (`onNewIntent`).
  void setOnExternalPassageOpened(
    void Function(LaunchPassage passage)? handler,
  ) {
    if (handler == null) {
      _channel.setMethodCallHandler(null);
      return;
    }
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'onOpenPassageFromIntent' &&
          call.arguments is Map<Object?, Object?>) {
        final passage = LaunchPassage.tryFromMap(
          call.arguments! as Map<Object?, Object?>,
        );
        if (passage != null) {
          handler(passage);
        }
      }
      return null;
    });
  }

  /// Shares [text] via Android's native share sheet (`ACTION_SEND`).
  ///
  /// Returns `true` if the share chooser was opened, or `false` if unsupported.
  Future<bool> shareText({required String text, String? subject}) async {
    try {
      final result = await _channel.invokeMethod<bool>(
        'shareText',
        <String, Object?>{
          'text': text,
          if (subject != null && subject.trim().isNotEmpty) 'subject': subject,
        },
      );
      return result ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  /// Saves [content] to a user-chosen file via Android SAF (`ACTION_CREATE_DOCUMENT`),
  /// triggers a browser download on Web, or opens a desktop save dialog on Windows/macOS/Linux.
  ///
  /// Returns `true` if written successfully, or `false` if cancelled/unsupported.
  Future<bool> saveTextDocument({
    required String fileName,
    required String mimeType,
    required String content,
  }) async {
    if (kIsWeb) {
      return downloadTextFileOnWeb(
        fileName: fileName,
        mimeType: mimeType,
        content: content,
      );
    }
    if (defaultTargetPlatform == TargetPlatform.windows ||
        defaultTargetPlatform == TargetPlatform.linux ||
        defaultTargetPlatform == TargetPlatform.macOS) {
      if (desktopFileSaver != null) {
        return desktopFileSaver!(
          fileName: fileName,
          mimeType: mimeType,
          content: content,
        );
      }
      final savedUri = await FilePicker.saveFile(
        fileName: fileName,
        bytes: Uint8List.fromList(utf8.encode(content)),
        mimeType: mimeType,
        dialogTitle: 'Сохранить экспорт',
      );
      return savedUri != null;
    }
    try {
      final result = await _channel.invokeMethod<bool>(
        'saveTextDocument',
        <String, Object>{
          'fileName': fileName,
          'mimeType': mimeType,
          'content': content,
        },
      );
      return result ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  /// Clears any registered incoming method call handler.
  void dispose() {
    setOnExternalPassageOpened(null);
  }
}
