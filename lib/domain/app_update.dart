/// A release published on GitHub that may update the app.
class AppRelease {
  /// Creates a release description.
  const AppRelease({
    required this.version,
    required this.tag,
    required this.notes,
    required this.apkUrl,
    required this.apkName,
    required this.apkSize,
    this.apkSha256,
  });

  /// Semantic version from the tag, e.g. `1.6.0`.
  final String version;

  /// Git tag, e.g. `v1.6.0`.
  final String tag;

  /// Release notes (Markdown).
  final String notes;

  /// Download URL of the APK chosen for this device.
  final String apkUrl;

  /// APK file name.
  final String apkName;

  /// APK size in bytes (0 when unknown).
  final int apkSize;

  /// Optional expected lowercase SHA-256 hex digest from GitHub (`sha256:...`).
  final String? apkSha256;
}

final RegExp _sha256DigestPattern = RegExp(
  r'^sha256:([0-9a-fA-F]{64})$',
);

/// Extracts a lowercase 64-char SHA-256 hex digest from a GitHub asset
/// `digest` field (format `"sha256:<hex>"`), or returns `null`.
String? parseSha256Digest(Object? raw) {
  if (raw is! String) return null;
  final match = _sha256DigestPattern.firstMatch(raw.trim());
  return match?.group(1)?.toLowerCase();
}

/// Compares dotted versions (`1.10.0` > `1.9.3`); a leading `v` and any
/// `+build` / `-suffix` part are ignored. Returns <0, 0 or >0.
int compareVersions(String a, String b) {
  List<int> parts(String v) {
    final core = v
        .trim()
        .replaceFirst(RegExp('^[vV]'), '')
        .split(RegExp(r'[+\-]'))[0];
    return core
        .split('.')
        .map((p) => int.tryParse(p) ?? 0)
        .toList(growable: false);
  }

  final pa = parts(a);
  final pb = parts(b);
  for (var i = 0; i < 3; i++) {
    final x = i < pa.length ? pa[i] : 0;
    final y = i < pb.length ? pb[i] : 0;
    if (x != y) return x.compareTo(y);
  }
  return 0;
}

/// Picks the APK for the first of [deviceAbis] that has a per-ABI asset,
/// falling back to the universal APK. [assets] are GitHub release assets
/// (`name`, `browser_download_url`, `size`).
Map<String, Object?>? pickApkAsset(
  List<Map<String, Object?>> assets,
  List<String> deviceAbis,
) {
  final apks = assets
      .where((a) => (a['name'] as String? ?? '').toLowerCase().endsWith('.apk'))
      .toList();
  for (final abi in deviceAbis) {
    for (final a in apks) {
      if ((a['name'] as String).contains('-$abi')) return a;
    }
  }
  for (final a in apks) {
    if ((a['name'] as String).contains('universal')) return a;
  }
  return apks.isEmpty ? null : apks.first;
}

/// Parses a GitHub `releases/latest` response and returns the release when
/// it is newer than [currentVersion] and has an APK for [deviceAbis].
AppRelease? parseNewerRelease(
  Map<String, Object?> json, {
  required String currentVersion,
  required List<String> deviceAbis,
}) {
  if (json['draft'] == true || json['prerelease'] == true) return null;
  final tag = json['tag_name'] as String? ?? '';
  final version = tag.replaceFirst(RegExp('^[vV]'), '');
  if (version.isEmpty || compareVersions(version, currentVersion) <= 0) {
    return null;
  }
  final assets = <Map<String, Object?>>[
    for (final a in (json['assets'] as List<Object?>? ?? const <Object?>[]))
      if (a is Map) a.cast<String, Object?>(),
  ];
  final apk = pickApkAsset(assets, deviceAbis);
  final url = apk?['browser_download_url'] as String?;
  if (apk == null || url == null) return null;
  return AppRelease(
    version: version,
    tag: tag,
    notes: (json['body'] as String? ?? '').trim(),
    apkUrl: url,
    apkName: apk['name'] as String,
    apkSize: (apk['size'] as num?)?.toInt() ?? 0,
    apkSha256: parseSha256Digest(apk['digest']),
  );
}
