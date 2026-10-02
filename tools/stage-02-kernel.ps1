# Boda Fix - stage 02: the app kernel against the real backend.
#   backend in Docker -> generated contract -> analyze -> tests -> APK -> scripted screenshots
. "$PSScriptRoot\lib.ps1"
Start-Log "stage-02-kernel"
$app = Join-Path $BodaRoot "app"
$compose = Join-Path $BodaRoot "infra\compose.yaml"
$pkg = "dev.bodafix.boda_fix"

# ---------------------------------------------------------------- backend
Run "Backend settings file" {
  $envFile = Join-Path $BodaRoot ".env"
  if (-not (Test-Path $envFile)) { Copy-Item (Join-Path $BodaRoot ".env.example") $envFile; "created .env from .env.example" } else { ".env already there" }
}
Run "Docker Desktop" {
  docker info --format "{{.ServerVersion}}" 2>$null
  if ($LASTEXITCODE -ne 0) {
    "starting Docker Desktop..."
    Start-Process "C:\Program Files\Docker\Docker\Docker Desktop.exe"
    for ($i = 0; $i -lt 60; $i++) {
      Start-Sleep -Seconds 5
      docker info --format "{{.ServerVersion}}" 2>$null
      if ($LASTEXITCODE -eq 0) { break }
    }
  }
}
docker info --format "{{.ServerVersion}}" 2>$null | Out-Null
$dockerUp = ($LASTEXITCODE -eq 0)
"docker running: $dockerUp" | Out-File $BodaLog -Append -Encoding utf8
if ($dockerUp) {
Run "docker compose up" { docker compose -f $compose up -d --build 2>&1 }
Run "Wait for the API" {
  $ok = $false
  for ($i = 0; $i -lt 60; $i++) {
    try {
      $r = Invoke-WebRequest -UseBasicParsing -TimeoutSec 3 http://localhost:8000/healthz
      if ($r.StatusCode -eq 200) { $ok = $true; "healthz: $($r.Content)"; break }
    } catch { Start-Sleep -Seconds 3 }
  }
  if (-not $ok) { "API did not answer on http://localhost:8000/healthz"; docker compose -f $compose logs --tail 80 api }
}
Run "Demo garage" { docker compose -f $compose exec -T api python manage.py seed_demo }
Run "Containers" { docker compose -f $compose ps }
$jobId = (docker compose -f $compose exec -T api python manage.py shell -c "from apps.garage.models import Job; print(Job.objects.get(plate='KMFB 482L').id)" 2>$null | Select-Object -Last 1)
"demo job id: $jobId" | Out-File $BodaLog -Append -Encoding utf8
} else { $jobId = $null; "SKIPPED backend: Docker is not running" | Out-File $BodaLog -Append -Encoding utf8 }

# ---------------------------------------------------------------- app
Run "Android overrides" {
  Copy-Item (Join-Path $app "platform\android\*") (Join-Path $app "android") -Recurse -Force
  Get-ChildItem (Join-Path $app "platform\android") -Recurse -File | ForEach-Object { $_.FullName.Substring($app.Length + 1) }
}
Set-Location $app
Run "flutter pub get" { flutter pub get }
Run "Resolved package versions" { Copy-Item pubspec.lock (Join-Path $BodaLogs "pubspec.lock") -Force; "copied" }
Run "Generate tokens" { dart run tool/gen_tokens.dart }
Run "Generate contract" { dart run tool/gen_contract.dart }
Run "Generate Drift code" { dart run build_runner build --delete-conflicting-outputs }
Run "flutter analyze" { flutter analyze --no-fatal-infos }
Run "flutter test" { flutter test }

# One build. It opens on the sign-in screen; then a development-only link signs in as
# Brian (mechanic), exactly as if he had tapped his demo account.
Run "Boot emulator" { Ensure-Emulator }
Run "Build" { flutter build apk --debug --dart-define=DEMO=true }
Run "Install" { adb install -r "build\app\outputs\flutter-apk\app-debug.apk" }

function Open-Link($path, $wait = 6) {
  adb shell am start -a android.intent.action.VIEW -d "bodafix://app$path" $pkg | Out-Null
  Start-Sleep -Seconds $wait
}

Run "Open sign-in" {
  adb shell pm clear $pkg
  adb shell cmd uimode night no
  Start-App $pkg 12
}
Shot "02-signin"
Run "Sign in as Brian and open Today" { Open-Link "/demo-login?as=brian@bodafix.test" 15 }
Shot "02-today"
Run "Jobs" { Open-Link "/m/job" 7 }
Shot "02-jobs"
if ($jobId) {
  Run "Job detail" { Open-Link "/m/job/$jobId" 6 }
  Shot "02-job-detail"
  Run "Scroll to parts used" { adb shell input swipe 540 1700 540 500 400; Start-Sleep -Seconds 2 }
  Shot "02-job-detail-parts"
}
Run "New job form" { Open-Link "/m/job/new" 5 }
Shot "02-job-form"
Run "Parts" { Open-Link "/m/part" 6 }
Shot "02-parts"

Run "Go offline" {
  adb shell svc wifi disable
  adb shell svc data disable
  Open-Link "/m/job" 10
}
Shot "02-offline"
Run "Back online" {
  adb shell svc wifi enable
  adb shell svc data enable
  Start-Sleep -Seconds 8
}
Run "Dark mode" {
  adb shell cmd uimode night yes
  Open-Link "/m/job" 6
}
Shot "02-jobs-dark"
if ($jobId) {
  Run "Dark detail" { Open-Link "/m/job/$jobId" 5 }
  Shot "02-job-detail-dark"
}
adb shell cmd uimode night no | Out-Null
Run "App log (Flutter lines)" { adb logcat -d | Select-String -SimpleMatch " flutter " | Select-Object -Last 150 | ForEach-Object { $_.Line } }
Run "API log (last 40 lines)" { docker compose -f $compose logs --tail 40 api }
"`nDONE" | Out-File $BodaLog -Append -Encoding utf8
