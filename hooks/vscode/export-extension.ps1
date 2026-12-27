$ErrorActionPreference = 'Stop'

if (-not (Get-Command code -ErrorAction SilentlyContinue)) {
    exit 0
}

$sourceDir = (chezmoi source-path).Trim()
$repoRoot  = (git -C $sourceDir rev-parse --show-toplevel).Trim()
$extFile   = Join-Path $repoRoot 'configs\vscode\extensions.txt'

$current = @(& code --list-extensions | ForEach-Object { $_.Trim() } | Where-Object { $_ } | Sort-Object -Unique)

if ($current.Count -eq 0) {
    exit 0
}

$newContent = ($current -join "`r`n") + "`r`n"
$oldContent = if (Test-Path -LiteralPath $extFile) { [System.IO.File]::ReadAllText($extFile) } else { '' }

if ($newContent -ne $oldContent) {
    New-Item -ItemType Directory -Force -Path (Split-Path -Parent $extFile) | Out-Null
    [System.IO.File]::WriteAllText($extFile, $newContent, [System.Text.UTF8Encoding]::new($false))
    Write-Host "Updated configs/vscode/extensions.txt ($($current.Count) extensions)."

    git -C $repoRoot add -- 'configs/vscode/extensions.txt'
    git -C $repoRoot diff --cached --quiet -- 'configs/vscode/extensions.txt'
    if ($LASTEXITCODE -ne 0) {
        git -C $repoRoot commit -m 'Update VS Code extensions' -- 'configs/vscode/extensions.txt'
    }
}