# Boda Fix - step 0: check what this PC already has.
# Run from PowerShell:
#   powershell -ExecutionPolicy Bypass -File $HOME\Flutter\boda-fix\tools\check.ps1
# It only READS your system and writes a report to boda-fix\_logs\check.txt.

$ErrorActionPreference = "Continue"
$root = Split-Path -Parent $PSScriptRoot
$logs = Join-Path $root "_logs"
New-Item -ItemType Directory -Force -Path $logs | Out-Null
$out = Join-Path $logs "check.txt"
$env:Path = "$HOME\Flutter\flutter\bin;$env:Path"

function Section($title, [scriptblock]$body) {
  "`n===== $title =====" | Out-File $out -Append -Encoding utf8
  try { & $body 2>&1 | Out-String -Width 200 | Out-File $out -Append -Encoding utf8 }
  catch { "ERROR: $_" | Out-File $out -Append -Encoding utf8 }
}

"Boda Fix PC check - $(Get-Date -Format s)" | Out-File $out -Encoding utf8
Section "Windows" { Get-CimInstance Win32_OperatingSystem | Select-Object Caption, Version, OSArchitecture, TotalVisibleMemorySize, FreePhysicalMemory }
Section "CPU / virtualisation" { Get-CimInstance Win32_Processor | Select-Object Name, NumberOfCores, VirtualizationFirmwareEnabled }
Section "Disk C:" { Get-PSDrive C | Select-Object Used, Free }
Section "Hypervisor (needed for a fast emulator)" { (Get-CimInstance Win32_ComputerSystem).HypervisorPresent }
foreach ($cmd in "git","gh","java","python","py","uv","docker","adb","emulator","sdkmanager","node","just") {
  Section "where $cmd" { (Get-Command $cmd -ErrorAction SilentlyContinue | Select-Object -ExpandProperty Source) ; if (-not (Get-Command $cmd -ErrorAction SilentlyContinue)) { "not found" } }
}
Section "java -version" { cmd /c "java -version" }
Section "python --version" { cmd /c "python --version" }
Section "env ANDROID_HOME / ANDROID_SDK_ROOT / JAVA_HOME" { "ANDROID_HOME=$env:ANDROID_HOME"; "ANDROID_SDK_ROOT=$env:ANDROID_SDK_ROOT"; "JAVA_HOME=$env:JAVA_HOME" }
Section "Default SDK folder" { if (Test-Path "$env:LOCALAPPDATA\Android\Sdk") { Get-ChildItem "$env:LOCALAPPDATA\Android\Sdk" | Select-Object Name } else { "no $env:LOCALAPPDATA\Android\Sdk" } }
Section "flutter --version" { flutter --version }
Section "flutter doctor -v" { flutter doctor -v }
Section "flutter devices" { flutter devices }
Section "flutter emulators" { flutter emulators }
Section "Network: pub.dev reachable?" { try { (Invoke-WebRequest -UseBasicParsing -TimeoutSec 15 https://pub.dev/api/packages/dio).StatusCode } catch { "failed: $_" } }

"`nDONE" | Out-File $out -Append -Encoding utf8
Write-Host "Report written to $out - tell Claude it's done." -ForegroundColor Green
