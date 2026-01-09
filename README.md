# Windows Dev Setup (PowerShell + WSL)

This repo contains a reusable PowerShell script that sets up a Windows dev machine + WSL Ubuntu dev environment.

## What it installs (Windows)
- Windows Terminal, Git, GitHub CLI
- VS Code, Cursor, IntelliJ IDEA Community
- Visual Studio 2022 Community, Unity Hub
- Node LTS, Python 3.12, Java JDK 21
- Docker Desktop, Postman, 7-Zip

## What it installs (WSL Ubuntu)
- build-essential, curl, git, python3-venv, etc.
- nvm + Node LTS, pnpm
- Creates `~/dev/{projects,experiments,learning,archive}`

## Run
1. Open **PowerShell as Administrator**
2. Run:

```powershell
Set-ExecutionPolicy -Scope Process Bypass -Force
.\setup-dev.ps1
