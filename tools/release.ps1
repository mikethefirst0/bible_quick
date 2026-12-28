# Automated release: bump version, commit, PR, merge, tag, bilingual notes,
# then install an arm64 build on connected phones.
# Usage: powershell -File tools\release.ps1 [-NotesFile path] [-Branch name]
param(
    [string]$NotesFile = ".autopilot\release_notes.md",
    [string]$Branch = "",
    [string[]]$Phones = @("EQUS8HAMWCINX8CM", "HA228AJF")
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
function Run([string]$what, [scriptblock]$cmd) {
    & $cmd
    if ($LASTEXITCODE -ne 0) { throw "$what failed (exit $LASTEXITCODE)" }
}

if (-not $Branch) { $Branch = (git branch --show-current).Trim() }
if ($Branch -eq "master") { throw "Run releases from a feature branch, not master" }

# 1. Checks must be green before anything is published.
Log "Checks on $Branch"
Run "dart analyze" { dart analyze --fatal-warnings | Out-Null }
Run "flutter test" { flutter test | Out-Null }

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

# 4. Commit, push, PR, wait for CI, merge.
git add -A
Run "commit" { git commit -q -m "release: $tag" }
Run "push" { git push -q -u origin $Branch 2>&1 | Out-Null }
$pr = gh pr list --head $Branch --state open --json number -q ".[0].number"
if (-not $pr) {
    gh pr create --base master --head $Branch --title "release: $tag" --body-file $notesPath 2>&1 | Out-Null
    $pr = gh pr list --head $Branch --state open --json number -q ".[0].number"
}
Log "PR #$pr, waiting for CI"
Start-Sleep -Seconds 20
gh pr checks $pr --watch --interval 30 --fail-fast 2>&1 | Out-Null
if ($LASTEXITCODE -ne 0) { throw "CI failed on PR #$pr" }
Run "merge" { gh pr merge $pr --merge 2>&1 | Out-Null }

# 5. Tag master and publish the release with bilingual notes.
Run "fetch" { git fetch -q origin }
Run "tag" { git tag $tag origin/master }
Run "push tag" { git push -q origin $tag 2>&1 | Out-Null }
gh release create $tag --repo $Repo --title "Bible Quick $version" --notes-file $notesPath --verify-tag 2>&1 | Out-Null
if ($LASTEXITCODE -ne 0) { gh release edit $tag --repo $Repo --notes-file $notesPath 2>&1 | Out-Null }
Log "Released $tag"

# Keep working on the branch on top of the merged master.
Run "ff" { git merge -q --ff-only origin/master 2>&1 | Out-Null }

# 6. Phones always get arm64 (universal APK is only for GitHub).
$code = 5000 + $build
Run "arm64 build" { flutter build apk --release --target-platform android-arm64 --build-number $code | Out-Null }
$apk = "build\app\outputs\flutter-apk\app-release.apk"
$devices = (adb devices) -match "`tdevice$" | ForEach-Object { ($_ -split "`t")[0] }
foreach ($d in $Phones) {
    if ($devices -notcontains $d) { Log "Phone $d not connected, skipped"; continue }
    $out = cmd /c "adb -s $d install -r $apk 2>&1"
    Log "Phone $d -> $($out[-1])"
}
Set-Content $phoneFile $code
Remove-Item $NotesFile -EA SilentlyContinue
Log "Done $tag (phones: arm64, versionCode $code)"
