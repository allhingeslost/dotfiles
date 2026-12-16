## 1. Set Execution Policy

Open **PowerShell (non-admin)** and run:

```powershell
Set-ExecutionPolicy -ExecutionPolicy RemoteSigned -Scope CurrentUser
```

## 2. Install Scoop

Installs to `$env:USERPROFILE\scoop` by default:

```powershell
Invoke-RestMethod -Uri https://get.scoop.sh | Invoke-Expression
```

## 3. Verify

```powershell
scoop --version
```

## 4. Post-Install Git

Required for `scoop update` and adding buckets (like `extras`):

```powershell
scoop install git
```

## 5. Ensure Git & Scoop Are Updated

```powershell
scoop install git
scoop update
```

## 6. Import Packages

Automatically restores `config`, adds `buckets`, and installs `apps` (latest versions):

```powershell
scoop import scoop.json
```

## 7. Verify

```powershell
scoop list
scoop bucket list
```