---
name: flutter-bible-app
description: Builds and verifies features of the Bible quick-input Flutter app (input controller, EPUB importer, SQLite repository, reader screen). Use for any code change in this repository. Don't use for general Flutter questions unrelated to this project.
---

# Procedure
1. Read docs/SPEC.md and, for importer work, docs/EPUB_SPEC.md.
2. Put pure logic in lib/domain (no Flutter imports) and cover it with unit tests first.
3. Implement UI only after the logic tests pass.
4. Verify: `dart analyze`, `flutter test`, `flutter build apk --debug`. Report the real output.
5. If the importer validation fails (not 66 books, chapter counts differ from assets/books.csv), stop and report; do not loosen the validation.

# Decision points
- Code prefix is ambiguous: do not auto-advance, require explicit confirmation key.
- A verse is missing in the EPUB: log it in the import report, do not invent text.