<#
Windows Dev Setup (PowerShell + WSL/Ubuntu) - Reusable Script (PS 5.1 compatible)

What it does:
- Installs Windows dev tools via winget:
  - Windows Terminal, Git, GitHub CLI
  - VS Code, Cursor, IntelliJ IDEA Community
  - Visual Studio 2022 Community, Unity Hub
  - Node LTS (Windows), Python 3.12, Java JDK 21
  - Docker Desktop, Postman, 7-Zip
- Installs/enables WSL2 + Ubuntu
- Bootstraps Ubuntu with:
  - build-essential, git, python3-venv, etc.
  - nvm + Node LTS, pnpm
  - creates ~/dev/{projects,experiments,learning,archive}
- Verifies key installs on Windows + Ubuntu
- At the end, re-tries creation of the ~/dev folder structure (harmless if it already exists)

Run (PowerShell as Admin):
  Set-ExecutionPolicy -Scope Process Bypass -Force
  .\setup-dev.ps1
#>

$ErrorActionPreference = "Stop"

function Write-Title($text) {
  Write-Host ""
  Write-Host "============================================================"
  Write-Host $text
  Write-Host "============================================================"
}

function Assert-Admin {
  $isAdmin = ([Security.Principal.WindowsPrincipal] `
    [Security.Principal.WindowsIdentity]::GetCurrent() `
  ).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)

  if (-not $isAdmin) { throw "Please run PowerShell as Administrator." }
}

function Assert-Winget {
  if (-not (Get-Command winget -ErrorAction SilentlyContinue)) {
    throw @"
winget was not found.
Install/Update it by installing "App Installer" from Microsoft Store, then re-run this script.
"@
  }
}

function Winget-Install($id, $name, $override) {
  $label = $id
  if ($null -ne $name -and $name -ne "") { $label = $name }

  Write-Host "-> Installing: $label"

  $args = @(
    "install",
    "-e", "--id", $id,
    "--accept-package-agreements",
    "--accept-source-agreements",
    "--silent",
    "--disable-interactivity"
  )

  if ($null -ne $override -and $override -ne "") {
    $args += @("--override", $override)
  }

  winget @args | Out-Host
}

function Try-Winget-Install($id, $name, $override) {
  try {
    Winget-Install $id $name $override
  } catch {
    $label = $id
    if ($null -ne $name -and $name -ne "") { $label = $name }
    Write-Warning ("Failed to install {0}. You can retry later. Details: {1}" -f $label, $_.Exception.Message)
  }
}

function Ensure-WSL {
  Write-Host "-> Ensuring WSL is enabled and Ubuntu is installed (WSL2)..."
  try { wsl --status | Out-Host } catch { wsl --install -d Ubuntu | Out-Host }

  try { wsl --set-default-version 2 | Out-Host } catch {}

  $distros = ""
  try { $distros = (wsl -l -q) -join "`n" } catch {}
  if ($distros -notmatch "(?m)^Ubuntu$") { wsl --install -d Ubuntu | Out-Host }
}

function Run-WSL-Bash($bashScript, $label) {
  # Writes a temp bash file with LF newlines, then runs it inside Ubuntu.
  $tmp = Join-Path $env:TEMP ("wsl-bootstrap-" + [Guid]::NewGuid().ToString("N") + ".sh")

  try {
    # Ensure LF line endings
    $lf = $bashScript -replace "`r`n", "`n"
    $lf | Set-Content -Path $tmp -Encoding utf8

    Write-Host "-> WSL: $label"
    # Use cat to avoid quoting issues
    wsl -d Ubuntu -- bash -lc "bash -lc 'cat /mnt/c/Windows/Temp/$(Split-Path -Leaf $tmp) | bash'" | Out-Host
  } finally {
    Remove-Item -Force -ErrorAction SilentlyContinue $tmp
  }
}

function Bootstrap-Ubuntu {
  Write-Title "Bootstrapping Ubuntu (WSL) dev tooling"

$bootstrap = @'
set -e

echo "== Ubuntu bootstrap =="
sudo apt-get update -y
sudo apt-get upgrade -y

sudo apt-get install -y \
  build-essential \
  curl \
  ca-certificates \
  git \
  unzip \
  zip \
  jq \
  ripgrep \
  python3-pip \
  python3-venv

# Install nvm if missing
if [ ! -d "$HOME/.nvm" ]; then
  curl -fsSL https://raw.githubusercontent.com/nvm-sh/nvm/v0.39.7/install.sh | bash
fi

export NVM_DIR="$HOME/.nvm"
[ -s "$NVM_DIR/nvm.sh" ] && . "$NVM_DIR/nvm.sh"

# Install Node LTS and pnpm
nvm install --lts
nvm use --lts
npm i -g pnpm

# Create dev folders (idempotent)
mkdir -p "$HOME/dev/projects" "$HOME/dev/experiments" "$HOME/dev/learning" "$HOME/dev/archive"

echo "✅ Ubuntu bootstrap complete."
'@

  try {
    Run-WSL-Bash $bootstrap "Ubuntu bootstrap"
  } catch {
    Write-Warning @"
Ubuntu needs a one-time first launch to create your Linux username/password.

Do this now:
1) Open Start Menu -> Ubuntu
2) Create username + password
3) Close Ubuntu
4) Re-run this script

