# Boda Fix - step 1b: finish the Android SDK with Google's new "android" CLI.
#
# Step 1 installed Java 21, platform-tools (adb) and the emulator, but the old
# sdkmanager is now a thin wrapper around a new tool called "android", and it
# skipped the packages written in the old "platforms;android-36" style.
# This script installs the rest with the new names (slashes instead of ;),
# creates the virtual phone and asks Flutter to check everything.
#
# If you are asked to accept a licence, read it and answer yourself.
#
# Run from a NEW PowerShell window:
#   powershell -ExecutionPolicy Bypass -File $HOME\Flutter\boda-fix\tools\setup-android-2.ps1

$ErrorActionPreference = "Continue"
$root = Split-Path -Parent $PSScriptRoot
$logs = Join-Path $root "_logs"
New-Item -ItemType Directory -Force -Path $logs | Out-Null
$log = Join-Path $logs "setup-android-2.txt"
"setup-android-2 - $(Get-Date -Format s)" | Out-File $log -Encoding utf8

$sdk = Join-Path $env:LOCALAPPDATA "Android\Sdk"
$bin = Join-Path $sdk "cmdline-tools\latest\bin"
$jdk = [Environment]::GetEnvironmentVariable("JAVA_HOME", "User")
$env:JAVA_HOME = $jdk
$env:ANDROID_HOME = $sdk
$env:Path = "$jdk\bin;$sdk\platform-tools;$sdk\emulator;$bin;$HOME\Flutter\flutter\bin;$env:Path"

function Run($title, [scriptblock]$body) {
  Write-Host "`n=== $title ===" -ForegroundColor Cyan
  "`n===== $title =====" | Out-File $log -Append -Encoding utf8
  & $body 2>&1 | ForEach-Object { "$_" } | Tee-Object -FilePath $log -Append
}

$android = Join-Path $bin "android.exe"
$image = "system-images/android-36/google_apis/x86_64"

Run "android --version" { & $android --version }
Run "Install platform, build-tools and the emulator image (big download)" {
  & $android --sdk=$sdk sdk install "platforms/android-36" "build-tools/36.0.0" $image
}
Run "Installed packages" { & $android --sdk=$sdk sdk list }
Run "SDK folders now" { Get-ChildItem $sdk -Name }

Run "Create the virtual phone boda_pixel (avdmanager)" {
  $existing = & (Join-Path $bin "avdmanager.bat") list avd -c
  if ($existing -notcontains "boda_pixel") {
    "no" | & (Join-Path $bin "avdmanager.bat") create avd -n boda_pixel -k "system-images;android-36;google_apis;x86_64" -d pixel_7
  }
  & (Join-Path $bin "avdmanager.bat") list avd
}
Run "Emulator acceleration check" { & (Join-Path $sdk "emulator\emulator.exe") -accel-check }
Run "Emulators known to the emulator binary" { & (Join-Path $sdk "emulator\emulator.exe") -list-avds }
Run "flutter config" {
  flutter config --android-sdk $sdk
  flutter config --jdk-dir $jdk
}
Run "flutter doctor -v" { flutter doctor -v }
Run "flutter emulators" { flutter emulators }

"`nDONE" | Out-File $log -Append -Encoding utf8
Write-Host "`nLog: $log - tell Claude it's done." -ForegroundColor Green
