# Boda Fix - stage 01: the Flutter project, the generated theme and the component gallery.
. "$PSScriptRoot\lib.ps1"
Start-Log "stage-01-app"
$app = Join-Path $BodaRoot "app"

Run "Android project files (first time only)" {
  if (-not (Test-Path (Join-Path $app "android"))) {
    $tmp = Join-Path $env:TEMP "boda_fix_scaffold"
    if (Test-Path $tmp) { Remove-Item $tmp -Recurse -Force }
    flutter create --org dev.bodafix --project-name boda_fix --platforms android $tmp
    Copy-Item (Join-Path $tmp "android") $app -Recurse
    Copy-Item (Join-Path $tmp ".metadata") $app
    if (-not (Test-Path (Join-Path $app ".gitignore"))) { Copy-Item (Join-Path $tmp ".gitignore") $app }
    "copied android/ from a fresh flutter create"
  } else { "android/ already there" }
}
Set-Location $app
Run "flutter pub get" { flutter pub get }
Run "Resolved package versions" { Copy-Item pubspec.lock (Join-Path $BodaLogs "pubspec.lock") -Force; "copied" }
Run "Generate tokens" { dart run tool/gen_tokens.dart }
Run "flutter analyze" { flutter analyze --no-fatal-infos }
Run "flutter test" { flutter test }
Run "NDK" { Ensure-Ndk }
Run "flutter build apk --debug" { flutter build apk --debug }
Run "Boot emulator" { Ensure-Emulator }
Run "Install" { adb install -r "build\app\outputs\flutter-apk\app-debug.apk" }
foreach ($mode in "no", "yes") {
  Run "Night mode $mode" {
    adb shell cmd uimode night $mode
    adb shell am force-stop dev.bodafix.boda_fix
    adb shell am start -n dev.bodafix.boda_fix/.MainActivity
    Start-Sleep -Seconds 6
  }
  Shot ("01-gallery-" + $(if ($mode -eq "yes") { "dark" } else { "light" }))
}
adb shell cmd uimode night no | Out-Null
"`nDONE" | Out-File $BodaLog -Append -Encoding utf8
