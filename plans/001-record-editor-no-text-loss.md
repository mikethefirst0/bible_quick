# Plan 001: The record editor never loses the user's text

> **Executor instructions**: Follow this plan step by step. Run every
> verification command and confirm the expected result before moving on. If a
> STOP condition occurs, stop and report in `memory.md`; do not improvise.
> When done, update the status row for this plan in `plans/README.md`.
>
> **Drift check (run first)**: `git diff --stat 155d568..HEAD -- lib/ui/widgets/bible_record_editor.dart lib/ui/widgets/bible_record_dialog.dart`
> If either file changed, compare the excerpts below with the live code; on a
> mismatch, treat it as a STOP condition.

## Status

- **Priority**: P1
- **Effort**: S
- **Risk**: LOW
- **Depends on**: none
- **Category**: bug
- **Planned at**: commit `155d568`, 2026-12-30

## Why this matters

Two paths silently destroy text in the user's notebook.

1. The body field has `maxLength: 5000`. Automatic verse insertion and "add
   verses to a record" write text from code, which bypasses that limit. Once a
   record is over 5000 characters, Flutter's length formatter runs on the next
   keystroke and truncates the whole text to 5000, so the end of the record
   disappears and the autosave then stores the shortened version.
2. If saving fails and the user leaves the editor, it closes anyway and the
   unsaved text is gone, with no warning.

## Current state

- `lib/ui/widgets/bible_record_editor.dart`: inline autosaving editor.
- `lib/ui/widgets/bible_record_dialog.dart`: dialog editor used by "add verses
  to a new record"; it can be opened with a long `initialText`.
- `lib/ui/bookmarks_screen.dart`: host; its `_closeRecordEditor` removes the
  editor from the tree. Read only.

`bible_record_editor.dart:794-805`:

```dart
child: TextField(
  key: const Key('bible_record_input'),
  controller: _body,
  focusNode: _bodyFocus,
  expands: true,
  minLines: null,
  maxLines: null,
  maxLength: 5000,
```

`bible_record_editor.dart`, the insertion in `_expandReferenceEndingAt`
(writes to the controller directly, so no formatter runs):

```dart
_body.value = TextEditingValue(text: updated, selection: selection);
```

`bible_record_editor.dart`, `_saveNow` failure branch and `_close`:

```dart
} catch (_) {
  if (!_disposed) AppHaptics.reject();
  _dirty = true;
  if (mounted && !_disposed) setState(() => _status = _SaveStatus.error);
}
```

```dart
Future<void> _close() async {
  await _saveNow();
  if (mounted) widget.onClose();
}
```

`bible_record_dialog.dart:358-364` has the same `maxLength: 5000` on the field
with key `bible_record_input`.

Conventions: Russian UI strings, English comments, state through
`ValueNotifier`/`ChangeNotifier`/`setState` only, widget keys as
`Key('bible_record_...')`. Keep every existing key and text unchanged.

## Commands you will need

| Purpose | Command | Expected on success |
|---|---|---|
| Analyze | `dart analyze` | `No issues found!` |
| New tests | `flutter test test/ui/record_editor_text_safety_test.dart` | all pass |
| Related tests | `flutter test test/ui/haptics_coverage_test.dart test/ui/bible_records_test.dart test/ui/add_verses_to_record_test.dart` | all pass |
| All tests | `flutter test` | `All tests passed!` |

## Scope

**In scope**:
- `lib/ui/widgets/bible_record_editor.dart`
- `lib/ui/widgets/bible_record_dialog.dart` (only the body field's `maxLength`)
- `test/ui/record_editor_text_safety_test.dart` (create)
- `plans/README.md`, `memory.md` (status only)

**Out of scope**:
- `maxLength` of the title, folder and tags fields, and `verse_note_dialog.dart`.
- The reference parser and the verse insertion rules.
- The database schema: the column is `TEXT` and needs no change.
- `lib/ui/bookmarks_screen.dart`.

## Git workflow

Stay on the current branch `feat/tactile-ui` in the main working directory. No
new branch, no worktree, no PR. Do not commit or push; the release script does.

## Steps

### Step 1: Write failing tests

Create `test/ui/record_editor_text_safety_test.dart`. For the setup (book list,
viewport, `MaterialApp` > `Scaffold` > `BibleRecordEditor`, a fake `onSave` that
returns a `BibleRecord`), copy the pattern from
`test/ui/haptics_coverage_test.dart:340-398`. Cases:

1. A record whose text is 5200 characters is opened; `tester.enterText` with
   the same text plus one character keeps all 5201 characters in the controller
   and in the last draft given to `onSave`.
2. The same for the dialog opened with a 5200-character `initialText`.
3. `onSave` throws; tapping the header back button does not call `onClose`, and
   a dialog with the text `Запись не сохранена` appears.
4. In that dialog, `Остаться` keeps the editor open with the text intact.
5. In that dialog, `Закрыть без сохранения` calls `onClose` exactly once.
6. `onSave` fails once, then succeeds; `Повторить` saves and calls `onClose`.

**Verify**: run the new test file → cases 1, 2 and 3 fail before the fix.

### Step 2: Remove the 5000-character limit

Delete `maxLength: 5000` from the body field in both files. If `counterStyle`
in the editor's decoration is then unused, delete it too. Do not replace the
limit with another one.

**Verify**: `rg -n "maxLength: 5000" lib` → no matches; cases 1 and 2 pass.

### Step 3: Do not close after a failed save

Change `_close` so that, after `await _saveNow()`, it checks
`_status == _SaveStatus.error && _dirty`. In that case show an `AlertDialog`:

- title `Запись не сохранена`
- content `Не удалось сохранить изменения. Если закрыть запись сейчас, они пропадут.`
- actions `Закрыть без сохранения`, `Остаться`, `Повторить`

`Повторить` runs `_close` again. `Закрыть без сохранения` cancels the debounce,
sets `_dirty = false` and calls `widget.onClose()`. `Остаться` or dismissing the
dialog does nothing. Check `mounted` after every `await`, and ignore a second
close request while the dialog is open. System back already goes through
`_close`, so it needs no separate change.

**Verify**: the new test file → all 6 cases pass.

### Step 4: Full check

**Verify**: `dart analyze` → `No issues found!`; `flutter test` → all pass;
`flutter build apk --debug --target-platform android-arm64` → built.

## Done criteria

- [ ] `rg -n "maxLength: 5000" lib` returns nothing
- [ ] The 6 new tests exist and pass
- [ ] `dart analyze` and the full `flutter test` are green
- [ ] No source files outside the scope list were changed by this task
- [ ] The status row in `plans/README.md` is updated

## STOP conditions

- The excerpts do not match the live code.
- An existing test requires the 5000-character limit.
- The host closes the editor by a path that bypasses `_close`, and fixing that
  needs a change in `bookmarks_screen.dart`.

## Maintenance notes

- Any new code that writes to `_body.value` bypasses input formatters. Do not
  reintroduce an enforced limit on this field.
- `dispose()` still makes a last save attempt that cannot show an error. That
  is acceptable, because normal closing now goes through the dialog.
