# Boda Fix - stage 03d: the README's screenshots and a one-minute demo video.
# A scripted walk through the app, recorded on the emulator with Android's screenrecord.
# Taps use the Pixel 7 screen (1080 x 2400). Nothing here changes the code.
. "$PSScriptRoot\lib.ps1"
Start-Log "stage-03-demo"
$media = Join-Path $BodaLogs "media"
New-Item -ItemType Directory -Force -Path $media | Out-Null
function Tap($x, $y, $wait = 2) { & adb shell input tap $x $y; Start-Sleep -Seconds $wait }
function Swipe($y1, $y2, $wait = 2) { & adb shell input swipe 540 $y1 540 $y2 450; Start-Sleep -Seconds $wait }
function Still($name) {
  & adb shell screencap -p /sdcard/still.png
  & adb pull /sdcard/still.png (Join-Path $media "$name.png") | Out-Null
}

$up = Start-Backend
if (-not $up) { "STOPPED: backend"; exit 1 }
Run "Boot emulator" { Ensure-Emulator }
Set-Location (Join-Path $BodaRoot "app")
if (-not (Test-Path "build\app\outputs\flutter-apk\app-debug.apk")) { Run "Build" { flutter build apk --debug --dart-define=DEMO=true } }
Run "Install" { adb install -r "build\app\outputs\flutter-apk\app-debug.apk" }

Run "Fresh start, light mode, no system popups" {
  adb shell pm clear $Pkg
  adb shell cmd uimode night no
  adb shell settings put system show_touches 1          # the video shows every tap as a dot
  adb shell am broadcast -a android.intent.action.CLOSE_SYSTEM_DIALOGS | Out-Null
  Start-App $Pkg 10
}
Still "01-sign-in"

# --- the recording (Android stops it by itself after 75 seconds) ---
$rec = Start-Process -FilePath "adb" -ArgumentList "shell", "screenrecord", "--time-limit", "75", "--bit-rate", "8000000", "/sdcard/demo.mp4" -NoNewWindow -PassThru
Start-Sleep -Seconds 2
Run "Walk through the app" {
  Tap 670 1950 12                    # "Brian - Mechanic" demo chip: signs in, opens Today
  Tap 404 2232 4                     # Jobs tab
  Swipe 1800 900 2; Swipe 900 1800 2 # scroll the job board
  Tap 540 1152 4                     # open the second ticket
  Swipe 1800 600 3                   # down to "Parts used" and the totals
  & adb shell input keyevent KEYCODE_BACK; Start-Sleep -Seconds 2
  # live: Otieno moves a job forward from the PC while Brian watches the board
  $token = Get-Token "otieno@bodafix.test"
  $h = @{ Authorization = "Bearer $token" }
  $jobs = (Invoke-RestMethod -Uri "$Api/t/otieno-motors/job/?limit=50" -Headers $h).data
  $job = $jobs | Where-Object { $_.status -in "diagnosing", "waiting_parts" } | Select-Object -First 1
  if ($job) {
    $h["Idempotency-Key"] = [guid]::NewGuid().ToString(); $h["If-Match"] = '"' + $job.version + '"'
    Invoke-RestMethod -Method Post -Uri "$Api/t/otieno-motors/job/$($job.id)/fix/" -Headers $h -ContentType "application/json" -Body "{}" | Out-Null
    "live: $($job.plate) -> fixing"
  }
  Start-Sleep -Seconds 5
  Tap 540 2010 4                     # "New job"
  & adb shell input keyevent KEYCODE_BACK; Start-Sleep -Seconds 2
  adb shell svc wifi disable; adb shell svc data disable
  Start-Sleep -Seconds 6             # the hazard tape: no network, keep working
  adb shell svc wifi enable; adb shell svc data enable
  Start-Sleep -Seconds 4
  adb shell cmd uimode night yes; Start-Sleep -Seconds 4
  Tap 112 2232 4                     # Today, in dark mode
  adb shell cmd uimode night no
}
$rec.WaitForExit(90000) | Out-Null
Start-Sleep -Seconds 3
Run "Pull the video" { adb pull /sdcard/demo.mp4 (Join-Path $media "demo.mp4") }

# --- stills for the README gallery ---
Run "Stills" {
  Open-Link "/today" 4;  Still "02-today"
  Open-Link "/m/job" 5;  Still "03-jobs"
  $token = Get-Token "otieno@bodafix.test"
  $id = ((Invoke-RestMethod -Uri "$Api/t/otieno-motors/job/?plate=KMFB%20482L" -Headers @{ Authorization = "Bearer $token" }).data | Select-Object -First 1).id
  Open-Link "/m/job/$id" 5; Still "04-job-detail"
  Swipe 1800 600 3; Still "05-parts-used"
  Open-Link "/m/job/new" 4; Still "06-new-job"
  Open-Link "/m/part" 5; Still "07-parts"
  adb shell svc wifi disable; adb shell svc data disable
  Open-Link "/m/job" 8; Still "08-offline"
  adb shell svc wifi enable; adb shell svc data enable; Start-Sleep -Seconds 5
  adb shell cmd uimode night yes
  Open-Link "/m/job" 5; Still "09-jobs-dark"
  Open-Link "/m/job/$id" 5; Still "10-detail-dark"
  adb shell cmd uimode night no
  adb shell settings put system show_touches 0
  Get-ChildItem $media | ForEach-Object { "$($_.Name)  $([int]($_.Length / 1KB)) KB" }
}
"`nDONE" | Out-File $BodaLog -Append -Encoding utf8
