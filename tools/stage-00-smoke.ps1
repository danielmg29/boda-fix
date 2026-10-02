# Boda Fix - stage 00: prove the whole Android pipeline works before we write any real code.
# Creates a throwaway Flutter app in boda-fix\_smoke, runs its test, builds a debug APK
# (the first Gradle build downloads about 1 GB and can take 10-20 minutes),
# boots the boda_pixel emulator, installs the app, and takes a screenshot.
#
#   powershell -ExecutionPolicy Bypass -File $HOME\Flutter\boda-fix\tools\stage-00-smoke.ps1

. "$PSScriptRoot\lib.ps1"
Start-Log "stage-00-smoke"
$smoke = Join-Path $BodaRoot "_smoke"

Run "flutter create" {
  if (-not (Test-Path $smoke)) {
    flutter create --org dev.bodafix --project-name smoke --platforms android $smoke
  } else { "already exists" }
}
Set-Location $smoke
Run "flutter test" { flutter test }
Run "NDK for Gradle" { Ensure-Ndk }
Run "flutter build apk --debug" { flutter build apk --debug }
Run "APK" { Get-ChildItem "build\app\outputs\flutter-apk\*.apk" | Select-Object Name, Length }
Run "Boot emulator" { Ensure-Emulator; adb devices -l }
Run "Install and open" {
  adb install -r "build\app\outputs\flutter-apk\app-debug.apk"
  adb shell am start -n dev.bodafix.smoke/.MainActivity
  Start-Sleep -Seconds 6
}
Shot "00-smoke"
Run "Device info" {
  adb shell getprop ro.build.version.release
  adb shell wm size
  adb shell wm density
}

"`nDONE" | Out-File $BodaLog -Append -Encoding utf8
Write-Host "`nLeave the emulator open. Log: $BodaLog - tell Claude it's done." -ForegroundColor Green
