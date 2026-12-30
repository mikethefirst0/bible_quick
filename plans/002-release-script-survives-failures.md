# Plan 002: The release script reports failures and never strands the repo

> **Executor instructions**: Follow this plan step by step. Run every
> verification command and confirm the expected result before moving on. If a
> STOP condition occurs, stop and report in `memory.md`; do not improvise.
> When done, update the status row for this plan in `plans/README.md`.
>
> **Drift check (run first)**: `git diff --stat 155d568..HEAD -- tools/release.ps1`
> If the file changed, compare the excerpts below with the live code; on a
> mismatch, treat it as a STOP condition.

## Status

- **Priority**: P1
- **Effort**: S
- **Risk**: MED (it publishes releases, so it must only be tested in dry-run mode)
- **Depends on**: none
- **Category**: dx
- **Planned at**: commit `155d568`, 2026-12-30

## Why this matters

`tools/release.ps1` runs unattended at night. Three weaknesses:

1. Test output is thrown away. On 2026-12-30 the script stopped twice with only
   `flutter test failed (exit 1)`. The second time, the same tests passed when
   run by hand, so the failing test is still unknown.
2. It runs in Windows PowerShell 5.1 with `$ErrorActionPreference = "Stop"`. In
   that mode, `git ... 2>&1` turns any stderr line into a terminating error,
   even when git succeeds. `.autopilot/release.out` has such a stop at the push
   step (`NativeCommandError` at `release.ps1:70`).
3. The script switches to `master` to squash. If it stops there, the working
   directory stays on `master`, and the next run refuses to start with
   `Run releases from a feature branch, not master`.

## Current state

`tools/release.ps1` (UTF-8 with BOM, run as
`powershell -NoProfile -ExecutionPolicy Bypass -File tools\release.ps1`):

```powershell
function Run([string]$what, [scriptblock]$cmd) {
    & $cmd
    if ($LASTEXITCODE -ne 0) { throw "$what failed (exit $LASTEXITCODE)" }
}
...
Run "dart analyze" { dart analyze --fatal-warnings | Out-Null }
Run "flutter test" { flutter test | Out-Null }
...
git add -A
Run "commit" { git commit -q -m "release: $tag" }
Run "fetch" { git fetch -q origin }
Run "checkout master" { git checkout -q master 2>&1 | Out-Null }
Run "sync master" { git merge -q --ff-only origin/master 2>&1 | Out-Null }
Run "squash" { git merge --squash $Branch 2>&1 | Out-Null }
Run "squash commit" { git commit -q -m "release: $tag" -m "Squash of $Branch" }
Run "tag" { git tag $tag }
Run "push" { git push -q origin master $tag 2>&1 | Out-Null }
```

After the release is created, it returns to the branch and runs
`git reset -q --hard master`, which is intended: both trees are the same then.

Owner decision (2026-12-30), do not change: solo flow. Checks run locally, no
PR, no waiting for remote CI, squash into `master`, tag, push, release.

## Commands you will need

| Purpose | Command | Expected on success |
|---|---|---|
| Syntax | `powershell -NoProfile -Command "$e=$null;$t=$null;[void][Management.Automation.Language.Parser]::ParseFile('tools\release.ps1',[ref]$t,[ref]$e);$e.Count"` | `0` |
| Dry run | `powershell -NoProfile -ExecutionPolicy Bypass -File tools\release.ps1 -DryRun` | exit 0, see step 4 |

## Scope

**In scope**: `tools/release.ps1`, `plans/README.md`, `memory.md` (status only).

**Out of scope**:
- `autopilot.ps1`: it is running while you work. Do not edit it.
- `.github/workflows/*`: plan 003.
- The version numbering, the release notes format and the device install step.

## Git workflow

Stay on `feat/tactile-ui` in the main working directory. No new branch, no
worktree, no PR. Do not commit, push, tag or publish anything.

## Steps

### Step 1: Run native commands without the stderr trap

In `Run`, set `$ErrorActionPreference = "Continue"` locally before `& $cmd`, and
keep the `$LASTEXITCODE` check as the only success test. The assignment inside
the function is local, so the script stays on `Stop` elsewhere. Do the same for
the direct `gh release create` and `gh release edit` calls, and throw if both
of them fail.

**Verify**: syntax command → `0`.

### Step 2: Keep the check output

Write the output of `dart analyze` to `.autopilot\release_analyze.log` and of
`flutter test` to `.autopilot\release_test.log`, as UTF-8, overwriting each run.
When the tests fail, first `Log` up to 10 lines from that file that match
`\[E\]|Some tests failed|TimeoutException`, then throw. Do not retry the tests
automatically: a retry would hide the unstable test.

**Verify**: `rg -n "release_test.log" tools/release.ps1` → at least 2 matches.

### Step 3: Always return to the branch

Wrap the part from `checkout master` through `push` in `try`/`catch`. In
`catch`, before rethrowing:

1. If the push did not succeed: delete the local tag if this run created it,
   and move `master` back to `origin/master`. Do this only after the release
   commit exists on `$Branch`, so no work can be lost.
2. Check out `$Branch` without resetting it.
3. `Log` the failed step.

If the push succeeded, never delete the tag or move `master`.

**Verify**: syntax command → `0`.

### Step 4: Add a dry run

Add `[switch]$DryRun`. With it the script runs the checks, logs the version, tag
and branch it would use, and exits 0 before writing `pubspec.yaml`, running
`git add` or calling `gh`.

**Verify**: run the dry run, then `git status --short` → the same list as before
the dry run; `git branch --show-current` → `feat/tactile-ui`; `git tag` → no new
tag; `.autopilot\release_test.log` ends with `All tests passed!`.

## Test plan

There is no PowerShell test framework in this repo, and none should be added.
The dry run and the syntax command are the tests. Also confirm the stderr fix:
in a scratch script under `.autopilot\`, copy `Run` and call it with
`{ cmd /c "echo warning 1>&2 & exit 0" 2>&1 | Out-Null }` → no exception; with
`exit 3` instead → it throws. Delete the scratch script afterwards.

## Done criteria

- [ ] The syntax command prints `0`
- [ ] The dry run exits 0 and changes no tracked file, branch or tag
- [ ] The scratch check behaves as described
- [ ] `tools/release.ps1` still starts with a UTF-8 BOM (it contains Cyrillic)
- [ ] The status row in `plans/README.md` is updated

## STOP conditions

- The dry run fails on a real test. Record the test name in `memory.md`: that is
  the unknown failure this plan is meant to expose. Do not disable the test.
- Any step seems to need a real push, tag or release to verify.

## Maintenance notes

- Once `release_test.log` names an unstable test, plan its fix separately.
- Anything added between `checkout master` and `push` must go inside the `try`.
