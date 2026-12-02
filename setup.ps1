<#
  Local Firmware Coding Assistant - one-click setup for Windows 10/11
  Installs and configures: Ollama, Qwen2.5-Coder 7B (Q3), VS Code, Continue extension,
  the assistant config/rules, privacy settings - then tests GPU fit and speed.

  Run:  double-click setup.bat   (or: powershell -ExecutionPolicy Bypass -File setup.ps1)
  Safe to run again: it skips what is already done and backs up files it changes.
#>

param(
    [string]$Model = "qwen2.5-coder:7b-instruct-q3_K_M",
    [string]$SearchModel = "qwen3.5:4b",
    [int]$ContextLength = 16384,
    [switch]$UpdateOnly,        # only copy config/rules/settings (no installs, no downloads, no test)
    [switch]$SkipSearchModel,   # do not download the Plan/search model
    [switch]$SkipTest
)

$ErrorActionPreference = "Stop"
$here       = Split-Path -Parent $MyInvocation.MyCommand.Path
$continueDir = Join-Path $env:USERPROFILE ".continue"
$rulesDir   = Join-Path $continueDir "rules"
$stamp      = Get-Date -Format "yyyyMMdd-HHmmss"
$results    = [ordered]@{}

function Step($n, $text) { Write-Host ""; Write-Host "=== Step $n : $text ===" -ForegroundColor Cyan }
function Ok($text)   { Write-Host "  [OK]   $text" -ForegroundColor Green }
function Info($text) { Write-Host "  [..]   $text" -ForegroundColor Gray }
function Warn($text) { Write-Host "  [WARN] $text" -ForegroundColor Yellow }
function Fail($text) { Write-Host "  [FAIL] $text" -ForegroundColor Red }

function Find-Exe($name, [string[]]$candidates) {
    $cmd = Get-Command $name -ErrorAction SilentlyContinue
    if ($cmd) { return $cmd.Source }
    foreach ($c in $candidates) { if (Test-Path $c) { return $c } }
    return $null
}

function Install-WithWinget($id, $label) {
    if (-not (Get-Command winget -ErrorAction SilentlyContinue)) {
        Fail "winget not found. Install $label manually, then run this script again."
        throw "winget missing"
    }
    Info "Installing $label with winget (this can take a few minutes)..."
    winget install --id $id -e --accept-package-agreements --accept-source-agreements --silent
}

Write-Host "Local Firmware Coding Assistant - setup" -ForegroundColor White
Write-Host "Model: $Model   Context: $ContextLength tokens" -ForegroundColor White
if ($UpdateOnly) { Write-Host "Mode: UPDATE ONLY (copy config, rules, settings)" -ForegroundColor Yellow }

# ------------------------------------------------------------------ 1
Step 1 "Check files next to this script"
$srcConfig = Join-Path $here "continue\config.yaml"
$srcRules  = Join-Path $here "continue\rules\firmware-knowledge.md"
$srcIgnore = Join-Path $here "continue\.continueignore"
$srcTasks  = Join-Path $here "vscode\tasks.json"
foreach ($f in @($srcConfig, $srcRules, $srcIgnore, $srcTasks)) {
    if (-not (Test-Path $f)) { Fail "Missing $f - keep setup.ps1 inside the Coding-Assistant folder."; throw "missing file" }
}
Ok "config.yaml, knowledge file, .continueignore and tasks.json found"

