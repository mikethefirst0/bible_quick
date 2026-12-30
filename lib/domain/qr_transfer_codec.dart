import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';

/// What an animated QR transfer carries.
enum QrPayloadKind {
  /// Study data backup (bookmarks, notes, highlights, records) as JSON.
  data,

  /// An EPUB file.
  epub,
}

/// A complete payload sent or received through animated QR codes.
class QrPayload {
  /// Creates a payload.
  const QrPayload({
    required this.kind,
    required this.name,
    required this.bytes,
  });

  /// Payload kind.
  final QrPayloadKind kind;

  /// File name shown to the receiver (e.g. `bible.epub`).
  final String name;

  /// Raw payload bytes.
  final Uint8List bytes;
}

/// Protocol prefix and version of every frame.
const String qrFramePrefix = 'BQ1';

/// Default bytes of payload per QR frame. Keeps frames around 850 characters,
/// which phone cameras read reliably from another phone's screen.
const int qrDefaultChunkSize = 600;

/// Maximum number of chunks accepted in a single QR transfer (~12 MB at the
/// default chunk size), preventing unbounded memory use from malformed codes.
const int qrMaxFrames = 20000;

/// Maximum uncompressed size allowed for a received JSON data backup (32 MB).
const int qrMaxDecompressedBytes = 32 * 1024 * 1024;

/// Splits [payload] into the text of QR frames.
///
/// Frame 0 carries metadata, frames 1..N carry base64 chunks. Data payloads
/// are gzip-compressed first; EPUB files are already compressed. Every frame
/// repeats the session id so the receiver ignores codes from other transfers.
List<String> encodeQrFrames(
  QrPayload payload, {
  int chunkSize = qrDefaultChunkSize,
  String? sessionId,
}) {
  final packed = payload.kind == QrPayloadKind.data
      ? Uint8List.fromList(const GZipEncoder().encode(payload.bytes))
      : payload.bytes;
  final total = packed.isEmpty
      ? 1
      : (packed.length + chunkSize - 1) ~/ chunkSize;
  final sid = sessionId ?? _sessionId(packed);
  final kind = payload.kind == QrPayloadKind.data ? 'D' : 'E';
  final crc = getCrc32(packed).toRadixString(16);
  final name = base64Url.encode(utf8.encode(payload.name));
  final frames = <String>[
    '$qrFramePrefix|$sid|0|$total|$kind|${packed.length}|$crc|$name',
  ];
  for (var i = 0; i < total; i++) {
    final start = i * chunkSize;
    final end = (start + chunkSize).clamp(0, packed.length);
    frames.add(
      '$qrFramePrefix|$sid|${i + 1}|$total|'
      '${base64.encode(packed.sublist(start, end))}',
    );
  }
  return frames;
}

String _sessionId(Uint8List packed) {
  final seed = getCrc32(packed) ^ DateTime.now().microsecondsSinceEpoch;
  return (seed & 0xFFFFFF).toRadixString(16).padLeft(6, '0');
}

/// Progress of [QrFrameDecoder].
class QrReceiveProgress {
  /// Creates a progress snapshot.
  const QrReceiveProgress({
    required this.received,
    required this.total,
    this.kind,
    this.name,
  });

  /// Chunks received so far.
  final int received;

  /// Total chunks, or 0 while unknown.
  final int total;

  /// Payload kind once metadata is known.
  final QrPayloadKind? kind;

  /// File name once metadata is known.
  final String? name;

  /// Fraction 0..1.
  double get fraction => total == 0 ? 0 : received / total;
}

/// Collects scanned frames in any order and rebuilds the payload.
class QrFrameDecoder {
  String? _sid;
  int _total = 0;
  QrPayloadKind? _kind;
  String? _name;
  int? _size;
  int? _crc;
  final Map<int, Uint8List> _chunks = <int, Uint8List>{};

