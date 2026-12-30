param(
    [string]$Model = "pplx_asi_sonnet_5_6",
    [string]$Effort = "medium",
    [string]$Project = "VibeProj",
    [string]$TitlePrefix = "bible_quick",
    [int]$MaxFeatures = 10,
    [double]$Hours = 8,
    [int]$StartFeature = 1,
    # PID of a previous autopilot to replace once it starts its next feature.
    [int]$ReplacePid = 0
)

$ErrorActionPreference = "Continue"
[Console]::OutputEncoding = [Text.Encoding]::UTF8
$OutputEncoding = [Text.Encoding]::UTF8
Set-Location $PSScriptRoot

$Dir = ".autopilot"
New-Item -ItemType Directory -Force $Dir | Out-Null
$Log = Join-Path $Dir "run.log"
$Lock = Join-Path $Dir "lock"
$StopFile = Join-Path $Dir "STOP"
$EndTime = (Get-Date).AddHours($Hours)

function Log([string]$msg) {
    $line = "[{0:yyyy-MM-dd HH:mm:ss}] {1}" -f (Get-Date), $msg
    Add-Content -Path $Log -Value $line -Encoding UTF8
    Write-Host $line
}

function Stop-Tree([int]$ProcId) {
    Get-CimInstance Win32_Process -Filter "ParentProcessId=$ProcId" -EA SilentlyContinue |
        ForEach-Object { Stop-Tree $_.ProcessId }
    Stop-Process -Id $ProcId -Force -EA SilentlyContinue
}

# Hand-over: wait until the old autopilot finishes its current feature, then kill it.
if ($ReplacePid -gt 0) {
    Log "Waiting for PID $ReplacePid to finish current feature"
    # Only lines written after this point count (the log keeps older runs).
    $skip = @(Get-Content $Log -EA SilentlyContinue).Count
    while (Get-Process -Id $ReplacePid -EA SilentlyContinue) {
        if (@(Get-Content $Log -EA SilentlyContinue | Select-Object -Skip $skip | Where-Object { $_.Contains("=== Feature $StartFeature / ") }).Count -gt 0) {
            Log "Old autopilot reached feature $StartFeature, stopping it"
            # Only the old autopilot's own process tree; never other projects' agents.
            Stop-Tree $ReplacePid
            break

        }
        Start-Sleep -Seconds 15
    }
}

# Single instance lock.
if (Test-Path $Lock) {
    $old = [int](Get-Content $Lock -EA SilentlyContinue)
    if ($old -and (Get-Process -Id $old -EA SilentlyContinue)) { Log "Already running (PID $old)"; exit 1 }
}
Set-Content $Lock $PID
Remove-Item $StopFile -EA SilentlyContinue

& perplexity computer status | Out-Null
if ($LASTEXITCODE -ne 0) { Log "Not logged in: run perplexity login"; exit 1 }

$Rules = "Строго соблюдай AGENTS.md, docs/SPEC.md, docs/EPUB_SPEC.md, skills/ui-ux-excellence/SKILL.md и skills/tactile-premium-ui/SKILL.md (для любых задач UI). " +
         "Не придумывай структуру EPUB; при неясности запиши блокер в memory.md и переходи к следующей задаче. " +
         "Бери задачи только из очереди memory.md. Никогда не выполняй git commit, git push, git tag и gh release сам: релизы делает скрипт tools/release.ps1 автоматически."

function Get-OpenTasks {
    (Select-String -Path memory.md -Pattern '^- \[ \] ' -EA SilentlyContinue |
        Where-Object { $_.Line -notmatch 'БЛОКЕР' }).Count
}