if (-not $UpdateOnly) {
# ------------------------------------------------------------------ 2
Step 2 "Ollama"
$ollamaCandidates = @("$env:LOCALAPPDATA\Programs\Ollama\ollama.exe")
$ollama = Find-Exe "ollama" $ollamaCandidates
if (-not $ollama) {
    Install-WithWinget "Ollama.Ollama" "Ollama"
    $ollama = Find-Exe "ollama" $ollamaCandidates
    if (-not $ollama) { Fail "Ollama still not found after install. Install from https://ollama.com/download and re-run."; throw "no ollama" }
}
Ok "Ollama: $ollama"
Info (& $ollama --version)

# ------------------------------------------------------------------ 3
Step 3 "Ollama memory settings (user environment variables)"
$envVars = @{ "OLLAMA_FLASH_ATTENTION" = "1"; "OLLAMA_KV_CACHE_TYPE" = "q8_0"; "OLLAMA_KEEP_ALIVE" = "30m" }
$changed = $false
foreach ($k in $envVars.Keys) {
    $cur = [Environment]::GetEnvironmentVariable($k, "User")
    if ($cur -ne $envVars[$k]) {
        [Environment]::SetEnvironmentVariable($k, $envVars[$k], "User"); $changed = $true
        Ok "$k = $($envVars[$k]) (set)"
    } else { Ok "$k = $cur (already set)" }
    Set-Item -Path "Env:$k" -Value $envVars[$k]   # for Ollama started by this script
}
if ([Environment]::GetEnvironmentVariable("OLLAMA_HOST", "User")) {
    Warn "OLLAMA_HOST is set. For privacy Ollama should only listen on 127.0.0.1 - remove OLLAMA_HOST unless you need it."
}

# ------------------------------------------------------------------ 4
Step 4 "Restart Ollama so the settings apply"
Get-Process -Name "ollama app","ollama" -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
Start-Sleep -Seconds 2
$ollamaApp = "$env:LOCALAPPDATA\Programs\Ollama\ollama app.exe"
if (Test-Path $ollamaApp) { Start-Process $ollamaApp } else { Start-Process $ollama -ArgumentList "serve" -WindowStyle Hidden }
$up = $false
for ($i = 0; $i -lt 30; $i++) {
    try { Invoke-RestMethod "http://127.0.0.1:11434/api/tags" -TimeoutSec 2 | Out-Null; $up = $true; break } catch { Start-Sleep -Seconds 1 }
}
if (-not $up) { Fail "Ollama did not start on 127.0.0.1:11434"; throw "ollama not running" }
Ok "Ollama is running on 127.0.0.1:11434 (local only)"

# ------------------------------------------------------------------ 5
Step 5 "Download the model ($Model, ~3.8 GB)"
$tags = (Invoke-RestMethod "http://127.0.0.1:11434/api/tags").models.name
if ($tags -contains $Model) { Ok "Model already downloaded" }
else {
    Info "Downloading... (progress below)"
    $oldEap = $ErrorActionPreference; $ErrorActionPreference = "Continue"
    & $ollama pull $Model
    $ErrorActionPreference = $oldEap
    if ($LASTEXITCODE -ne 0) { Fail "Download failed - check the internet connection and re-run."; throw "pull failed" }
    Ok "Model downloaded"
}

# ------------------------------------------------------------------ 6
Step 6 "VS Code"
$codeCandidates = @("$env:LOCALAPPDATA\Programs\Microsoft VS Code\bin\code.cmd", "$env:ProgramFiles\Microsoft VS Code\bin\code.cmd")
$code = Find-Exe "code" $codeCandidates
if (-not $code) {
    Install-WithWinget "Microsoft.VisualStudioCode" "Visual Studio Code"
    $code = Find-Exe "code" $codeCandidates
    if (-not $code) { Fail "VS Code not found after install. Install from https://code.visualstudio.com and re-run."; throw "no vscode" }
}
Ok "VS Code: $code"

# ------------------------------------------------------------------ 7
Step 7 "Continue extension"
$oldEap = $ErrorActionPreference; $ErrorActionPreference = "Continue"
$exts = & $code --list-extensions 2>$null
$ErrorActionPreference = $oldEap
if ($exts -contains "continue.continue") { Ok "Continue already installed" }
else {
    Info "Installing Continue extension..."
    $oldEap = $ErrorActionPreference; $ErrorActionPreference = "Continue"
    & $code --install-extension continue.continue --force 2>$null | Out-Null
    $check = & $code --list-extensions 2>$null
    $ErrorActionPreference = $oldEap
    if ($check -notcontains "continue.continue") { Fail "Continue did not install - install it from the VS Code Extensions view and re-run."; throw "no continue" }
    Ok "Continue installed"
}
$aiExts = $exts | Where-Object { $_ -match "copilot|codeium|tabnine|claude|cline|cody|supermaven|amazon-q|gemini|cursor|windsurf" }
if ($aiExts) {
    Warn "Other AI extensions found - they can send open code to the cloud:"
    $aiExts | ForEach-Object { Warn "   $_" }
    Warn "Disable them for the firmware workspace: Extensions -> extension -> Disable (Workspace)."
}

# ------------------------------------------------------------------ 7b
Step "7b" "Search model for Plan mode ($SearchModel) and cppcheck"
if ($SkipSearchModel) { Info "Skipped search model (-SkipSearchModel)" }
else {
    $tags = (Invoke-RestMethod "http://127.0.0.1:11434/api/tags").models.name
    if ($tags -contains $SearchModel) { Ok "Search model already downloaded" }
    else {
        Info "Downloading $SearchModel (~3.3 GB)..."
        $oldEap = $ErrorActionPreference; $ErrorActionPreference = "Continue"
        & $ollama pull $SearchModel
        $ErrorActionPreference = $oldEap
        if ($LASTEXITCODE -eq 0) { Ok "Search model downloaded" } else { Warn "Search model download failed - Plan/search model will not work until: ollama pull $SearchModel" }
    }
}
$cppcheck = "$env:ProgramFiles\Cppcheck\cppcheck.exe"
if (Test-Path $cppcheck) { Ok "cppcheck installed" }
else {
    try { Install-WithWinget "Cppcheck.Cppcheck" "cppcheck (static code checker)" } catch { }
    if (Test-Path $cppcheck) { Ok "cppcheck installed" } else { Warn "cppcheck not installed - install from https://cppcheck.sourceforge.io (needed for the 'Firmware: cppcheck current file' task)" }
}

} else {
    $ollama = Find-Exe "ollama" @("$env:LOCALAPPDATA\Programs\Ollama\ollama.exe")
    Info "Skipping installs and downloads (update only)"
}

