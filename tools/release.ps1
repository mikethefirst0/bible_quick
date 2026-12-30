# Automated release: bump version, commit, PR, merge, tag, bilingual notes,
# then install an arm64 build on connected phones.
# Usage: powershell -File tools\release.ps1 [-NotesFile path] [-Branch name] [-DryRun]
# -DryRun runs the checks, logs the planned version and changes nothing.
param(
    [string]$NotesFile = ".autopilot\release_notes.md",
    [string]$Branch = "",
    [string[]]$Phones = @("EQUS8HAMWCINX8CM", "HA228AJF"),
    [switch]$DryRun
)

$ErrorActionPreference = "Stop"
[Console]::OutputEncoding = [Text.Encoding]::UTF8
Set-Location (Split-Path $PSScriptRoot -Parent)
$Repo = "mikethefirst0/bible_quick"
$Log = ".autopilot\release.log"
New-Item -ItemType Directory -Force ".autopilot" | Out-Null

function Log([string]$m) {
    $line = "[{0:yyyy-MM-dd HH:mm:ss}] {1}" -f (Get-Date), $m
    Add-Content $Log $line -Encoding UTF8; Write-Host $line
}
# Every stop must be visible in release.log, not only in the console output.
trap { Log "Stopped: $($_.Exception.Message)"; break }
function Run([string]$what, [scriptblock]$cmd) {
    # PowerShell 5.1 turns redirected native stderr into a terminating error
    # under "Stop"; only the exit code decides success. The change is local.
    $ErrorActionPreference = "Continue"
    & $cmd
    if ($LASTEXITCODE -ne 0) { throw "$what failed (exit $LASTEXITCODE)" }
}

if (-not $Branch) { $Branch = (git branch --show-current).Trim() }
if ($Branch -eq "master") { throw "Run releases from a feature branch, not master" }

# CI marks a release as latest only after every file is attached, so a lagging
# latest means the previous release is incomplete. Warn, never stop.
& {
    $ErrorActionPreference = "Continue"
    $newest = "$(git tag --list 'v*' --sort=-v:refname | Select-Object -First 1)".Trim()
    $latest = "$(gh release view --repo $Repo --json tagName -q .tagName 2>$null)".Trim()
    if (-not $latest) { Log "Warning: could not read the latest release, previous release not checked" }
    elseif ($newest -and $newest -ne $latest) {
        Log "Warning: previous release $newest was not completed, latest is still $latest"
    }
}

# 1. Checks must be green before anything is published.
Log "Checks on $Branch"
$AnalyzeLog = ".autopilot\release_analyze.log"
$TestLog = ".autopilot\release_test.log"
Run "dart analyze" {
    dart analyze --fatal-warnings 2>&1 | ForEach-Object { "$_" } | Set-Content $AnalyzeLog -Encoding UTF8
}
# No automatic retry: it would hide an unstable test.
try {
    Run "flutter test" {
        flutter test 2>&1 | ForEach-Object { "$_" } | Set-Content $TestLog -Encoding UTF8
    }
} catch {
    Select-String -Path $TestLog -Pattern '\[E\]|Some tests failed|TimeoutException' -Encoding UTF8 |
        Select-Object -First 10 | ForEach-Object { Log "  $($_.Line)" }
    throw
}

# 2. Version: patch + 1; build number must beat anything already on phones.
$pub = [IO.File]::ReadAllText("$PWD\pubspec.yaml")
$m = [regex]::Match($pub, '(?m)^version:\s*(\d+)\.(\d+)\.(\d+)\+(\d+)')
$major = [int]$m.Groups[1].Value; $minor = [int]$m.Groups[2].Value
$patch = [int]$m.Groups[3].Value + 1; $build = [int]$m.Groups[4].Value + 1
$phoneFile = ".autopilot\phone_build"
if (Test-Path $phoneFile) {
    $onPhone = [int](Get-Content $phoneFile) - 5000
    if ($build -le $onPhone) { $build = $onPhone + 1 }
}
$version = "$major.$minor.$patch"
$tag = "v$version"
if ($DryRun) {
    Log "Dry run: would release $version+$build as $tag from $Branch"
    exit 0
}
$pub = $pub.Substring(0, $m.Index) + "version: $version+$build" + $pub.Substring($m.Index + $m.Length)
[IO.File]::WriteAllText("$PWD\pubspec.yaml", $pub, (New-Object Text.UTF8Encoding $false))
Log "Version $version+$build"

# 3. Release notes: Russian first, then English (user rule).
if (-not (Test-Path $NotesFile)) {
    $subjects = (git log --format="- %s" "origin/master..HEAD") -join "`n"
    $notes = "## Что нового`n`nУлучшения интерфейса и исправления.`n`n## What's new`n`nInterface improvements and fixes.`n`n$subjects"
} else {
    $notes = Get-Content $NotesFile -Raw -Encoding UTF8
}
$download = @"