function Invoke-AgentStep([string]$Name, [string]$Timeout, [string]$Prompt) {
    if (Test-Path $StopFile) { Log "STOP file found, exiting"; Cleanup; exit 0 }
    if ((Get-Date) -ge $EndTime) { Log "Time limit reached"; Cleanup; exit 0 }

    $events = Join-Path $Dir "$Name.ndjson"
    $answer = Join-Path $Dir "$Name.md"
    for ($attempt = 1; $attempt -le 2; $attempt++) {
        Log "Step $Name (attempt $attempt, $Model/$Effort)"
        & perplexity computer exec --model $Model --effort $Effort --project $Project --on-interaction deny `
            --timeout $Timeout --no-mark-viewed --json -o $answer --events-file $events `
            "$Rules $Prompt" > $null 2>&1
        $code = $LASTEXITCODE
        $task = (Select-String -Path memory.md -Pattern '^- \[ \] ([A-Z]\d+)' -EA SilentlyContinue | Select-Object -First 1).Matches.Groups[1].Value
        $title = "${TitlePrefix}: $Name" + $(if ($task) { " ($task)" } else { "" })
        & perplexity computer session rename last --title $title > $null 2>&1
        switch ($code) {
            0   { Log "Step $Name OK"; return $true }
            2   { Log "Invalid arguments (code 2), see $events"; Cleanup; exit 2 }
            5   { Log "Step $Name needs user input, skipping"; return $false }
            9   { Log "Out of credits/limit"; Cleanup; exit 9 }
            124 { Log "Step $Name timed out" }
            default { Log "Step $Name failed (code $code)" }
        }
        Start-Sleep -Seconds 30
    }
    return $false
}

function Cleanup { Remove-Item $Lock -EA SilentlyContinue }
$ReleasedFile = Join-Path $Dir "released_tasks"
function Get-UnreleasedDone {
    $done = (Select-String -Path memory.md -Pattern '^- \[x\] ([A-Z]\d+)' -EA SilentlyContinue | ForEach-Object { $_.Matches[0].Groups[1].Value })
    $released = @(Get-Content $ReleasedFile -EA SilentlyContinue)
    @($done | Where-Object { $released -notcontains $_ })
}

$LocalFlag = Join-Path $Dir "local_h_done"
function Get-OpenOf([string]$L) { @(Select-String -Path memory.md -Pattern "^- \[ \] $L\d+" -EA SilentlyContinue).Count }
function Get-DoneOf([string]$L) { @(Select-String -Path memory.md -Pattern "^- \[x\] $L\d+" -EA SilentlyContinue).Count }
function Invoke-LocalInstall {
    $build = [int](Get-Content (Join-Path $Dir "phone_build")) + 1
    Log "Local arm64 build $build (no GitHub)"
    flutter build apk --release --target-platform android-arm64 --build-number $build *>> (Join-Path $Dir "release.out")
    if ($LASTEXITCODE -ne 0) { Log "Local build FAILED"; return }
    $apk = "build\app\outputs\flutter-apk\app-release.apk"
    foreach ($d in ((adb devices) -match "`tdevice$" | ForEach-Object { ($_ -split "`t")[0] })) {
        Log "Local install $d -> $((cmd /c "adb -s $d install -r $apk 2>&1") -join ' ')"
    }
    Set-Content (Join-Path $Dir "phone_build") $build
    Set-Content $LocalFlag (Get-Date)
}

