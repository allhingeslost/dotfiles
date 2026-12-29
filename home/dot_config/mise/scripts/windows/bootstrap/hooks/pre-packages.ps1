param(
  [switch]$InstallWinGet
)

$ErrorActionPreference = 'Stop'

function Install-WinGet {
  $ProgressPreference = 'SilentlyContinue'

  $workDir = Join-Path $env:TEMP 'winget-install'
  $depsDir = Join-Path $workDir 'deps'
  New-Item -ItemType Directory -Force -Path $depsDir | Out-Null

  try {
    $release = Invoke-RestMethod -Uri 'https://api.github.com/repos/microsoft/winget-cli/releases/latest'
    $bundle  = $release.assets | Where-Object { $_.name -like 'Microsoft.DesktopAppInstaller_*.msixbundle' } | Select-Object -First 1
    $deps    = $release.assets | Where-Object { $_.name -eq 'DesktopAppInstaller_Dependencies.zip' } | Select-Object -First 1
    $license = $release.assets | Where-Object { $_.name -like '*_License1.xml' } | Select-Object -First 1

    if (-not $bundle -or -not $deps -or -not $license) {
      throw 'Could not find all required WinGet release assets.'
    }

    $bundlePath  = Join-Path $workDir $bundle.name
    $depsZipPath = Join-Path $workDir $deps.name
    $licensePath = Join-Path $workDir $license.name

    Invoke-WebRequest -Uri $bundle.browser_download_url  -OutFile $bundlePath
    Invoke-WebRequest -Uri $deps.browser_download_url    -OutFile $depsZipPath
    Invoke-WebRequest -Uri $license.browser_download_url -OutFile $licensePath

    Expand-Archive -Path $depsZipPath -DestinationPath $depsDir -Force

    foreach ($arch in 'x86', 'x64') {
      $archDir = Join-Path $depsDir $arch
      if (Test-Path $archDir) {
        Get-ChildItem -Path $archDir -File |
          Where-Object { $_.Extension -in '.appx', '.msix' } |
          ForEach-Object { Add-AppxPackage -Path $_.FullName }
      }
    }

    Add-AppxProvisionedPackage -Online -PackagePath $bundlePath -LicensePath $licensePath | Out-Null

    if (Get-Command winget -ErrorAction SilentlyContinue) {
      winget source update
    }
  } finally {
    Remove-Item -Recurse -Force $workDir -ErrorAction SilentlyContinue
  }
}

# Elevated child mode: only install WinGet and exit
if ($InstallWinGet) {
  Install-WinGet
  exit 0
}

$isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)

# 1. Install WinGet (auto-elevates with UAC if missing)
if (-not (Get-Command winget -ErrorAction SilentlyContinue)) {
  if ($isAdmin) {
    Install-WinGet
  } else {
    $proc = Start-Process powershell -Verb RunAs -Wait -PassThru -ArgumentList `
      '-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', "`"$PSCommandPath`"", '-InstallWinGet'
    if ($proc.ExitCode -ne 0) {
      throw "WinGet install exited with code $($proc.ExitCode)."
    }
  }
}

# 2. Install Scoop (non-admin only)
if (-not (Get-Command scoop -ErrorAction SilentlyContinue) -and -not (Test-Path "$env:USERPROFILE\scoop\shims\scoop.cmd")) {
  if ($isAdmin) {
    Write-Warning 'Skipping Scoop install because this terminal is elevated. Re-run mise bootstrap non-admin to install Scoop.'
  } else {
    Set-ExecutionPolicy -ExecutionPolicy RemoteSigned -Scope CurrentUser -Force
    Invoke-RestMethod -Uri https://get.scoop.sh | Invoke-Expression
    scoop install git
    scoop update
  }
}