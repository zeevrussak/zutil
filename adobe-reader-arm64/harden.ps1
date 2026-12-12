<#
.SYNOPSIS
  De-bloats an installed Adobe Acrobat Reader (classic desktop build):
  disables the updater service + scheduled task, locks upsell/cloud/AI features
  via Adobe's admin policy key, and turns the Office PDFMaker COM add-ins off.

.NOTES
  Self-elevates (UAC) when not run as admin. Changes are logged to
  %TEMP%\adobe-reader-arm64-harden.log.
  Run again after every Reader upgrade — upgrades re-enable the machinery.
#>

# --- self-elevate --------------------------------------------------------------
$isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()
           ).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $isAdmin) {
    Start-Process powershell.exe "-NoProfile -ExecutionPolicy Bypass -File `"$PSCommandPath`"" -Verb RunAs
    exit
}

$ErrorActionPreference = 'Continue'
$logPath = Join-Path $env:TEMP 'adobe-reader-arm64-harden.log'
Start-Transcript -Path $logPath -Force

# 1. Updater service (Adobe Acrobat Update Service)
Set-Service -Name 'AdobeARMservice' -StartupType Disabled -ErrorAction SilentlyContinue
Stop-Service  -Name 'AdobeARMservice' -Force               -ErrorAction SilentlyContinue
Get-Service AdobeARMservice | Format-Table Name, Status, StartType -AutoSize

# 2. Updater scheduled task
Get-ScheduledTask -TaskName 'Adobe Acrobat Update Task' -ErrorAction SilentlyContinue |
    Disable-ScheduledTask | Format-Table TaskName, State -AutoSize

# 3. FeatureLockDown policy locks (Adobe's documented admin-policy key)
$fl = 'HKLM:\SOFTWARE\Policies\Adobe\Adobe Acrobat\DC\FeatureLockDown'
New-Item -Path $fl -Force | Out-Null
$locks = [ordered]@{
    bUpdater                     = 0   # updater permanently off
    bAcroSuppressUpsell          = 1   # no "buy Acrobat Pro" nags
    bToggleWebConnectors         = 1   # no web/cloud connectors
    bToggleAdobeDocumentServices = 1   # no Document Cloud services
    bDisableSharePointFeatures   = 1   # no SharePoint integration
    bEnableGentech               = 0   # no AI Assistant / generative features
}
foreach ($k in $locks.Keys) {
    New-ItemProperty -Path $fl -Name $k -Value $locks[$k] -PropertyType DWord -Force | Out-Null
}
Get-ItemProperty $fl | Select-Object $locks.Keys | Format-List

# 4. Office PDFMaker COM add-ins -> LoadBehavior 0 (machine + user hives)
foreach ($hive in 'HKLM:\SOFTWARE\Microsoft\Office',
                  'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Office',
                  'HKCU:\SOFTWARE\Microsoft\Office') {
    foreach ($app in 'Excel', 'PowerPoint', 'Word') {
        $addin = Join-Path $hive "$app\Addins\PDFMaker.OfficeAddin"
        if (Test-Path $addin) {
            Set-ItemProperty -Path $addin -Name 'LoadBehavior' -Value 0 -Force
            Write-Host "Disabled add-in: $addin"
        }
    }
}

# 5. No in-product marketing pane at launch (per-user)
New-Item -Path 'HKCU:\Software\Adobe\Adobe Acrobat\DC\IPM' -Force | Out-Null
New-ItemProperty -Path 'HKCU:\Software\Adobe\Adobe Acrobat\DC\IPM' -Name 'bShowMsgAtLaunch' `
    -Value 0 -PropertyType DWord -Force | Out-Null

# 6. Report any Adobe autostart entries left behind in Run keys
foreach ($p in 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Run',
               'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Run',
               'HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Run') {
    if (Test-Path $p) {
        (Get-ItemProperty $p).PSObject.Properties |
            Where-Object { $_.Name -match 'Adobe|Acrobat' } |
            ForEach-Object { Write-Warning "Autostart entry still present: ${p} -> $($_.Name)" }
    }
}

Stop-Transcript
Write-Host "Done. Log: $logPath"
