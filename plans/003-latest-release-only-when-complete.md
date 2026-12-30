# Plan 003: A release becomes "latest" only when all its files are attached

> **Executor instructions**: Follow this plan step by step. Run every
> verification command and confirm the expected result before moving on. If a
> STOP condition occurs, stop and report in `memory.md`; do not improvise.
> When done, update the status row for this plan in `plans/README.md`.
>
> **Drift check (run first)**: `git diff --stat 155d568..HEAD -- .github/workflows tools/release.ps1`
> `tools/release.ps1` is expected to differ because of plan 002. If a workflow
> changed, compare it with the excerpts below; on a mismatch, STOP.

## Status

- **Priority**: P1
- **Effort**: S
- **Risk**: MED (affects how users receive updates)
- **Depends on**: plans/002-release-script-survives-failures.md
- **Category**: bug
- **Planned at**: commit `155d568`, 2026-12-30

## Why this matters

The README download links use `releases/latest/download/<file>`. The release
script publishes the release as latest right after the tag push, and GitHub
Actions attaches the files later. Until then every download link is broken, and
if a workflow fails, its links stay broken. That happened to Windows: the
Windows workflow failed for v1.8.6, v1.8.7, v1.8.10, v1.8.11, v1.8.12 and
v1.8.13, and v1.8.12 and v1.8.13 have no Windows or web files.

After this plan, users keep getting the previous complete release until the new
one is complete.

## Current state

- `tools/release.ps1` creates the release:

```powershell
gh release create $tag --repo $Repo --title "Bible Quick $version" --notes-file $notesPath --verify-tag 2>&1 | Out-Null
```

- `.github/workflows/android.yml`, last step of job `release-apk` (Ubuntu,
  bash), step name `Attach APKs to the GitHub release`:

```bash
gh release view "$GITHUB_REF_NAME" >/dev/null 2>&1 || gh release create "$GITHUB_REF_NAME" --title "Bible Quick ${GITHUB_REF_NAME#v}" --notes "Сборка из CI."
gh release upload "$GITHUB_REF_NAME" dist/*.apk --clobber
```

- `.github/workflows/windows_release.yml`, last step of job `build_windows`
  (`shell: pwsh`), step name `Attach Windows and web builds to the GitHub release`:

```powershell
if ($LASTEXITCODE -ne 0) { gh release create $tag --title "Bible Quick $($tag.TrimStart('v'))" --notes 'CI build.' }
...
gh release upload $tag @($files.FullName) --clobber
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
```

- `lib/data/app_updater_io.dart:56` checks `releases/latest`, so the in-app
  updater follows the same marker. It needs no change.

Files the README links need: `bible_quick-universal.apk`,
`bible_quick-arm64-v8a.apk`, `bib_go-Setup.exe`, `bib_go-portable-x64.zip`,
`bib_go-web.zip`.

Owner decision, do not change: the local script does not wait for remote CI.

## Commands you will need

| Purpose | Command | Expected on success |
|---|---|---|
| Flag check | `gh release create --help` and `gh release edit --help` | both list `--latest` |
| Script syntax | see plan 002 | `0` |
| Dry run | `powershell -NoProfile -ExecutionPolicy Bypass -File tools\release.ps1 -DryRun` | exit 0 |

## Scope

**In scope**:
- `tools/release.ps1`
- `.github/workflows/android.yml` (last step of `release-apk`)
- `.github/workflows/windows_release.yml` (last step of `build_windows`)
- `plans/README.md`, `memory.md` (status only)

**Out of scope**:
- The build, test and signing steps of both workflows.
- `README.md`, `lib/`, existing releases and tags.
- `autopilot.ps1`: it is running while you work.

## Git workflow

Stay on `feat/tactile-ui` in the main working directory. No new branch, no
worktree, no PR. Do not commit, push, tag or publish anything.

Edit the workflow files as UTF-8 without BOM: `android.yml` contains Cyrillic,
and a wrong encoding has already damaged it once.

## Steps

### Step 1: Create releases as not latest

Add `--latest=false` to all three `gh release create` calls: the script and both
workflows. Leave the `gh release edit` fallback in the script without it.

**Verify**: `rg -n "gh release create" tools .github` → 3 matches, each with
`--latest=false`.

### Step 2: Promote after the upload, in both workflows

After the upload in each workflow, list the release's assets with
`gh release view <tag> --json assets -q '.assets[].name'`. If all five files
listed above are present, run `gh release edit <tag> --latest`. Otherwise print
which files are missing and finish successfully: the other workflow will promote
the release. Each workflow checks after its own upload, so the one that finishes
last always sees the full list, and promoting twice is harmless.

Compare whole names, not substrings: `bible_quick-1.8.14-universal.apk` must not
count as `bible_quick-universal.apk`. Use bash in `android.yml` (for example
`grep -Fxq`) and PowerShell in `windows_release.yml` (`-contains`).

A re-run for an old tag must not make an old release latest. Before promoting,
compare the tag with the tag of the current latest release
(`gh release view --json tagName -q .tagName`) as versions, and skip the
promotion if the current latest is newer. Use `sort -V` in bash and `[version]`
in PowerShell, with the leading `v` removed.

**Verify**: `rg -n "release edit .*--latest" .github/workflows` → 2 matches.

### Step 3: Warn about an incomplete previous release

At the start of `tools/release.ps1`, compare the newest `v*` tag with the tag of
the current latest release. If they differ, `Log` a warning that the previous
release was not completed, with both tags. Do not stop.

**Verify**: the dry run exits 0. No warning is expected while v1.8.14 is latest.

### Step 4: Check the files

**Verify**: `git diff --stat -- .github tools` shows only the three in-scope
files; `rg -n "Сборка из CI" .github/workflows/android.yml` → 1 match;
`dart analyze` → `No issues found!`; `flutter test` → all pass.

## Test plan

The workflows only run on GitHub, so test the promotion logic locally without
promoting anything. In a scratch file under `.autopilot\`, run the PowerShell
check against real asset lists: v1.8.14 → complete, v1.8.13 → missing the three
`bib_go-*` files. Check that version 1.8.9 is treated as older than 1.8.14. If
`bash` is available, run the same cases for the bash version. Delete the scratch
files. The next real release is the final check; say so in `memory.md`.

## Done criteria

- [ ] All 3 `gh release create` calls have `--latest=false`
- [ ] Both workflows promote only a complete and newer release
- [ ] The local checks for v1.8.14, v1.8.13 and the version order gave the
      expected results
- [ ] The Cyrillic text in `android.yml` is unchanged
- [ ] The status row in `plans/README.md` is updated

## STOP conditions

- The installed `gh` does not support `--latest=false`.
- Verification would need a real tag, release or a change to an existing one.
- Plan 002 is not DONE.

## Maintenance notes

- A new download link in the README must also be added to the file list in both
  workflows.
- If a workflow fails, the release stays available on its own page, but the
  README links and the in-app updater keep the previous version. Fix the cause
  and re-run the failed workflow to promote it.