  /// Current progress.
  QrReceiveProgress get progress => QrReceiveProgress(
    received: _chunks.length,
    total: _total,
    kind: _kind,
    name: _name,
  );

  /// Whether metadata and all chunks are present.
  bool get isComplete =>
      _kind != null && _total > 0 && _chunks.length == _total;

  /// Adds the text of one scanned QR code. Returns `true` when it was a new,
  /// valid frame of the current transfer. Codes of another session restart
  /// collection only before any chunk of the current one was stored.
  bool add(String raw) {
    final parts = raw.split('|');
    if (parts.length < 5 || parts[0] != qrFramePrefix) return false;
    final sid = parts[1];
    final index = int.tryParse(parts[2]);
    final total = int.tryParse(parts[3]);
    if (index == null ||
        total == null ||
        index < 0 ||
        total <= 0 ||
        total > qrMaxFrames ||
        index > total) {
      return false;
    }
    if (_sid != sid) {
      if (_sid != null && (_chunks.isNotEmpty || _kind != null)) return false;
      reset();
      _sid = sid;
    }
    if (_total != 0 && total != _total) return false;
    if (index == 0) {
      if (parts.length != 8 || _kind != null) return false;
      final kindToken = parts[4];
      if (kindToken != 'D' && kindToken != 'E') return false;
      final size = int.tryParse(parts[5]);
      final crc = int.tryParse(parts[6], radix: 16);
      if (size == null || size < 0 || crc == null) return false;
      _total = total;
      _kind = kindToken == 'D' ? QrPayloadKind.data : QrPayloadKind.epub;
      _size = size;
      _crc = crc;
      try {
        _name = utf8.decode(base64Url.decode(parts[7]));
      } catch (_) {
        _name = 'file';
      }
      return true;
    }
    if (parts.length != 5 || _chunks.containsKey(index)) return false;
    try {
      _chunks[index] = base64.decode(parts[4]);
      _total = total;
    } on FormatException {
      return false;
    }
    return true;
  }

  /// Rebuilds the payload once [isComplete]. Throws [FormatException] when the
  /// metadata, checksum, size, or gzip payload is invalid.
  QrPayload build() {
    if (!isComplete) {
      throw StateError('Transfer is not complete');
    }
    final expectedSize = _size;
    final expectedCrc = _crc;
    if (expectedSize == null || expectedCrc == null) {
      throw const FormatException('Данные повреждены, повторите передачу');
    }
    final builder = BytesBuilder(copy: false);
    for (var i = 1; i <= _total; i++) {
      builder.add(_chunks[i]!);
    }
    final packed = builder.takeBytes();
    if (packed.length != expectedSize || getCrc32(packed) != expectedCrc) {
      throw const FormatException('Данные повреждены, повторите передачу');
    }
    final Uint8List bytes;
    if (_kind == QrPayloadKind.data) {
      try {
        final decoded = const GZipDecoder().decodeBytes(packed);
        if (decoded.length > qrMaxDecompressedBytes) {
          throw const FormatException('Размер данных превышает лимит');
        }
        bytes = Uint8List.fromList(decoded);
      } on FormatException {
        rethrow;
      } catch (_) {
        throw const FormatException('Не удалось распаковать данные');
      }
    } else {
      bytes = packed;
    }
    return QrPayload(kind: _kind!, name: _name ?? 'file', bytes: bytes);
  }

  /// Forgets everything collected.
  void reset() {
    _sid = null;
    _total = 0;
    _kind = null;
    _name = null;
    _size = null;
    _crc = null;
    _chunks.clear();
  }
}

/// Rough transfer time for [frameCount] frames shown at [framesPerSecond],
/// assuming each frame has to be shown about twice to be caught.
Duration estimateQrTransferTime(int frameCount, {double framesPerSecond = 8}) {
  final seconds = (frameCount * 2 / framesPerSecond).ceil();
  return Duration(seconds: seconds);
}