## Скачать / Download
- Android (любой телефон / any phone): [bible_quick-$version-universal.apk](https://github.com/$Repo/releases/download/$tag/bible_quick-$version-universal.apk)
- Android arm64: [bible_quick-$version-arm64-v8a.apk](https://github.com/$Repo/releases/download/$tag/bible_quick-$version-arm64-v8a.apk)
- Windows: [bib_go-Setup-$version.exe](https://github.com/$Repo/releases/download/$tag/bib_go-Setup-$version.exe)
"@
$notesPath = ".autopilot\notes_$tag.md"
[IO.File]::WriteAllText("$PWD\$notesPath", $notes.Trim() + "`n" + $download, (New-Object Text.UTF8Encoding $false))

# 4-5. Solo flow (user decision 30.12): checks already ran locally; no PR and no
# waiting for remote CI. Squash the branch into master locally, tag, push, release.
$dups = @(git status --porcelain | Where-Object { $_ -match '^\?\? ' -and $_ -match ' \(2\)' })
if ($dups.Count -gt 0) {
    throw "Untracked duplicate files found ($($dups.Count)); clean them before releasing."
}
Run "add" { git add -A }
Run "commit" { git commit -q -m "release: $tag" }
Run "fetch" { git fetch -q origin }
# The release commit now exists on $Branch, so undoing master loses no work.
$masterBefore = (git rev-parse master).Trim()
$tagCreated = $false
$pushed = $false
try {
    Run "checkout master" { git checkout -q master 2>&1 | Out-Null }
    Run "sync master" { git merge -q --ff-only origin/master 2>&1 | Out-Null }
    Run "squash" { git merge --squash $Branch 2>&1 | Out-Null }
    Run "squash commit" { git commit -q -m "release: $tag" -m "Squash of $Branch" }
    Run "tag" { git tag $tag }
    $tagCreated = $true
    Run "push" { git push -q origin master $tag 2>&1 | Out-Null }
    $pushed = $true
} catch {
    $ErrorActionPreference = "Continue"
    Log "Release failed: $($_.Exception.Message)"
    if (-not $pushed) {
        if ($tagCreated) { git tag -d $tag 2>&1 | Out-Null }
        # Keep master commits that were never pushed before this run.
        git merge-base --is-ancestor $masterBefore origin/master
        $target = if ($LASTEXITCODE -eq 0) { "origin/master" } else { $masterBefore }
        if ("$(git branch --show-current)".Trim() -eq "master") {
            git reset -q --hard $target 2>&1 | Out-Null
        } else {
            git branch -f master $target 2>&1 | Out-Null
        }
    }
    git checkout -q $Branch 2>&1 | Out-Null
    if ($LASTEXITCODE -ne 0) { Log "Could not return to $Branch" }
    throw
}

# Keep working on the branch, reset onto the squashed master (same tree).
# Done before gh so that a failed release call cannot strand the repo on master.
Run "back to branch" { git checkout -q $Branch 2>&1 | Out-Null }
Run "reset branch" { git reset -q --hard master }

& {
    $ErrorActionPreference = "Continue"
    gh release create $tag --repo $Repo --title "Bible Quick $version" --notes-file $notesPath --verify-tag --latest=false 2>&1 | Out-Null
    if ($LASTEXITCODE -ne 0) {
        gh release edit $tag --repo $Repo --notes-file $notesPath 2>&1 | Out-Null
        if ($LASTEXITCODE -ne 0) { throw "gh release failed (exit $LASTEXITCODE)" }
    }
}
Log "Released $tag (local squash, CI builds assets from the tag)"

# 6. Phones always get arm64 (universal APK is only for GitHub).
$code = 5000 + $build
Run "arm64 build" { flutter build apk --release --target-platform android-arm64 --build-number $code | Out-Null }
$apk = "build\app\outputs\flutter-apk\app-release.apk"
# Phones may be on wireless debugging: resolve the hardware serial to an adb id.
foreach ($d in $Phones) {
    $id = & "$PSScriptRoot\resolve_phone.ps1" -Serial $d
    if (-not $id) { Log "Phone $d not reachable (USB or Wi-Fi), skipped"; continue }
    $out = @(cmd /c "adb -s $id install -r $apk 2>&1")
    Log "Phone $d ($id) -> $($out[-1])"
}
Set-Content $phoneFile $code
Remove-Item $NotesFile -EA SilentlyContinue
Log "Done $tag (phones: arm64, versionCode $code)"
