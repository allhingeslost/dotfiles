$ErrorActionPreference = 'Stop'

$vsRoot = Join-Path $env:LOCALAPPDATA 'Microsoft\VisualStudio'
if (-not (Test-Path -LiteralPath $vsRoot)) { exit 0 }

$vsSettings = Get-ChildItem -LiteralPath $vsRoot -Directory |
    Where-Object { $_.Name -match '^\d+\.0_[0-9a-f]{8}$' } |
    ForEach-Object { Join-Path $_.FullName 'settings.json' } |
    Where-Object { Test-Path -LiteralPath $_ } |
    Sort-Object { (Get-Item $_).LastWriteTimeUtc } -Descending |
    Select-Object -First 1

if (-not $vsSettings) { exit 0 }

$raw = [System.IO.File]::ReadAllText($vsSettings)
if ([string]::IsNullOrWhiteSpace($raw)) { exit 0 }

$json = $raw | ConvertFrom-Json
if (-not $json) { exit 0 }

$json.PSObject.Properties.Remove('environment.security.trust.locations')
$newContent = ($json | ConvertTo-Json -Depth 20) + "`r`n"

$sourceDir = (chezmoi source-path).Trim()
$repoRoot  = (git -C $sourceDir rev-parse --show-toplevel).Trim()
$destFile  = Join-Path $repoRoot 'configs\visualstudio\settings.json'
$oldContent = if (Test-Path -LiteralPath $destFile) { [System.IO.File]::ReadAllText($destFile) } else { '' }

if ($newContent -ne $oldContent) {
    New-Item -ItemType Directory -Force -Path (Split-Path -Parent $destFile) | Out-Null
    [System.IO.File]::WriteAllText($destFile, $newContent, [System.Text.UTF8Encoding]::new($false))
    Write-Host "Updated configs/visualstudio/settings.json."

    git -C $repoRoot add -- 'configs/visualstudio/settings.json'
    git -C $repoRoot diff --cached --quiet -- 'configs/visualstudio/settings.json'
    if ($LASTEXITCODE -ne 0) {
        git -C $repoRoot commit -m 'Update Visual Studio settings' -- 'configs/visualstudio/settings.json'
    }
}