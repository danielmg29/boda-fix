# Boda Fix - stage 03c: the public GitHub repository, its CI, and the release secrets.
# Uses the GitHub CLI you signed in to yourself (gh auth login). Creates the repository
# only if it does not exist yet; never deletes or overwrites anything on GitHub.
. "$PSScriptRoot\lib.ps1"
Start-Log "stage-03-github"
$gh = "C:\Program Files\GitHub CLI\gh.exe"
$repoName = "boda-fix"
$keyDir = Join-Path $HOME ".boda-fix"
Set-Location $BodaRoot

Run "GitHub sign-in" { & $gh auth status 2>&1 }
$login = (& $gh api user --jq .login 2>$null)
if (-not $login) { "STOPPED: not signed in to GitHub (run: gh auth login)" | Out-File $BodaLog -Append -Encoding utf8; exit 1 }
$userId = (& $gh api user --jq .id)
"GitHub user: $login" | Out-File $BodaLog -Append -Encoding utf8

Run "README links point at your account" {
  $readme = Join-Path $BodaRoot "README.md"
  $text = [IO.File]::ReadAllText($readme, [Text.Encoding]::UTF8)   # emoji-safe on PowerShell 5.1
  [IO.File]::WriteAllText($readme, $text.Replace("{{GITHUB_USER}}", $login), (New-Object Text.UTF8Encoding $false))
  "README.md: links use github.com/$login"
}

Run "Local repository" {
  if (-not (Test-Path (Join-Path $BodaRoot ".git"))) { git init -b main }
  # Commits use GitHub's private no-reply address unless you set your own.
  if (-not (git config user.email)) {
    git config user.name $login
    git config user.email "$userId+$login@users.noreply.github.com"
  }
  git add -A
  git status --short | Select-Object -First 40
  git commit -m "Boda Fix: Flutter app, Django backend, contract and CI" 2>&1 | Select-Object -Last 3
}
Run "Secrets never committed (check)" {
  $bad = git ls-files | Select-String -Pattern "\.jks$|key\.properties$|^\.env$|_logs/"
  if ($bad) { "PROBLEM: $bad" } else { "ok: no keystore, key.properties, .env or logs in git" }
}

Run "GitHub repository" {
  & $gh repo view "$login/$repoName" --json url --jq .url 2>$null
  if ($LASTEXITCODE -ne 0) {
    & $gh repo create $repoName --public --source . --remote origin --push `
        --description "Boda Fix - offline-first job cards for boda-boda garages (Flutter + Django, Adaptive Convergence)" 2>&1
  } else {
    if (-not (git remote)) { git remote add origin "https://github.com/$login/$repoName.git" }
    git push -u origin main 2>&1 | Select-Object -Last 3
  }
}

Run "Release secrets" {
  $secrets = Get-Content (Join-Path $keyDir "release-keystore.txt") | ConvertFrom-StringData
  $b64 = [Convert]::ToBase64String([IO.File]::ReadAllBytes((Join-Path $keyDir "release.jks")))
  $b64 | & $gh secret set BODA_KEYSTORE_BASE64 --repo "$login/$repoName"
  & $gh secret set BODA_KEYSTORE_PASSWORD --repo "$login/$repoName" --body $secrets.storePassword
  & $gh secret set BODA_KEY_PASSWORD --repo "$login/$repoName" --body $secrets.keyPassword
  & $gh secret set BODA_KEY_ALIAS --repo "$login/$repoName" --body $secrets.keyAlias
  & $gh secret list --repo "$login/$repoName"
}

Run "First CI run" {
  Start-Sleep -Seconds 15
  & $gh run list --repo "$login/$repoName" --limit 3
}
"`nREPO https://github.com/$login/$repoName" | Out-File $BodaLog -Append -Encoding utf8
"`nDONE" | Out-File $BodaLog -Append -Encoding utf8