Error details: $($_.Exception.Message)
"@
  }
}

function Try-Run($label, $scriptBlock) {
  Write-Host ""
  Write-Host ("• {0}" -f $label)
  try { & $scriptBlock } catch { Write-Warning ("  (Could not run) {0} - {1}" -f $label, $_.Exception.Message) }
}

function Verify-Windows {
  Write-Title "Verification (Windows)"
  Try-Run "Git version" { git --version | Out-Host }
  Try-Run "GitHub CLI version" { (gh --version | Select-Object -First 1) | Out-Host }
  Try-Run "Node version (Windows)" { node -v | Out-Host }
  Try-Run "npm version (Windows)" { npm -v | Out-Host }
  Try-Run "Python version (Windows)" { python --version | Out-Host }
  Try-Run "Java version (Windows)" { (java -version 2>&1 | Select-Object -First 3) | Out-Host }
  Try-Run "Docker version (Windows) (may require Docker Desktop to be launched once)" { docker --version | Out-Host }
  Try-Run "WSL distros" { wsl -l -v | Out-Host }
  Write-Host ""
  Write-Host "✅ Windows verification complete."
}

function Verify-Ubuntu {
  Write-Title "Verification (Ubuntu / WSL)"

$verify = @'
set -e
echo "Ubuntu:"; lsb_release -a 2>/dev/null | sed -n 's/^Description:\s*//p' || true
echo ""
echo "git:"; git --version || true
echo "node:"; node -v || true
echo "npm:"; npm -v || true
echo "pnpm:"; pnpm -v || true
echo "python3:"; python3 --version || true
echo ""
echo "dev folders:"; ls -la "$HOME/dev" || true
'@

  try {
    Run-WSL-Bash $verify "Ubuntu verification"
    Write-Host "✅ Ubuntu verification complete."
  } catch {
    Write-Warning "Could not run Ubuntu verification yet. If Ubuntu has not been initialized, open Ubuntu once, finish user setup, then re-run the script."
  }
}

function Ensure-DevFolders-WSL {
  Write-Title "Ensuring WSL dev folder structure exists"

$folders = @'
set -e
mkdir -p "$HOME/dev/projects" "$HOME/dev/experiments" "$HOME/dev/learning" "$HOME/dev/archive"
echo "Created/verified: $HOME/dev/{projects,experiments,learning,archive}"
ls -la "$HOME/dev" || true
'@

  try {
    Run-WSL-Bash $folders "Create dev folders"
  } catch {
    Write-Warning "Could not create WSL dev folders yet. If Ubuntu has not been initialized, open Ubuntu once, finish user setup, then re-run the script."
  }
}

# -------------------- MAIN --------------------
Write-Title "Windows Dev Setup (Windows + WSL/Ubuntu)"
Assert-Admin
Assert-Winget

Write-Title "Installing Windows dev tools (winget)"

Try-Winget-Install "Microsoft.WindowsTerminal" "Windows Terminal" $null
Try-Winget-Install "Git.Git" "Git" $null
Try-Winget-Install "GitHub.cli" "GitHub CLI" $null

Try-Winget-Install "Microsoft.VisualStudioCode" "VS Code" $null
Try-Winget-Install "Anysphere.Cursor" "Cursor IDE" $null
Try-Winget-Install "JetBrains.IntelliJIDEA.Community" "IntelliJ IDEA Community" $null

Try-Winget-Install "Microsoft.VisualStudio.2022.Community" "Visual Studio 2022 Community" $null
Try-Winget-Install "Unity.UnityHub" "Unity Hub" $null

Try-Winget-Install "OpenJS.NodeJS.LTS" "Node.js LTS (Windows)" $null
Try-Winget-Install "Python.Python.3.12" "Python 3.12" $null
Try-Winget-Install "EclipseAdoptium.Temurin.21.JDK" "Java JDK 21 (Temurin)" $null

Try-Winget-Install "Docker.DockerDesktop" "Docker Desktop" $null
Try-Winget-Install "Postman.Postman" "Postman" $null
Try-Winget-Install "7zip.7zip" "7-Zip" $null

Write-Title "Setting up WSL2 + Ubuntu"
Ensure-WSL

Bootstrap-Ubuntu
Ensure-DevFolders-WSL

Verify-Windows
Verify-Ubuntu

Write-Title "Done"
Write-Host "Next steps:"
Write-Host "1) Keep projects in WSL:  ~/dev/projects"
Write-Host "2) From Ubuntu: cd ~/dev/projects"
Write-Host "3) For Docker in WSL: Docker Desktop -> Settings -> Resources -> WSL Integration -> enable Ubuntu"
