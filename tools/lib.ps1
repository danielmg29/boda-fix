# Shared helpers for the Boda Fix stage scripts. Dot-source it:  . "$PSScriptRoot\lib.ps1"
# Everything is logged as UTF-8 to boda-fix\_logs, so Claude can read the results.

$ErrorActionPreference = "Continue"
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8
$OutputEncoding = [System.Text.Encoding]::UTF8

$BodaRoot = Split-Path -Parent $PSScriptRoot
$BodaLogs = Join-Path $BodaRoot "_logs"
$BodaShots = Join-Path $BodaLogs "shots"
New-Item -ItemType Directory -Force -Path $BodaLogs, $BodaShots | Out-Null

$Sdk = [Environment]::GetEnvironmentVariable("ANDROID_HOME", "User")
if (-not $Sdk) { $Sdk = Join-Path $env:LOCALAPPDATA "Android\Sdk" }
$Jdk = [Environment]::GetEnvironmentVariable("JAVA_HOME", "User")
$env:ANDROID_HOME = $Sdk
$env:JAVA_HOME = $Jdk
$env:Path = "$Jdk\bin;$Sdk\platform-tools;$Sdk\emulator;$HOME\Flutter\flutter\bin;$env:Path"
$env:NO_COLOR = "1"

function Start-Log($name) {
  $script:BodaLog = Join-Path $BodaLogs "$name.txt"
  "$name - $(Get-Date -Format s)" | Out-File $script:BodaLog -Encoding utf8
}

# Run a block, show its output and append it (UTF-8) to the current log.
function Run($title, [scriptblock]$body) {
  Write-Host "`n=== $title ===" -ForegroundColor Cyan
  "`n===== $title =====" | Out-File $script:BodaLog -Append -Encoding utf8
  $sw = [Diagnostics.Stopwatch]::StartNew()
  & $body 2>&1 | ForEach-Object {
    $line = "$_"
    if ($line -notmatch "ETA:|\[[#=.\- ]{8,}\]") {
      Write-Host $line
      $line | Out-File $script:BodaLog -Append -Encoding utf8
    }
  }
  "-- exit=$LASTEXITCODE time=$([int]$sw.Elapsed.TotalSeconds)s" | Out-File $script:BodaLog -Append -Encoding utf8
}

# Boot the emulator if no device is connected, and wait until Android has finished starting.
function Ensure-Emulator($avd = "boda_pixel") {
  $devices = (& adb devices) -join "`n"
  if ($devices -notmatch "emulator-\d+\s+device") {
    Write-Host "Starting emulator $avd (first boot can take 2-4 minutes)..." -ForegroundColor Yellow
    Start-Process -FilePath (Join-Path $Sdk "emulator\emulator.exe") -ArgumentList "-avd", $avd, "-no-snapshot-save", "-no-boot-anim" -WindowStyle Normal
  }
  for ($i = 0; $i -lt 100; $i++) {
    if (((& adb devices) -join "`n") -match "emulator-\d+\s+device") { break }
    Start-Sleep -Seconds 3
  }
  for ($i = 0; $i -lt 120; $i++) {
    $boot = (& adb shell getprop sys.boot_completed 2>$null) -join ""
    if ($boot.Trim() -eq "1") { break }
    Start-Sleep -Seconds 3
  }
  & adb shell input keyevent 82 2>$null   # unlock the screen
  Start-Sleep -Seconds 2
}

# Save a PNG of the emulator screen into _logs\shots\<name>.png (binary-safe: pulled, not piped).
function Shot($name) {
  $dest = Join-Path $BodaShots "$name.png"
  $out = @()
  # A busy emulator sometimes shows "... isn't responding" over the app: close it first.
  $out += (& adb shell am broadcast -a android.intent.action.CLOSE_SYSTEM_DIALOGS 2>&1)
  Start-Sleep -Milliseconds 800
  $out += (& adb shell screencap -p /sdcard/boda_shot.png 2>&1)
  $out += (& adb pull /sdcard/boda_shot.png "$dest" 2>&1)
  $out += (& adb shell rm /sdcard/boda_shot.png 2>&1)
  $out | ForEach-Object { "$_" } | Out-File $script:BodaLog -Append -Encoding utf8
  if (-not (Test-Path $dest)) { "screenshot FAILED: $name" | Out-File $script:BodaLog -Append -Encoding utf8 }
  Write-Host "screenshot: $name.png"
  "screenshot: $name.png" | Out-File $script:BodaLog -Append -Encoding utf8
}

