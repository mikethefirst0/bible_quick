import 'dart:async';
import 'dart:convert';
import 'dart:isolate';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../data/local_file_exists.dart';
import '../domain/qr_transfer_codec.dart';
import 'app_theme.dart';
import 'epub_import_notifier.dart';
import 'haptics.dart';
import 'tabular_figures.dart';
import 'widgets/expressive_press.dart';

/// Builds the study-data JSON to send.
typedef QrDataBuilder = Future<String> Function();

/// Handles a received study-data JSON and returns a message for the user.
typedef QrDataReceiver = Future<String> Function(String json);

/// Handles a received EPUB file and returns a message for the user.
typedef QrEpubReceiver = Future<String> Function(Uint8List bytes, String name);

/// Hub of the animated QR transfer: send data, send an EPUB, or receive.
class QrTransferScreen extends StatelessWidget {
  /// Creates a [QrTransferScreen].
  const QrTransferScreen({
    this.buildData,
    this.onDataReceived,
    this.onEpubReceived,
    this.allowEpubSending = true,
    super.key,
  });

  /// Builds the study data to send; hides «send data» when `null`.
  final QrDataBuilder? buildData;

  /// Restores received study data; data transfers are refused when `null`.
  final QrDataReceiver? onDataReceived;

  /// Imports or stores a received EPUB; EPUB transfers are refused when `null`.
  final QrEpubReceiver? onEpubReceived;

  /// Whether «send an EPUB file» is offered.
  final bool allowEpubSending;

