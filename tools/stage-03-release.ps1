# Boda Fix - stage 03b: the release key and a signed release APK, built on this PC.
#
# The key is made ONCE and kept OUTSIDE the project, in %USERPROFILE%\.boda-fix\.
# Android only accepts an update signed with the same key, so back that folder up
# (a USB stick, a password manager). Lose it and every phone must uninstall to update.
. "$PSScriptRoot\lib.ps1"
Start-Log "stage-03-release"
$app = Join-Path $BodaRoot "app"
$keyDir = Join-Path $HOME ".boda-fix"
$keystore = Join-Path $keyDir "release.jks"
$secretsFile = Join-Path $keyDir "release-keystore.txt"
New-Item -ItemType Directory -Force -Path $keyDir | Out-Null

Run "Release key" {
  if (Test-Path $keystore) { "already there: $keystore (kept, never replaced)"; return }
  # A long random password. PKCS12 keystores use the same password for the key.
  $bytes = New-Object byte[] 24
  [Security.Cryptography.RandomNumberGenerator]::Create().GetBytes($bytes)
  $password = [Convert]::ToBase64String($bytes).Replace("+", "A").Replace("/", "B").Replace("=", "")
  & (Join-Path $Jdk "bin\keytool.exe") -genkeypair -keystore $keystore -storetype PKCS12 `
      -alias boda-fix -keyalg RSA -keysize 4096 -validity 10000 `
      -storepass $password -keypass $password -dname "CN=Boda Fix, O=Boda Fix, C=KE" 2>&1
  @("storePassword=$password", "keyPassword=$password", "keyAlias=boda-fix", "storeFile=$($keystore.Replace('\','/'))") |
      Out-File $secretsFile -Encoding ascii
  "created $keystore - BACK UP the folder $keyDir"
}

Run "key.properties for this PC (ignored by git)" {
  Copy-Item $secretsFile (Join-Path $app "android\key.properties") -Force
  "written android\key.properties"
}

Prepare-App
Run "Build the signed release APK" {
  # A release build only talks HTTPS. This local check uses the address the published
  # backend will have; the GitHub workflow uses the API_URL variable instead.
  flutter build apk --release --target-platform android-arm,android-arm64 --dart-define=API_URL=https://boda-fix-api.onrender.com
}
Run "Check the signature" {
  $apksigner = Get-ChildItem (Join-Path $Sdk "build-tools") -Directory | Sort-Object Name | Select-Object -Last 1
  & (Join-Path $apksigner.FullName "apksigner.bat") verify --print-certs "build\app\outputs\flutter-apk\app-release.apk" 2>&1 | Select-Object -First 4
}
Run "APK size" { "{0:N1} MB" -f ((Get-Item "build\app\outputs\flutter-apk\app-release.apk").Length / 1MB) }
"`nDONE" | Out-File $BodaLog -Append -Encoding utf8
