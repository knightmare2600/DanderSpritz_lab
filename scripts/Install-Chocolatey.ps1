<#
  .SYNOPSIS
  Installs Chocolatey from the Internet.

  .DESCRIPTION
  Author: Dane Stuckey (@cryps1s)
  License: MIT

  Performs a standard chocolatey installation from the Internet.

  .NOTES
  Modified for the Proxmox/Ansible DanderSpritz lab (behaviour change, with the
  reasons, so it is not silently reverted):

  1. Force TLS 1.2 before the download. The Chocolatey community repository
     requires TLS 1.2; on Win7 / Server 2008 R2 the .NET WebClient negotiates
     TLS 1.0 by default, so the install.ps1 download fails outright.

  2. Pin Chocolatey CLI v1.4.0 (the last 1.x). v2.0.0+ requires .NET Framework
     4.8; the lab boxes have 4.5.2 (Win7 / 2008 R2) or 4.7.2 (Win10 1809 LTSC),
     both below 4.8, so the default (latest) install pulls v2 and refuses. v1.x
     needs only .NET 4.0+. The official install.ps1 honours these env vars.

  3. FAIL (exit 1) if choco.exe is not present afterwards. The original forced
     "exit 0" unconditionally, which masked a failed install and only surfaced
     much later as a baffling "choco.exe: The system cannot find the file
     specified" in the KB / tool installers that call choco.
#>

Set-StrictMode -Version Latest

# (1) The community repo requires TLS 1.2; Win7 / 2008 R2 default to TLS 1.0.
$tls12 = [Net.SecurityProtocolType]::Tls12
[Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor $tls12

# (2) Pin a 1.x CLI (v2+ needs .NET 4.8, absent on these boxes).
$env:chocolateyVersion = '1.4.0'
$env:chocolateyUseWindowsCompression = 'true'

# Install Chocolatey.
Invoke-Expression ((New-Object System.Net.WebClient).DownloadString('https://community.chocolatey.org/install.ps1'))

# (3) Verify, and fail loudly if it did not install.
$choco = Join-Path $env:ProgramData 'chocolatey\bin\choco.exe'
if (-not (Test-Path $choco)) {
  Write-Host "[!] Chocolatey did not install (choco.exe not found at $choco)."
  Exit 1
}
Write-Host "[+] Chocolatey installed: $choco"
Exit 0
