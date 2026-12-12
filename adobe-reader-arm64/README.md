# Adobe Reader on Windows ARM64, without the bloat

One-shot install + de-bloat for Adobe Acrobat Reader on Windows-on-ARM machines
(Surface Pro / Laptop, Snapdragon X Copilot+ PCs, etc.).

```powershell
# from an ordinary (non-elevated) PowerShell, in this folder:
.\install.ps1
```

That's it. It installs Reader from the Microsoft Store channel (which serves the
correct architecture on ARM), verifies the installed binary, then `harden.ps1`
self-elevates via UAC and strips the background machinery.

## Why this exists

- **Adobe has never shipped a native ARM64 Reader.** They promised one at
  Snapdragon Summit (Nov 2022); as of late 2026 the winget package
  `Adobe.Acrobat.Reader.64-bit` still ships an x64-only installer, so
  `winget install --architecture arm64` fails with "no matching installer".
- **The x64 build is the one to avoid on ARM.** Its desktop installer had a bug
  that clobbered the ARM64 VC++ redistributable and could break Windows
  ([PSA](https://www.reddit.com/r/Intune/comments/1onodfl/psa_windows_11_arm64_broken_by_acrobat_64bit)).
  Patched since — but emulated x64 offers nothing over emulated x86 anyway.
- **Adobe's own guidance for ARM PCs is the 32-bit build.**
- **The Microsoft Store channel gets this right**: on ARM64 devices it serves the
  32-bit package. `install.ps1` verifies this by reading the PE header of the
  installed `AcroRd32.exe` and warns if you somehow ended up with x64.

## What the de-bloat pass does

| Item | Action |
|------|--------|
| `AdobeARMservice` (Adobe Acrobat Update Service) | stopped + startup type Disabled |
| Scheduled task `Adobe Acrobat Update Task` | disabled |
| `HKLM\SOFTWARE\Policies\Adobe\Adobe Acrobat\DC\FeatureLockDown` | `bUpdater=0`, `bAcroSuppressUpsell=1` (no Pro upsells), `bToggleWebConnectors=1`, `bToggleAdobeDocumentServices=1` (no Document Cloud), `bDisableSharePointFeatures=1`, `bEnableGentech=0` (AI Assistant off) |
| Office PDFMaker COM add-ins (Excel/PowerPoint/Word, machine + user hives) | `LoadBehavior=0` — no "Convert to PDF" ribbon |
| In-product marketing pane | `HKCU\...\Adobe Acrobat\DC\IPM\bShowMsgAtLaunch=0` |

Unknown policy names are harmless — Adobe's admin templates simply ignore
values they don't recognize. Everything is logged to
`%TEMP%\adobe-reader-arm64-harden.log`.

Notes:

- The MSIX package that appears alongside (`AdobeAcrobatReaderCoreApp`) is a
  code-less 4-file Store-listing stub (block map + manifest, zero binaries).
  Leave it — it's the Store's plumbing for the listing, with no runtime footprint.
- "Acrobat Elements" (the right-click shell handler) is deliberately not touched.
  Delete its registration manually if it bothers you.

## Updating Reader

With the updater machinery disabled (that's the point), Reader will **not**
self-update. When you want to patch it:

```powershell
winget upgrade XPDP273C0XHQH2 -s msstore
# then re-apply the de-bloat — upgrades re-enable the service/task:
.\harden.ps1
```

## Reverting

```powershell
Set-Service AdobeARMservice -StartupType Automatic; Start-Service AdobeARMservice
Enable-ScheduledTask -TaskName 'Adobe Acrobat Update Task'
# re-enable the Office add-ins: set LoadBehavior back to 3
Remove-Item 'HKLM:\SOFTWARE\Policies\Adobe\Adobe Acrobat' -Recurse   # drops all policy locks
```

Tested on: Windows 11 ARM64 (build 26300), winget 1.30.x, Reader 26.003.x.