  Future<void> _sendData(BuildContext context) async {
    try {
      final json = await buildData!();
      if (!context.mounted) return;
      await Navigator.of(context).push<void>(
        MaterialPageRoute<void>(
          builder: (_) => QrSendScreen(
            title: 'Передача записей',
            payload: QrPayload(
              kind: QrPayloadKind.data,
              name: 'bible_quick_backup.json',
              bytes: Uint8List.fromList(utf8.encode(json)),
            ),
          ),
        ),
      );
    } catch (error) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Не удалось подготовить данные: $error')),
      );
    }
  }

  Future<void> _sendEpub(BuildContext context) async {
    try {
      final file = await defaultPickEpubFile();
      if (file == null) return;
      final bytes =
          file.bytes ??
          (file.path == null
              ? null
              : Uint8List.fromList(await readLocalFileBytes(file.path!)));
      if (bytes == null || !context.mounted) return;
      await Navigator.of(context).push<void>(
        MaterialPageRoute<void>(
          builder: (_) => QrSendScreen(
            title: 'Передача EPUB',
            payload: QrPayload(
              kind: QrPayloadKind.epub,
              name: file.name,
              bytes: bytes,
            ),
          ),
        ),
      );
    } catch (error) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Не удалось прочитать файл: $error')),
      );
    }
  }

  Future<void> _receive(BuildContext context) {
    return Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => QrReceiveScreen(
          onDataReceived: onDataReceived,
          onEpubReceived: onEpubReceived,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Перенос через QR-код')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(AppSpacing.lg),
          children: <Widget>[
            Text(
              'Откройте этот экран на обоих устройствах. На первом нажмите '
              '«Отправить», на втором — «Получить» и наведите камеру на '
              'мигающий QR-код. Интернет и Wi‑Fi не нужны.',
              style: theme.textTheme.bodyMedium,
            ),
            const SizedBox(height: 16),
            if (buildData != null) ...<Widget>[
              ExpressivePress(
                pressedScale: ExpressivePress.cardScale,
                child: FilledButton.icon(
                  key: const Key('qr_send_data_button'),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(48, 56),
                  ),
                  onPressed: () => _sendData(context),
                  icon: const Icon(Icons.qr_code_2_rounded),
                  label: const Text('Отправить закладки, заметки и записи'),
                ),
              ),
              const SizedBox(height: 8),
            ],
            if (allowEpubSending) ...<Widget>[
              ExpressivePress(
                pressedScale: ExpressivePress.cardScale,
                child: OutlinedButton.icon(
                  key: const Key('qr_send_epub_button'),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(48, 56),
                  ),
                  onPressed: () => _sendEpub(context),
                  icon: const Icon(Icons.menu_book_rounded),
                  label: const Text('Отправить EPUB-файл'),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'EPUB передаётся долго: книга на 3 МБ — около 10–15 минут.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 8),
            ],
            ExpressivePress(
              pressedScale: ExpressivePress.cardScale,
              child: FilledButton.tonalIcon(
                key: const Key('qr_receive_button'),
                style: FilledButton.styleFrom(minimumSize: const Size(48, 56)),
                onPressed: () => _receive(context),
                icon: const Icon(Icons.qr_code_scanner_rounded),
                label: const Text('Получить'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Shows [payload] as a looping animated QR code.
class QrSendScreen extends StatefulWidget {
  /// Creates a [QrSendScreen].
  const QrSendScreen({required this.title, required this.payload, super.key});

  /// App bar title.
  final String title;

  /// Payload to send.
  final QrPayload payload;

  @override
  State<QrSendScreen> createState() => _QrSendScreenState();
}

class _QrSendScreenState extends State<QrSendScreen> {
  static const List<double> _speeds = <double>[4, 8, 12];
  List<String>? _frames;
  String? _encodeError;
  Timer? _timer;
  int _index = 0;
  int _speed = 1;

  @override
  void initState() {
    super.initState();
    unawaited(WakelockPlus.enable().catchError((_) {}));
    unawaited(_prepareFrames());
  }

  Future<void> _prepareFrames() async {
    try {
      final payload = widget.payload;
      final frames = kIsWeb
          ? encodeQrFrames(payload)
          : await Isolate.run(() => encodeQrFrames(payload));
      if (!mounted) return;
      setState(() => _frames = frames);
      _start();
    } catch (error) {
      if (!mounted) return;
      setState(() => _encodeError = 'Не удалось подготовить QR-код: $error');
    }
  }

  void _start() {
    final frames = _frames;
    if (frames == null || frames.isEmpty) return;
    _timer?.cancel();
    final period = Duration(milliseconds: (1000 / _speeds[_speed]).round());
    _timer = Timer.periodic(period, (_) {
      if (!mounted) return;
      setState(() => _index = (_index + 1) % frames.length);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    unawaited(WakelockPlus.disable().catchError((_) {}));
    super.dispose();
  }

  String _formatDuration(Duration d) {
    if (d.inMinutes < 1) return 'меньше минуты';
    return 'около ${d.inMinutes} мин';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final frames = _frames;
    if (_encodeError != null) {
      return Scaffold(
        appBar: AppBar(title: Text(widget.title)),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.xxl),
            child: Text(_encodeError!, textAlign: TextAlign.center),
          ),
        ),
      );
    }
    if (frames == null) {
      return Scaffold(
        appBar: AppBar(title: Text(widget.title)),
        body: const Center(child: CircularProgressIndicator()),
      );
    }
    final estimate = estimateQrTransferTime(
      frames.length,
      framesPerSecond: _speeds[_speed],
    );
    return Scaffold(
      appBar: AppBar(title: Text(widget.title)),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(AppSpacing.lg),
          children: <Widget>[
            Text(
              widget.payload.name,
              textAlign: TextAlign.center,
              style: theme.textTheme.titleMedium,
            ),
            const SizedBox(height: 12),
            Center(
              child: Container(
                color: AppPalette.white,
                padding: const EdgeInsets.all(AppSpacing.md),
                child: QrImageView(
                  key: const Key('qr_send_frame'),
                  data: frames[_index],
                  errorCorrectionLevel: QrErrorCorrectLevel.L,
                  size: 320,
                  gapless: true,
                  backgroundColor: AppPalette.white,
                ),
              ),
            ),
            const SizedBox(height: 12),
            Text(
              'Кадр ${_index + 1} из ${frames.length} • '
              '${_formatDuration(estimate)}',
              key: const Key('qr_send_status'),
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.withTabularFigures,
            ),
            const SizedBox(height: 12),
            HapticPress(
              child: SegmentedButton<int>(
                key: const Key('qr_speed_selector'),
                segments: const <ButtonSegment<int>>[
                  ButtonSegment<int>(value: 0, label: Text('Медленно')),
                  ButtonSegment<int>(value: 1, label: Text('Обычно')),
                  ButtonSegment<int>(value: 2, label: Text('Быстро')),
                ],
                selected: <int>{_speed},
                onSelectionChanged: (s) {
                  setState(() => _speed = s.first);
                  _start();
                },
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Если приём идёт плохо, выберите «Медленно» и прибавьте '
              'яркость экрана. Код показывается по кругу, пропущенные '
              'кадры поймаются на следующем проходе.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Scans an animated QR code and hands the rebuilt payload to the callbacks.
class QrReceiveScreen extends StatefulWidget {
  /// Creates a [QrReceiveScreen].
  const QrReceiveScreen({this.onDataReceived, this.onEpubReceived, super.key});

  /// Restores received study data.
  final QrDataReceiver? onDataReceived;

  /// Handles a received EPUB.
  final QrEpubReceiver? onEpubReceived;

  @override
  State<QrReceiveScreen> createState() => _QrReceiveScreenState();
}

class _QrReceiveScreenState extends State<QrReceiveScreen> {
  final QrFrameDecoder _decoder = QrFrameDecoder();
  final MobileScannerController _controller = MobileScannerController(
    formats: const <BarcodeFormat>[BarcodeFormat.qrCode],
  );
  bool _finishing = false;
  String? _message;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    unawaited(WakelockPlus.enable().catchError((_) {}));
  }

  @override
  void dispose() {
    unawaited(_controller.dispose());
    unawaited(WakelockPlus.disable().catchError((_) {}));
    super.dispose();
  }

  void _onDetect(BarcodeCapture capture) {
    if (_finishing) return;
    var changed = false;
    for (final code in capture.barcodes) {
      final raw = code.rawValue;
      if (raw != null && _decoder.add(raw)) changed = true;
    }
    if (!changed) return;
    setState(() {});
    if (_decoder.isComplete) unawaited(_finish());
  }

  Future<void> _finish() async {
    _finishing = true;
    unawaited(_controller.stop());
    String message;
    var failed = false;
    try {
      final decoder = _decoder;
      final payload = kIsWeb
          ? decoder.build()
          : await Isolate.run(decoder.build);
      switch (payload.kind) {
        case QrPayloadKind.data:
          final cb = widget.onDataReceived;
          if (cb == null) {
            throw const FormatException(
              'Записи принимаются на экране «Закладки и заметки»',
            );
          }
          message = await cb(utf8.decode(payload.bytes));
        case QrPayloadKind.epub:
          final cb = widget.onEpubReceived;
          if (cb == null) {
            throw const FormatException(
              'EPUB принимается на экране импорта книги',
            );
          }
          message = await cb(payload.bytes, payload.name);
      }
    } catch (error) {
      failed = true;
      message = error is FormatException
          ? error.message
          : 'Не удалось принять данные: $error';
    }
    if (!mounted) return;
    setState(() {
      _message = message;
      _failed = failed;
    });
  }

  void _retry() {
    _decoder.reset();
    setState(() {
      _finishing = false;
      _message = null;
      _failed = false;
    });
    unawaited(_controller.start());
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final progress = _decoder.progress;
    final kindLabel = switch (progress.kind) {
      QrPayloadKind.data => 'Записи',
      QrPayloadKind.epub => 'EPUB: ${progress.name ?? ''}',
      null => null,
    };
    return Scaffold(
      appBar: AppBar(title: const Text('Приём через QR-код')),
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Expanded(
              child: _message == null
                  ? ClipRRect(
                      child: MobileScanner(
                        key: const Key('qr_scanner'),
                        controller: _controller,
                        onDetect: _onDetect,
                        errorBuilder: (context, error) => Center(
                          child: Padding(
                            padding: const EdgeInsets.all(AppSpacing.xxl),
                            child: Text(
                              'Нет доступа к камере. Разрешите его в '
                              'настройках телефона.',
                              textAlign: TextAlign.center,
                              style: theme.textTheme.bodyLarge,
                            ),
                          ),
                        ),
                      ),
                    )
                  : Center(
                      child: Padding(
                        padding: const EdgeInsets.all(AppSpacing.xxl),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            Icon(
                              _failed
                                  ? Icons.error_outline_rounded
                                  : Icons.check_circle_outline_rounded,
                              size: 56,
                              color: _failed
                                  ? theme.colorScheme.error
                                  : theme.colorScheme.onSurfaceVariant,
                            ),
                            const SizedBox(height: 12),
                            Text(
                              _message!,
                              key: const Key('qr_receive_result'),
                              textAlign: TextAlign.center,
                              style: theme.textTheme.titleMedium,
                            ),
                            const SizedBox(height: 16),
                            if (_failed)
                              ExpressivePress(
                                pressedScale: ExpressivePress.cardScale,
                                child: FilledButton.icon(
                                  style: FilledButton.styleFrom(
                                    minimumSize: const Size(48, 48),
                                  ),
                                  onPressed: _retry,
                                  icon: const Icon(Icons.refresh_rounded),
                                  label: const Text('Повторить'),
                                ),
                              )
                            else
                              ExpressivePress(
                                pressedScale: ExpressivePress.cardScale,
                                child: FilledButton(
                                  style: FilledButton.styleFrom(
                                    minimumSize: const Size(48, 48),
                                  ),
                                  onPressed: () => Navigator.of(context).pop(),
                                  child: const Text('Готово'),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
            ),
            Padding(
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  LinearProgressIndicator(
                    key: const Key('qr_receive_progress'),
                    value: progress.total == 0 ? null : progress.fraction,
                    minHeight: 8,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    progress.total == 0
                        ? 'Наведите камеру на QR-код на другом устройстве'
                        : '${kindLabel ?? 'Приём'} • '
                              '${progress.received} из ${progress.total} '
                              '(${(progress.fraction * 100).floor()}%)',
                    key: const Key('qr_receive_status'),
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyMedium?.withTabularFigures,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