# ------------------------------------------------------------------ 8
Step 8 "Copy assistant config and rules"
New-Item -ItemType Directory -Force -Path $rulesDir | Out-Null
$dstConfig = Join-Path $continueDir "config.yaml"
if (Test-Path $dstConfig) {
    $same = (Get-FileHash $dstConfig).Hash -eq (Get-FileHash $srcConfig).Hash
    if (-not $same) { Copy-Item $dstConfig "$dstConfig.bak-$stamp"; Info "Old config backed up to config.yaml.bak-$stamp" }
}
Copy-Item $srcConfig $dstConfig -Force
Ok "config.yaml -> $dstConfig"
$dstRules = Join-Path $rulesDir "firmware-knowledge.md"
$hasNotes = $false
if (Test-Path $dstRules) { $hasNotes = [bool](Select-String -Path $dstRules -Pattern '^- \[[^\]]+\]\s+[^<\s]' -Quiet) }
if ($hasNotes) {
    Ok "firmware-knowledge.md has your notes - kept unchanged"
} elseif (Test-Path $dstRules) {
    Copy-Item $dstRules "$dstRules.bak-$stamp"
    Copy-Item $srcRules $dstRules -Force
    Ok "firmware-knowledge.md had no notes yet - updated to the latest template"
} else {
    Copy-Item $srcRules $dstRules
    Ok "firmware-knowledge.md -> $dstRules"
}
Copy-Item $srcIgnore (Join-Path $continueDir ".continueignore") -Force
Ok ".continueignore -> $continueDir (build output and binaries are never read)"

# ------------------------------------------------------------------ 9
Step 9 "Privacy: turn off telemetry in VS Code and Continue"
$settingsDir = Join-Path $env:APPDATA "Code\User"
$settings = Join-Path $settingsDir "settings.json"
New-Item -ItemType Directory -Force -Path $settingsDir | Out-Null
if (-not (Test-Path $settings) -or ((Get-Content $settings -Raw) -match '^\s*$')) {
    Set-Content -Path $settings -Value "{`n}" -Encoding UTF8
}
$text = Get-Content $settings -Raw
$add = @()
if ($text -notmatch '"telemetry\.telemetryLevel"')   { $add += '    "telemetry.telemetryLevel": "off",' }
if ($text -notmatch '"continue\.telemetryEnabled"')  { $add += '    "continue.telemetryEnabled": false,' }
if ($add.Count -gt 0) {
    Copy-Item $settings "$settings.bak-$stamp"
    $idx = $text.IndexOf("{")
    $insert = "`n" + ($add -join "`n")
    if ($text.Substring($idx + 1).Trim().StartsWith("}")) { $insert = $insert.TrimEnd(",") }
    $text = $text.Insert($idx + 1, $insert)
    Set-Content -Path $settings -Value $text -Encoding UTF8
    Ok "Telemetry settings added (backup: settings.json.bak-$stamp)"
} else { Ok "Telemetry settings already present" }
if ($text -match '"telemetry\.telemetryLevel"\s*:\s*"(?!off)') { Warn "telemetry.telemetryLevel exists but is not 'off' - set it to off in VS Code settings." }
if ($text -match '"continue\.telemetryEnabled"\s*:\s*true')     { Warn "continue.telemetryEnabled is true - set it to false in VS Code settings." }

$tasksDst = Join-Path $settingsDir "tasks.json"
if (-not (Test-Path $tasksDst)) {
    Copy-Item $srcTasks $tasksDst
    Ok "VS Code user task added: 'Firmware: cppcheck current file'"
} elseif ((Get-Content $tasksDst -Raw) -match 'Firmware: cppcheck current file') {
    Ok "cppcheck task already present"
} else {
    Copy-Item $srcTasks (Join-Path $settingsDir "tasks.firmware-assistant.json") -Force
    Warn "You already have a tasks.json. Copy the task from tasks.firmware-assistant.json (same folder) into it manually."
}

