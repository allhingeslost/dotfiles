# Mise Setup

## Mise Install Windows

### 1. Install Mise

Open **PowerShell (non-admin)** and run (installs to `~\.local\bin` and adds it to your user `Path`):

```powershell
irm https://mise.run/powershell | iex
```

### 2. Verify

Restart PowerShell and run:

```powershell
mise --version
```

### 3. Add Shell Hook

Run **once** to append the activation hook to your PowerShell profile:

```powershell
if (-not (Test-Path $PROFILE.CurrentUserAllHosts)) {
    New-Item -ItemType File -Path $PROFILE.CurrentUserAllHosts -Force | Out-Null
}
Add-Content $PROFILE.CurrentUserAllHosts "`n(&mise activate pwsh) | Out-String | Invoke-Expression"
```

### 4. Reload & Check

Open a new PowerShell window and run:

```powershell
mise doctor
```

---

## Mise Install Ubuntu

### 1. Install Mise

Installs to `~/.local/bin/mise` by default:

```bash
curl -fsSL https://mise.run | sh
```

### 2. Verify

```bash
~/.local/bin/mise --version
```

### 3. Add Shell Hook

Run **once** to append the activation hook to `~/.bashrc`:

```bash
echo 'eval "$(~/.local/bin/mise activate bash)"' >> ~/.bashrc
```

### 4. Reload & Check

Reload your shell and verify:

```bash
source ~/.bashrc
mise doctor
```