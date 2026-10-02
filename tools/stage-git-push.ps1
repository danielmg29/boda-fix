# Commit everything that changed and push it, then show the CI runs.
# The commit message is the text in tools\commit-message.txt (written by Claude each time).
. "$PSScriptRoot\lib.ps1"
Start-Log "stage-git-push"
$gh = "C:\Program Files\GitHub CLI\gh.exe"
Set-Location $BodaRoot
$login = (& $gh api user --jq .login 2>$null)
Run "README links" {
  $readme = Join-Path $BodaRoot "README.md"
  $text = [IO.File]::ReadAllText($readme, [Text.Encoding]::UTF8)
  [IO.File]::WriteAllText($readme, $text.Replace("{{GITHUB_USER}}", $login), (New-Object Text.UTF8Encoding $false))
  "ok"
}
Run "Commit" {
  git add -A
  git status --short | Select-Object -First 30
  git commit -F (Join-Path $PSScriptRoot "commit-message.txt") 2>&1 | Select-Object -Last 2
}
Run "Secrets never committed (check)" {
  $bad = git ls-files | Select-String -Pattern "\.jks$|key\.properties$|^\.env$|_logs/"
  if ($bad) { "PROBLEM: $bad" } else { "ok" }
}
Run "Push" { git push 2>&1 | Select-Object -Last 3 }
Run "CI (waits up to 15 minutes)" {
  Start-Sleep -Seconds 20
  $id = (& $gh run list --limit 1 --json databaseId --jq ".[0].databaseId")
  & $gh run watch $id --exit-status --interval 30 2>&1 | Select-Object -Last 25
  & $gh run view $id --log-failed 2>&1 | Select-Object -Last 60
}
"`nDONE" | Out-File $BodaLog -Append -Encoding utf8
