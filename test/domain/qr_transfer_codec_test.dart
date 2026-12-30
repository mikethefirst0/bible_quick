import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:bib_go/domain/qr_transfer_codec.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Uint8List randomBytes(int n, int seed) {
    final r = Random(seed);
    return Uint8List.fromList(List<int>.generate(n, (_) => r.nextInt(256)));
  }

  test('data payload round-trips through shuffled, duplicated frames', () {
    final json = jsonEncode(<String, Object>{
      'version': 1,
      'records': List<String>.generate(200, (i) => 'Запись $i Матфея 6:33'),
    });
    final payload = QrPayload(
      kind: QrPayloadKind.data,
      name: 'backup.json',
      bytes: Uint8List.fromList(utf8.encode(json)),
    );
    final frames = encodeQrFrames(payload, sessionId: 'abc123');
    expect(frames.first, startsWith('BQ1|abc123|0|'));
    for (final f in frames) {
      expect(f.length, lessThan(900), reason: 'frames stay scannable');
    }

    final shuffled = <String>[...frames, ...frames.take(3)]..shuffle(Random(1));
    final decoder = QrFrameDecoder();
    for (final f in shuffled) {
      decoder.add(f);
    }
    expect(decoder.isComplete, isTrue);
    final out = decoder.build();
    expect(out.kind, QrPayloadKind.data);
    expect(out.name, 'backup.json');
    expect(utf8.decode(out.bytes), json);
  });

  test('epub payload round-trips with a unicode file name', () {
    final bytes = randomBytes(5000, 7);
    final frames = encodeQrFrames(
      QrPayload(
        kind: QrPayloadKind.epub,
        name: 'Чув.Библия.epub',
        bytes: bytes,
      ),
      chunkSize: 600,
    );
    expect(frames, hasLength(1 + 9));
    final decoder = QrFrameDecoder();
    for (final f in frames.reversed) {
      decoder.add(f);
    }
    expect(decoder.progress.fraction, 1);
    final out = decoder.build();
    expect(out.kind, QrPayloadKind.epub);
    expect(out.name, 'Чув.Библия.epub');
    expect(out.bytes, bytes);
  });

  test('frames of another transfer and foreign codes are ignored', () {
    final a = encodeQrFrames(
      QrPayload(
        kind: QrPayloadKind.epub,
        name: 'a',
        bytes: randomBytes(1500, 1),
      ),
      sessionId: 'aaaaaa',
    );
    final b = encodeQrFrames(
      QrPayload(
        kind: QrPayloadKind.epub,
        name: 'b',
        bytes: randomBytes(1500, 2),
      ),
      sessionId: 'bbbbbb',
    );
    final decoder = QrFrameDecoder();
    expect(decoder.add('https://example.com'), isFalse);
    expect(decoder.add(a[1]), isTrue);
    expect(decoder.add(b[1]), isFalse);
    for (final f in a) {
      decoder.add(f);
    }
    expect(decoder.build().name, 'a');
  });

  test('corrupted chunk is detected by the checksum', () {
    final frames = encodeQrFrames(
      QrPayload(
        kind: QrPayloadKind.epub,
        name: 'x',
        bytes: randomBytes(1300, 3),
      ),
      sessionId: 'cccccc',
    );
    final parts = frames[2].split('|');
    final chunk = base64.decode(parts[4]);
    chunk[0] = chunk[0] ^ 0xFF;
    parts[4] = base64.encode(chunk);
    frames[2] = parts.join('|');

    final decoder = QrFrameDecoder();
    for (final f in frames) {
      decoder.add(f);
    }
    expect(decoder.isComplete, isTrue);
    expect(decoder.build, throwsFormatException);
  });

  test('transfer time estimate grows with frame count', () {
    expect(estimateQrTransferTime(16, framesPerSecond: 8).inSeconds, 4);
    expect(
      estimateQrTransferTime(5000).inMinutes,
      greaterThan(estimateQrTransferTime(500).inMinutes),
    );
  });

  test('rejects negative index, excessive total, unknown kind, bad meta', () {
    final decoder = QrFrameDecoder();
    expect(decoder.add('BQ1|aaa|-1|2|AAAA'), isFalse);
    expect(decoder.add('BQ1|aaa|0|${qrMaxFrames + 1}|D|1|0|YQ=='), isFalse);
    expect(decoder.add('BQ1|aaa|0|1|X|1|0|YQ=='), isFalse);
    expect(decoder.add('BQ1|aaa|0|1|D|-5|0|YQ=='), isFalse);
    expect(decoder.add('BQ1|aaa|0|1|D|1|nothex|YQ=='), isFalse);
    expect(decoder.isComplete, isFalse);
  });

  test('rejects mismatched total and stray session after metadata', () {
    final frames = encodeQrFrames(
      QrPayload(
        kind: QrPayloadKind.epub,
        name: 'a',
        bytes: randomBytes(1300, 11),
      ),
      sessionId: 'abc123',
    );
    final decoder = QrFrameDecoder();
    expect(decoder.add(frames[0]), isTrue);
    // Stray code from another session must not wipe received metadata.
    expect(decoder.add('BQ1|other1|0|1|D|1|0|Yg=='), isFalse);
    // Same session with mismatched total is rejected.
    final badChunk = frames[1].replaceFirst('|3|', '|4|');
    expect(decoder.add(badChunk), isFalse);
    for (final f in frames.skip(1)) {
      expect(decoder.add(f), isTrue);
    }
    expect(decoder.build().name, 'a');
  });

  test('rejects trailing pipe fields in chunk frames', () {
    final frames = encodeQrFrames(
      QrPayload(
        kind: QrPayloadKind.epub,
        name: 'a',
        bytes: randomBytes(100, 12),
      ),
      sessionId: 'def456',
    );
    final decoder = QrFrameDecoder();
    expect(decoder.add('${frames[1]}|extra'), isFalse);
  });
}