if ($UpdateOnly -or $SkipTest) {
    Write-Host ""
    Ok "Done. In VS Code: Continue panel -> 'Main Config' -> Reload."
    exit 0
}

# ------------------------------------------------------------------ 10
Step 10 "Check free GPU memory"
$nvsmi = Find-Exe "nvidia-smi" @("$env:SystemRoot\System32\nvidia-smi.exe")
if ($nvsmi) {
    $gpu = (& $nvsmi --query-gpu=name,memory.used,memory.total --format=csv,noheader,nounits) -split ","
    $results["GPU"] = "$($gpu[0].Trim()) - $($gpu[1].Trim()) / $($gpu[2].Trim()) MiB used before test"
    Info $results["GPU"]
    if ([int]$gpu[1] -gt 1500) {
        Warn "More than 1.5 GB of GPU memory is already in use. Quit game launchers (Steam, Epic), games and extra browsers,"
        Warn "or set the laptop GPU mode to Hybrid - otherwise the model may not fit fully on the GPU."
    }
} else { Warn "nvidia-smi not found - is the NVIDIA driver installed?" }

# ------------------------------------------------------------------ 11
Step 11 "Test: load model with $ContextLength context and measure speed"
Info "First load can take up to a minute..."
$body = @{
    model   = $Model
    prompt  = "In two sentences: why must a variable shared between an ISR and main() be volatile in C?"
    stream  = $false
    options = @{ num_ctx = $ContextLength }
} | ConvertTo-Json -Depth 4
try {
    $r = Invoke-RestMethod -Uri "http://127.0.0.1:11434/api/generate" -Method Post -Body $body -ContentType "application/json" -TimeoutSec 600
    # second run = warm speed
    $body2 = ($body | ConvertFrom-Json); $body2.prompt = "In one sentence: what does the static keyword do on a global variable in C?"
    $r2 = Invoke-RestMethod -Uri "http://127.0.0.1:11434/api/generate" -Method Post -Body ($body2 | ConvertTo-Json -Depth 4) -ContentType "application/json" -TimeoutSec 600
    $inRate  = if ($r2.prompt_eval_duration -gt 0) { [math]::Round($r2.prompt_eval_count / ($r2.prompt_eval_duration / 1e9), 1) } else { 0 }
    $outRate = if ($r2.eval_duration -gt 0) { [math]::Round($r2.eval_count / ($r2.eval_duration / 1e9), 1) } else { 0 }
    Ok "Model answered:"
    Write-Host ("        " + ($r.response.Trim() -replace "`n", "`n        "))
    $results["Output speed"] = "$outRate tokens/s"
    $results["Input speed"]  = "$inRate tokens/s (warm, short prompt)"
} catch { Fail "Test request failed: $($_.Exception.Message)"; throw }

$ps = (Invoke-RestMethod "http://127.0.0.1:11434/api/ps").models | Where-Object { $_.name -eq $Model -or $_.model -eq $Model } | Select-Object -First 1
if ($ps) {
    $gpuPct = if ($ps.size -gt 0) { [math]::Round(100 * $ps.size_vram / $ps.size) } else { 0 }
    $results["GPU fit"] = "$gpuPct% on GPU ($([math]::Round($ps.size/1GB,1)) GB loaded)"
    if ($gpuPct -ge 100) { Ok "Model runs 100% on the GPU" }
    else {
        Warn "Only $gpuPct% on the GPU - answers will be slower."
        Warn "Fix: quit GPU-heavy apps and run setup again, or lower contextLength in $dstConfig to 12288 or 8192."
    }
}

# ------------------------------------------------------------------ done
Write-Host ""
Write-Host "=================== SUMMARY ===================" -ForegroundColor White
foreach ($k in $results.Keys) { Write-Host ("  {0,-14} {1}" -f $k, $results[$k]) }
Write-Host ""
Write-Host "Next:" -ForegroundColor White
Write-Host "  1. Open VS Code -> File -> Open Folder -> your firmware project."
Write-Host "  2. Click the Continue icon in the left sidebar. Skip any sign-in."
Write-Host "  3. Check the model shows 'Qwen3.5 4B (Chat + Plan, local)' and the mode is 'Chat'."
Write-Host "  4. Attach suspect files with @ and type / to see the commands (analyze-bug, analyze-comm, ...)."
Write-Host "  See SETUP.md for daily use and troubleshooting."
Write-Host ""
