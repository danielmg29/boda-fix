# Boda Fix runner - lets Claude run the build-and-test stages while you keep this window open.
#
# What it does, and nothing more:
#   * every 3 seconds it looks in boda-fix\_queue for a *.request file;
#   * the first line of a request names ONE script in boda-fix\tools that starts with "stage-";
#   * if the second line says "unzip", it first unpacks boda-fix\_inbox\bundle.zip (the new code);
#   * it runs that script in a separate PowerShell, logs the result to boda-fix\_logs\runner.txt
#     and leaves a *.done file so Claude knows it finished.
# It never runs anything outside boda-fix\tools. Press Ctrl+C or close the window to stop it.
#
#   powershell -ExecutionPolicy Bypass -File $HOME\Flutter\boda-fix\tools\runner.ps1

$ErrorActionPreference = "Continue"
$root = Split-Path -Parent $PSScriptRoot
$queue = Join-Path $root "_queue"
$inbox = Join-Path $root "_inbox"
$logs = Join-Path $root "_logs"
New-Item -ItemType Directory -Force -Path $queue, $inbox, $logs | Out-Null
$runlog = Join-Path $logs "runner.txt"
$beat = Join-Path $logs "runner-heartbeat.txt"

function Note($text) {
  $line = "$(Get-Date -Format s)  $text"
  Write-Host $line
  $line | Out-File $runlog -Append -Encoding utf8
}

Note "runner started in $root"
Write-Host "Leave this window open. Claude will queue stages here. Ctrl+C stops the runner." -ForegroundColor Green

while ($true) {
  (Get-Date -Format s) | Out-File $beat -Encoding utf8
  $req = Get-ChildItem $queue -Filter "*.request" -ErrorAction SilentlyContinue | Sort-Object Name | Select-Object -First 1
  if ($null -eq $req) { Start-Sleep -Seconds 3; continue }

  $lines = @(Get-Content $req.FullName)
  $name = ($lines | Select-Object -First 1).Trim()
  $id = [IO.Path]::GetFileNameWithoutExtension($req.Name)
  $done = Join-Path $queue "$id.done"
  Remove-Item $req.FullName -Force

  # Unpack first: the bundle may carry a new stage script.
  if ($lines.Count -gt 1 -and $lines[1].Trim() -eq "unzip") {
    $zip = Join-Path $inbox "bundle.zip"
    if (Test-Path $zip) {
      Expand-Archive -Path $zip -DestinationPath $root -Force
      Remove-Item $zip -Force
      Note "unpacked new code from _inbox\bundle.zip"
    }
  }

  if ($name -notmatch '^stage-[a-z0-9\-]+\.ps1$' -or -not (Test-Path (Join-Path $PSScriptRoot $name))) {
    Note "REFUSED $id : '$name' is not a stage script in tools"
    "refused" | Out-File $done -Encoding utf8
    continue
  }

  Note "START $id : $name"
  $sw = [Diagnostics.Stopwatch]::StartNew()
  # WaitForExit, not -Wait: -Wait also waits for anything the stage started and left running
  # (the adb server, the emulator, Docker), so a finished stage would never report back.
  $p = Start-Process -FilePath "powershell.exe" -ArgumentList "-NoProfile", "-ExecutionPolicy", "Bypass", "-File", (Join-Path $PSScriptRoot $name) -NoNewWindow -PassThru
  $p.WaitForExit()
  Note "END   $id : $name exit=$($p.ExitCode) after $([int]$sw.Elapsed.TotalSeconds)s"
  "exit=$($p.ExitCode)" | Out-File $done -Encoding utf8
}
