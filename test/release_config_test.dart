import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Guards the release configuration (plans/003): the README links and the
/// in-app updater follow "latest", which may only move to a complete release.
void main() {
  String read(String path) => File(path).readAsStringSync();

  const workflows = [
    '.github/workflows/android.yml',
    '.github/workflows/windows_release.yml',
  ];

  final linked = RegExp(r'releases/latest/download/([^)\s]+)')
      .allMatches(read('README.md'))
      .map((m) => m.group(1)!)
      .toSet();

  test('every README download file is required before promotion', () {
    expect(linked, isNotEmpty);
    for (final path in workflows) {
      // The list of required files is the only line naming all of them.
      final required = read(path)
          .split('\n')
          .where((l) => l.contains('for f in ') || l.contains(r'$required = '))
          .single;
      final names = RegExp(r'(?:bible_quick|bib_go)-[\w.-]+\.(?:apk|exe|zip)')
          .allMatches(required)
          .map((m) => m.group(0)!)
          .toSet();
      expect(names, linked, reason: path);
    }
  });

  test('releases are never created as latest', () {
    for (final path in [...workflows, 'tools/release.ps1']) {
      final creates = read(
        path,
      ).split('\n').where((l) => l.contains('gh release create')).toList();
      expect(creates, isNotEmpty, reason: path);
      for (final line in creates) {
        expect(line, contains('--latest=false'), reason: path);
      }
    }
  });
}
