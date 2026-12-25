param(
  [ValidateSet('all', 'exe', 'msi', 'msix', 'store')]
  [string]$Target = 'all',

  [string]$MsixIdentityName = '',
  [string]$MsixPublisher = '',
  [string]$MsixPublisherDisplayName = '',
  [switch]$SkipFlutterBuild
)

$ErrorActionPreference = 'Stop'

$repoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
Push-Location $repoRoot

try {
  if (-not $SkipFlutterBuild) {
    Write-Host '==> Building Flutter Windows release...' -ForegroundColor Cyan
    & flutter pub get
    if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

    & flutter build windows --release
    if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
  }

  $releaseDir = Join-Path $repoRoot 'build\windows\x64\runner\Release'
  if (-not (Test-Path (Join-Path $releaseDir 'bible_quick.exe'))) {
    throw "Windows release binary not found at $releaseDir. Ensure Visual Studio C++ Desktop workload is installed and run flutter build windows --release."
  }

  $installerOutDir = Join-Path $repoRoot 'build\windows\installer'
  New-Item -ItemType Directory -Force -Path $installerOutDir | Out-Null

  if ($Target -in @('all', 'exe')) {
    $isccCmd = Get-Command 'iscc' -ErrorAction SilentlyContinue
    $isccPath = if ($isccCmd) {
      $isccCmd.Source
    } elseif (Test-Path 'C:\Program Files (x86)\Inno Setup 6\ISCC.exe') {
      'C:\Program Files (x86)\Inno Setup 6\ISCC.exe'
    } else {
      $null
    }

    if (-not $isccPath) {
      throw 'Inno Setup 6 (ISCC.exe) not found. Install Inno Setup 6 or run the GitHub Actions workflow.'
    }

    Write-Host '==> Building .exe installer with Inno Setup...' -ForegroundColor Cyan
    & $isccPath (Join-Path $repoRoot 'packaging\windows\installer.iss')
    if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
  }

  if ($Target -in @('all', 'msi')) {
    $wixCmd = Get-Command 'wix' -ErrorAction SilentlyContinue
    if ($wixCmd) {
      Write-Host '==> Building .msi package with WiX Toolset...' -ForegroundColor Cyan
      & $wixCmd.Source build `
        (Join-Path $repoRoot 'packaging\windows\installer.wxs') `
        -d "ReleaseDir=$releaseDir" `
        -o (Join-Path $installerOutDir 'BibleQuick-1.0.0.msi')
      if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
    } elseif ($Target -eq 'msi') {
      throw 'WiX Toolset CLI (wix.exe) not found. Install via: dotnet tool install --global wix'
    } else {
      Write-Warning 'Skipping optional .msi build (wix.exe not installed).'
    }
  }

  if ($Target -in @('all', 'msix')) {
    Write-Host '==> Building sideload .msix package...' -ForegroundColor Cyan
    & dart run msix:create --build-windows false
    if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
  }

  if ($Target -in @('all', 'store')) {
    Write-Host '==> Building Microsoft Store .msix package...' -ForegroundColor Cyan
    $storeArgs = @('run', 'msix:create', '--store', '--build-windows', 'false', '--output-name', 'BibleQuick-Store')
    if ($MsixIdentityName) { $storeArgs += @('--identity-name', $MsixIdentityName) }
    if ($MsixPublisher) { $storeArgs += @('--publisher', $MsixPublisher) }
    if ($MsixPublisherDisplayName) { $storeArgs += @('--publisher-display-name', $MsixPublisherDisplayName) }
    & dart @storeArgs
    if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
  }

  Write-Host '==> Windows packaging completed!' -ForegroundColor Green
} finally {
  Pop-Location
}
