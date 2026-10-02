# Boda Fix - step 1: install the Android toolchain without Android Studio.
#
# What it installs (about 4-5 GB of downloads, all from Microsoft and Google):
#   * Microsoft Build of OpenJDK 21 (with winget)  - Gradle and sdkmanager need Java 17+
#   * Android command-line tools                    - into %LOCALAPPDATA%\Android\Sdk
#   * platform-tools (adb), Android 16 platform (API 36), build-tools, the emulator,
#     and one emulator system image (Android 16, x86_64, Google APIs)
#   * one virtual phone called "boda_pixel"
# It also sets ANDROID_HOME and JAVA_HOME for your user account and adds adb/emulator to your PATH.
#
# YOU will be asked to accept licences twice: once by winget (for the JDK) and once by
# sdkmanager (the Android SDK licences). Read them and answer y yourself.
#
# Run from PowerShell (no admin needed):
#   powershell -ExecutionPolicy Bypass -File $HOME\Flutter\boda-fix\tools\setup-android.ps1

$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $PSScriptRoot
$logs = Join-Path $root "_logs"
New-Item -ItemType Directory -Force -Path $logs | Out-Null
Start-Transcript -Path (Join-Path $logs "setup-android.txt") -Force | Out-Null

function Step($t) { Write-Host "`n=== $t ===" -ForegroundColor Cyan }

$sdk = Join-Path $env:LOCALAPPDATA "Android\Sdk"
$env:Path = "$HOME\Flutter\flutter\bin;$env:Path"

# ---------------------------------------------------------------- 1. JDK 21
Step "1/7 Java (JDK 21)"
function Find-Jdk {
  $c = Get-ChildItem "C:\Program Files\Microsoft" -Directory -Filter "jdk-21*" -ErrorAction SilentlyContinue |
       Sort-Object Name -Descending | Select-Object -First 1
  if ($c) { return $c.FullName } else { return $null }
}
$jdk = Find-Jdk
if (-not $jdk) {
  Write-Host "Installing Microsoft OpenJDK 21 with winget. Accept the agreement when asked."
  winget install --id Microsoft.OpenJDK.21 -e
  $jdk = Find-Jdk
}
if (-not $jdk) { throw "JDK 21 was not found after installing. Send me the log." }
Write-Host "JDK: $jdk"
$env:JAVA_HOME = $jdk
$env:Path = "$jdk\bin;$env:Path"
[Environment]::SetEnvironmentVariable("JAVA_HOME", $jdk, "User")
& "$jdk\bin\java.exe" -version

# ---------------------------------------------------------------- 2. command-line tools
Step "2/7 Android command-line tools"
$cmdline = Join-Path $sdk "cmdline-tools\latest"
$sdkmanager = Join-Path $cmdline "bin\sdkmanager.bat"
if (-not (Test-Path $sdkmanager)) {
  New-Item -ItemType Directory -Force -Path $sdk | Out-Null
  $base = "https://dl.google.com/android/repository/"
  Write-Host "Finding the newest command-line tools in Google's repository index..."
  [xml]$repo = (Invoke-WebRequest -UseBasicParsing "$($base)repository2-3.xml").Content
  $pkg = $repo.SelectNodes("//remotePackage") | Where-Object { $_.path -eq "cmdline-tools;latest" } | Select-Object -First 1
  $arch = $pkg.archives.archive | Where-Object { $_.'host-os' -eq "windows" } | Select-Object -First 1
  $url = $base + $arch.complete.url
  Write-Host "Downloading $url"
  $zip = Join-Path $env:TEMP "cmdline-tools.zip"
  Invoke-WebRequest -UseBasicParsing $url -OutFile $zip
  $tmp = Join-Path $env:TEMP "cmdline-tools-unzip"
  if (Test-Path $tmp) { Remove-Item $tmp -Recurse -Force }
  Expand-Archive $zip -DestinationPath $tmp
  New-Item -ItemType Directory -Force -Path (Split-Path $cmdline) | Out-Null
  Move-Item (Join-Path $tmp "cmdline-tools") $cmdline
}
Write-Host "sdkmanager: $sdkmanager"

# ---------------------------------------------------------------- 3. environment
Step "3/7 ANDROID_HOME and PATH (your user account only)"
$env:ANDROID_HOME = $sdk
[Environment]::SetEnvironmentVariable("ANDROID_HOME", $sdk, "User")
$userPath = [Environment]::GetEnvironmentVariable("Path", "User")
foreach ($p in "$sdk\platform-tools", "$sdk\emulator", "$cmdline\bin", "$HOME\Flutter\flutter\bin") {
  if ($userPath -notlike "*$p*") { $userPath = "$userPath;$p" }
  $env:Path = "$p;$env:Path"
}
[Environment]::SetEnvironmentVariable("Path", $userPath, "User")

# ---------------------------------------------------------------- 4. licences
Step "4/7 Android SDK licences - read each one and type y to accept"
& $sdkmanager --sdk_root=$sdk --licenses

# ---------------------------------------------------------------- 5. packages
Step "5/7 SDK packages (this is the big download)"
$image = "system-images;android-36;google_apis;x86_64"
& $sdkmanager --sdk_root=$sdk "platform-tools" "platforms;android-36" "build-tools;36.0.0" "emulator" $image
if ($LASTEXITCODE -ne 0) { throw "sdkmanager failed with exit code $LASTEXITCODE" }

# ---------------------------------------------------------------- 6. virtual phone
Step "6/7 Virtual phone boda_pixel"
$avdmanager = Join-Path $cmdline "bin\avdmanager.bat"
$existing = & $avdmanager list avd -c
if ($existing -notcontains "boda_pixel") {
  "no" | & $avdmanager create avd -n boda_pixel -k $image -d pixel_7
}
& $avdmanager list avd

# ---------------------------------------------------------------- 7. tell Flutter
Step "7/7 Point Flutter at the SDK and JDK, then check"
flutter config --android-sdk $sdk
flutter config --jdk-dir $jdk
& (Join-Path $sdk "emulator\emulator.exe") -accel-check
flutter doctor -v
flutter emulators

Stop-Transcript | Out-Null
Write-Host "`nAll done. Close this window and open a NEW PowerShell before the next step." -ForegroundColor Green
Write-Host "Log: $logs\setup-android.txt - tell Claude it's done." -ForegroundColor Green
