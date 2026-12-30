import 'package:bib_go/domain/app_update.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Map<String, Object?> release({
    String tag = 'v1.6.0',
    bool prerelease = false,
    List<String> apks = const <String>[
      'bible_quick-1.6.0-arm64-v8a.apk',
      'bible_quick-1.6.0-armeabi-v7a.apk',
      'bible_quick-1.6.0-x86_64.apk',
      'bible_quick-1.6.0-universal.apk',
    ],
  }) => <String, Object?>{
    'tag_name': tag,
    'prerelease': prerelease,
    'draft': false,
    'body': 'Что нового',
    'assets': <Object?>[
      for (final name in apks)
        <String, Object?>{
          'name': name,
          'browser_download_url': 'https://example.com/$name',
          'size': 1024,
        },
    ],
  };

  test('compareVersions handles numeric parts, v prefix and build', () {
    expect(compareVersions('1.10.0', '1.9.3'), greaterThan(0));
    expect(compareVersions('v1.5.0', '1.5.0+12'), 0);
    expect(compareVersions('1.5', '1.5.1'), lessThan(0));
    expect(compareVersions('2.0.0', '1.99.99'), greaterThan(0));
  });

  test('newer release picks the APK for the device ABI', () {
    final r = parseNewerRelease(
      release(),
      currentVersion: '1.5.0',
      deviceAbis: const <String>['arm64-v8a', 'armeabi-v7a'],
    );
    expect(r, isNotNull);
    expect(r!.version, '1.6.0');
    expect(r.apkName, 'bible_quick-1.6.0-arm64-v8a.apk');
    expect(r.notes, 'Что нового');
  });

  test('falls back to the universal APK for an unknown ABI', () {
    final r = parseNewerRelease(
      release(),
      currentVersion: '1.5.0',
      deviceAbis: const <String>['riscv64'],
    );
    expect(r!.apkName, contains('universal'));
  });

  test('same, older, prerelease or APK-less releases are ignored', () {
    const abis = <String>['arm64-v8a'];
    expect(
      parseNewerRelease(release(), currentVersion: '1.6.0', deviceAbis: abis),
      isNull,
    );
    expect(
      parseNewerRelease(release(), currentVersion: '1.7.0', deviceAbis: abis),
      isNull,
    );
    expect(
      parseNewerRelease(
        release(prerelease: true),
        currentVersion: '1.5.0',
        deviceAbis: abis,
      ),
      isNull,
    );
    expect(
      parseNewerRelease(
        release(apks: const <String>[]),
        currentVersion: '1.5.0',
        deviceAbis: abis,
      ),
      isNull,
    );
  });

  test('parseSha256Digest parses valid GitHub asset digest and rejects bad', () {
    final hex = 'A' * 64;
    expect(parseSha256Digest('sha256:$hex'), 'a' * 64);
    expect(parseSha256Digest('md5:$hex'), isNull);
    expect(parseSha256Digest('sha256:short'), isNull);
    expect(parseSha256Digest(null), isNull);

    final json = release();
    final assets = (json['assets']! as List<Object?>)
        .cast<Map<String, Object?>>();
    assets.first['digest'] = 'sha256:$hex';
    final r = parseNewerRelease(
      json,
      currentVersion: '1.5.0',
      deviceAbis: const <String>['arm64-v8a'],
    );
    expect(r?.apkSha256, 'a' * 64);
  });
}
