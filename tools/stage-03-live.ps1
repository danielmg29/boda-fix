# Boda Fix - stage 03a: live updates and background sync.
#   The phone shows the job list. The SCRIPT (acting as Otieno, the owner, from the PC)
#   moves a job forward through the API. The phone must show the new stamp within seconds,
#   with nobody touching it: the event travels outbox -> relay -> WebSocket -> phone.
. "$PSScriptRoot\lib.ps1"
Start-Log "stage-03-live"

$up = Start-Backend
"backend up: $up" | Out-File $BodaLog -Append -Encoding utf8
if (-not $up) { "STOPPED: the backend did not start"; exit 1 }
Prepare-App

Run "Boot emulator" { Ensure-Emulator }
Run "Build" { flutter build apk --debug --dart-define=DEMO=true }
Run "Install" { adb install -r "build\app\outputs\flutter-apk\app-debug.apk" }
Run "Open and sign in as Brian" {
  adb shell pm clear $Pkg
  adb shell cmd uimode night no
  Start-App $Pkg 12
  Open-Link "/demo-login?as=brian@bodafix.test" 15
  Open-Link "/m/job" 8
}
Shot "03-before"

# Otieno moves one job forward from the PC: a job being fixed becomes READY, otherwise a
# job being diagnosed starts FIXING. The phone is not touched.
Run "Otieno moves a job from the PC" {
  $token = Get-Token "otieno@bodafix.test"
  $h = @{ Authorization = "Bearer $token" }
  $jobs = (Invoke-RestMethod -Uri "$Api/t/otieno-motors/job/?limit=50" -Headers $h).data
  $job = $jobs | Where-Object { $_.status -eq "fixing" } | Select-Object -First 1
  $command = "ready"
  if (-not $job) { $job = $jobs | Where-Object { $_.status -in "diagnosing", "waiting_parts" } | Select-Object -First 1; $command = "fix" }
  if (-not $job) { "no job to move"; return }
  $h["Idempotency-Key"] = [guid]::NewGuid().ToString()
  $h["If-Match"] = '"' + $job.version + '"'
  $res = Invoke-RestMethod -Method Post -Uri "$Api/t/otieno-motors/job/$($job.id)/$command/" -Headers $h -ContentType "application/json" -Body "{}"
  "$($job.plate): $($job.status) -> $($res.status) (version $($res.version))"
  Start-Sleep -Seconds 4
}
Shot "03-after-live"

Run "Background sync is scheduled" {
  adb shell dumpsys jobscheduler | Select-String -SimpleMatch $Pkg | Select-Object -First 5 | ForEach-Object { $_.Line.Trim() }
}
Run "App log (Flutter lines)" { adb logcat -d | Select-String -SimpleMatch " flutter " | Select-Object -Last 80 | ForEach-Object { $_.Line } }
Run "Relay and API log" { docker compose -f $Compose logs --tail 25 relay api }
"`nDONE" | Out-File $BodaLog -Append -Encoding utf8
