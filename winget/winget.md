## 1. Download

From [microsoft/winget-cli releases](https://github.com/microsoft/winget-cli/releases), download:
- `DesktopAppInstaller_Dependencies.zip`
- `*_License1.xml`
- `Microsoft.DesktopAppInstaller_*.msixbundle`

## 2. Stage Files

1. Extract `DesktopAppInstaller_Dependencies.zip`.
2. Move all files from `x86\` and `x64\`, plus the `.msixbundle` and `*_License1.xml`, into one folder.
3. Open **PowerShell (Admin)** and `cd` into that folder.

## 3. Install Dependencies

```powershell
# Visual C++ Libraries
Add-AppxPackage Microsoft.VCLibs.140.00_14.0.*_x86.appx
Add-AppxPackage Microsoft.VCLibs.140.00_14.0.*_x64.appx
Add-AppxPackage Microsoft.VCLibs.140.00.UWPDesktop_14.0.*_x86.appx
Add-AppxPackage Microsoft.VCLibs.140.00.UWPDesktop_14.0.*_x64.appx

# Windows App Runtime
Add-AppxPackage Microsoft.WindowsAppRuntime.1.8_*_x86.appx
Add-AppxPackage Microsoft.WindowsAppRuntime.1.8_*_x64.appx
```

## 4. Install WinGet

```powershell
Add-AppxProvisionedPackage -Online -PackagePath Microsoft.DesktopAppInstaller_*.msixbundle -LicensePath *_License1.xml
```

## 5. Verify

Open a **new** terminal and run:

```powershell
winget --version
```

## 6. Update Sources

```powershell
winget source update
```

## 7. Import Packages

Unattended install (auto-accepts prompts and continues if a package is missing):

```powershell
winget import -i winget.json --accept-package-agreements --accept-source-agreements --ignore-unavailable
```

## 8. Verify

```powershell
winget list
```