function Invoke-AutoRelease {
    $pending = Get-UnreleasedDone
    if ($pending.Count -eq 0) { return }
    Log "Auto release for: $($pending -join ', ')"
    Invoke-AgentStep "release-notes" "15m" `
        ("Напиши заметки к релизу Bible Quick для задач $($pending -join ', ') из memory.md в файл .autopilot/release_notes.md. " +
         "Строго формат: сначала раздел '## Что нового' на русском (простые слова для обычного пользователя, 3-8 пунктов), " +
         "затем раздел '## What''s new' с тем же списком на английском. Больше ничего не меняй и не коммить.") | Out-Null
    & powershell -NoProfile -ExecutionPolicy Bypass -File tools\release.ps1 *>> (Join-Path $Dir "release.out")
    if ($LASTEXITCODE -eq 0) {
        Add-Content $ReleasedFile $pending
        Log "Auto release OK"
    } else {
        Log "Auto release FAILED (see .autopilot/release.log), continuing"
    }
}

$FailCount = @{}
Log "Autopilot start: model=$Model effort=$Effort features=$StartFeature..$MaxFeatures until $EndTime"

for ($i = $StartFeature; $i -le $MaxFeatures; $i++) {
    $open = Get-OpenTasks
    if ($open -eq 0) { Log "Queue empty, done"; break }
    Log "=== Feature $i / $MaxFeatures (open tasks: $open) ==="
    $taskBefore = (Select-String -Path memory.md -Pattern '^- \[ \] ([A-Z]\d+)' -EA SilentlyContinue | Select-Object -First 1).Matches.Groups[1].Value
    $head = git rev-parse HEAD 2>$null

    $ok = Invoke-AgentStep "f$i-implement" "45m" `
        "Прочитай memory.md и git log -n 5. Если сборка сломана или есть незавершённая работа — сначала почини. Иначе возьми первую незаблокированную задачу из очереди, коротко запиши план в memory.md и реализуй её. После изменений запусти dart analyze и flutter test и исправь ошибки."

    Invoke-AgentStep "f$i-verify" "30m" `
        "Прочитай memory.md и git diff. Проверь текущую задачу: допиши тесты, исправь баги, запусти dart analyze, flutter test и flutter build apk --debug --target-platform android-arm64. Только при зелёных проверках отметь задачу [x] в memory.md и обнови журнал. Не коммить. Иначе запиши в memory.md, что сломано." | Out-Null

    $newHead = git rev-parse HEAD 2>$null
    if ($newHead -ne $head) { Log "WARNING: unexpected commit during feature $i" }
    else { Log "Feature ${i}: changes left uncommitted" }

    # User rule 30.12: after two stops on the same task, make a new plan.
    $taskAfter = (Select-String -Path memory.md -Pattern '^- \[ \] ([A-Z]\d+)' -EA SilentlyContinue | Select-Object -First 1).Matches.Groups[1].Value
    if ($taskBefore -and $taskAfter -eq $taskBefore) {
        $FailCount[$taskBefore] = 1 + [int]$FailCount[$taskBefore]
        Log "Task $taskBefore still open after feature $i (stop $($FailCount[$taskBefore]))"
        if ($FailCount[$taskBefore] -ge 2) {
            Invoke-AgentStep "f$i-replan" "20m" `
                ("Р—Р°РґР°С‡Р° $taskBefore РґРІР°Р¶РґС‹ РЅРµ Р·Р°РІРµСЂС€РёР»Р°СЃСЊ. РџСЂРѕС‡РёС‚Р°Р№ memory.md (Р¶СѓСЂРЅР°Р» РїРѕРїС‹С‚РѕРє) Рё git diff. РќР°Р№РґРё РїСЂРёС‡РёРЅСѓ, РїСЂРёРґСѓРјР°Р№ РќРћР’Р«Р™ РїР»Р°РЅ СЃ РґСЂСѓРіРёРј РїРѕРґС…РѕРґРѕРј: " +
                 "Р»РёР±Рѕ Р·Р°РјРµРЅРё СЃС‚СЂРѕРєСѓ Р·Р°РґР°С‡Рё РЅР° 2-4 РјРµРЅСЊС€РёРµ РїРѕРґР·Р°РґР°С‡Рё (${taskBefore}a, ${taskBefore}b ...) РІ РѕС‡РµСЂРµРґРё memory.md, Р»РёР±Рѕ, РµСЃР»Рё Р·Р°РґР°С‡Р° РЅРµРІС‹РїРѕР»РЅРёРјР° Р±РµР· РїРѕР»СЊР·РѕРІР°С‚РµР»СЏ, РїРѕРјРµС‚СЊ РµС‘ СЃР»РѕРІРѕРј Р‘Р›РћРљР•Р  СЃ РѕР±СЉСЏСЃРЅРµРЅРёРµРј. " +
                 "Р—Р°РїРёС€Рё РЅРѕРІС‹Р№ РїР»Р°РЅ Рё РїСЂРёС‡РёРЅСѓ РІ memory.md. РљРѕРґ РЅРµ РјРµРЅСЏР№ Рё РЅРµ РєРѕРјРјРёС‚СЊ.") | Out-Null
            $FailCount[$taskBefore] = 0
        }
    }
    # User rule 29.12: after all H tasks -> local arm64 install only (no GitHub);
    # GitHub release only once all G tasks are done.
    if (-not (Test-Path $LocalFlag) -and (Get-OpenOf 'H') -eq 0 -and (Get-DoneOf 'H') -gt 0) { Invoke-LocalInstall }
    if ((Get-OpenOf 'J') -eq 0 -and (Get-DoneOf 'J') -gt 0) { Invoke-AutoRelease }
}
if ($true) { Invoke-AutoRelease } else { Log "I tasks open, GitHub release skipped" }

Log "Autopilot finished"
Cleanup