# Gradle asks for the NDK version Flutter pins. The old sdkmanager wrapper cannot install it
# any more, so we install it ourselves with Google's new "android" CLI (names use slashes).
function Ensure-Ndk($version = "28.2.13676358") {
  if (-not (Test-Path (Join-Path $Sdk "ndk\$version"))) {
    $android = Join-Path $Sdk "cmdline-tools\latest\bin\android.exe"
    Write-Host "Installing NDK $version (about 700 MB)..." -ForegroundColor Yellow
    & $android --sdk=$Sdk sdk install "ndk/$version"
  }
  Get-ChildItem (Join-Path $Sdk "ndk") -Name
}

# Start the app and wait until it has drawn its first frame (it prints BODA_READY).
# Debug builds start slowly on the emulator; a fixed sleep is either too short or wasteful.
function Start-App($pkg = "dev.bodafix.boda_fix", $extra = 4) {
  & adb logcat -c 2>$null
  & adb shell am start -n "$pkg/.MainActivity" | Out-Null
  for ($i = 0; $i -lt 60; $i++) {
    Start-Sleep -Seconds 2
    if (((& adb logcat -d -s flutter:I 2>$null) -join "`n") -match "BODA_READY") { "app ready after $(2 * ($i + 1))s"; break }
  }
  Start-Sleep -Seconds $extra
}

$Compose = Join-Path $BodaRoot "infra\compose.yaml"
$Pkg = "dev.bodafix.boda_fix"
$Api = "http://localhost:8000/api/v1"

# Docker Desktop running, backend containers up, demo garage loaded. Returns $true when the API answers.
function Start-Backend {
  $envFile = Join-Path $BodaRoot ".env"
  if (-not (Test-Path $envFile)) { Copy-Item (Join-Path $BodaRoot ".env.example") $envFile }
  docker info --format "{{.ServerVersion}}" 2>$null | Out-Null
  if ($LASTEXITCODE -ne 0) {
    Start-Process "C:\Program Files\Docker\Docker\Docker Desktop.exe"
    for ($i = 0; $i -lt 60; $i++) {
      Start-Sleep -Seconds 5
      docker info --format "{{.ServerVersion}}" 2>$null | Out-Null
      if ($LASTEXITCODE -eq 0) { break }
    }
  }
  Run "docker compose up" { docker compose -f $Compose up -d --build 2>&1 | Select-Object -Last 15 }
  for ($i = 0; $i -lt 60; $i++) {
    try {
      $r = Invoke-WebRequest -UseBasicParsing -TimeoutSec 3 http://localhost:8000/healthz
      if ($r.StatusCode -eq 200) { break }
    } catch { Start-Sleep -Seconds 3 }
  }
  Run "Demo garage" { docker compose -f $Compose exec -T api python manage.py seed_demo }
  try { (Invoke-WebRequest -UseBasicParsing -TimeoutSec 3 http://localhost:8000/healthz).StatusCode -eq 200 } catch { $false }
}

# Overrides, code generation, analyze and tests. Stops the stage if analyze or tests fail.
function Prepare-App {
  $app = Join-Path $BodaRoot "app"
  Copy-Item (Join-Path $app "platform\android\*") (Join-Path $app "android") -Recurse -Force
  Set-Location $app
  Run "flutter pub get" { flutter pub get }
  Run "Resolved package versions" { Copy-Item pubspec.lock (Join-Path $BodaLogs "pubspec.lock") -Force; "copied" }
  Run "Generate tokens and contract" { dart run tool/gen_tokens.dart; dart run tool/gen_contract.dart }
  Run "Generate Drift code" { dart run build_runner build --delete-conflicting-outputs 2>&1 | Select-Object -Last 5 }
  Run "flutter analyze" { flutter analyze --no-fatal-infos }
  $analyzeOk = ($LASTEXITCODE -eq 0)
  Run "flutter test" { flutter test }
  $testOk = ($LASTEXITCODE -eq 0)
  if (-not ($analyzeOk -and $testOk)) {
    "STOPPED: analyze ok=$analyzeOk, tests ok=$testOk" | Out-File $BodaLog -Append -Encoding utf8
    exit 1
  }
}

function Open-Link($path, $wait = 6) {
  & adb shell am start -a android.intent.action.VIEW -d "bodafix://app$path" $Pkg | Out-Null
  Start-Sleep -Seconds $wait
}

# Signs in to the local API as a demo account and returns its access token.
function Get-Token($email) {
  $body = @{ email = $email; password = "boda-demo-2026"; device = "stage-script" } | ConvertTo-Json
  (Invoke-RestMethod -Method Post -Uri "$Api/auth/token/" -ContentType "application/json" -Body $body).access
}
