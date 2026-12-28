# Project rules
- Flutter/Dart Android app. Read docs/SPEC.md and docs/EPUB_SPEC.md before coding.
- Do not invent EPUB structure. If something is not in docs/EPUB_SPEC.md, ask me.
- Never put the EPUB or parsed Bible text into assets or git. The user imports the EPUB at first launch.
- Heavy parsing only in Isolate.run. Storage: sqflite. State: ValueNotifier/ChangeNotifier only.
- Do not add dependencies without explaining why. Pin versions in pubspec.yaml.
- After every change run dart analyze and flutter test, and show the output.
- Never claim the build works without flutter build apk --debug.
- Work in small steps, one stage per task. Wait for my approval before the next stage.
- Releases: notes in Russian first, then English. README starts with the Download table (latest-release links per platform). Phones get arm64 only; universal APK only on GitHub. Autopilot releases automatically via tools/release.ps1.
