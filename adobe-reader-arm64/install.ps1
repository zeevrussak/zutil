<#
.SYNOPSIS
  Installs Adobe Acrobat Reader on Windows ARM64 from the Microsoft Store
  channel (which serves the 32-bit build Adobe recommends for ARM machines),
  verifies the installed binary's architecture, then applies the de-bloat
  pass by invoking harden.ps1 (which self-elevates via UAC).

.NOTES
  Tested on: Windows 11 ARM64 (build 26300), winget 1.30.x, Reader 26.003.x
#>

$ErrorActionPreference = 'Stop'

# --- 1. winget present? ------------------------------------------------------
if (-not (Get-Command winget -ErrorAction SilentlyContinue)) {
    throw "winget not found. Install 'App Installer' from the Microsoft Store and retry."
}

# --- 2. Install from the msstore source ---------------------------------------
# XPDP273C0XHQH2 = the official 'Adobe Acrobat Reader' Store listing.
# On ARM64 devices this channel serves the 32-bit build (Adobe/Microsoft fixed
# the Store to stop handing the x64 package to ARM machines).
winget install --id XPDP273C0XHQH2 --source msstore `
    --accept-package-agreements --accept-source-agreements --disable-interactivity
if ($LASTEXITCODE -ne 0) {
    throw "winget install failed (exit $LASTEXITCODE)."
}

# --- 3. Verify what actually landed -------------------------------------------
$exe = Join-Path (${env:ProgramFiles(x86)}) 'Adobe\Acrobat Reader DC\Reader\AcroRd32.exe'
if (-not (Test-Path $exe)) {
    # Store packaging has changed before; fall back to a recursive search.
    $exe = Get-ChildItem (Join-Path (${env:ProgramFiles(x86)}) 'Adobe') `
               -Recurse -Filter 'AcroRd32.exe' -ErrorAction SilentlyContinue |
           Select-Object -First 1 -ExpandProperty FullName
}
if (-not $exe) { throw 'AcroRd32.exe not found after install — check the winget output.' }

# Read the PE header machine field: 0x014c = x86, 0x8664 = x64, 0xAA64 = ARM64
$fs = [IO.File]::OpenRead($exe)
$br = New-Object IO.BinaryReader($fs)
[void]$fs.Seek(0x3C, 'Begin'); $peOff = $br.ReadInt32()
[void]$fs.Seek($peOff, 'Begin'); [void]$br.ReadUInt32()
$machine = $br.ReadUInt16()
$fs.Close()

$arch = switch ($machine) {
    0x014c { 'x86 (32-bit) — correct for Windows ARM64' }
    0x8664 { 'x64 — WARNING: the architecture known to have broken ARM64 machines' }
    0xAA64 { 'ARM64 — native (unexpected, but great)' }
    default { ('unknown (0x{0:X4})' -f $machine) }
}
Write-Host ''
Write-Host "Installed : $exe"
Write-Host "Architecture : $arch"
if ($machine -eq 0x8664) {
    Write-Warning 'You got the x64 build. Consider uninstalling and re-running; ' +
                  'the Store channel normally serves 32-bit on ARM64.'
}

# --- 4. De-bloat (harden.ps1 self-elevates via UAC) ----------------------------
if (Test-Path (Join-Path $PSScriptRoot 'harden.ps1')) {
    & (Join-Path $PSScriptRoot 'harden.ps1')
} else {
    Write-Warning 'harden.ps1 not found next to install.ps1 — skipping the de-bloat pass.'
}
