<#
  .SYNOPSIS
  Install Sysmon on the Windows 7 target with the SwiftOnSecurity config.

  .DESCRIPTION
  Author: Francisco Donoso (@Francisckrs); reworked for the Proxmox/Ansible lab.

  Uses the vendored Sysmon64.exe staged to C:\Windows\Temp (not the old choco
  sysinternals suite path), and the staged config at
  C:\lab\scripts\resources\sysmon\sysmonconfig-export.xml (the original
  C:\vagrant\... path was the Vagrant layout and does not exist here). Idempotent:
  reconfigures (-c) if Sysmon is already installed, else installs (-i).
#>

Set-StrictMode -Version Latest

$sysmon = 'C:\Windows\Temp\Sysmon64.exe'
$config = 'C:\lab\scripts\resources\sysmon\sysmonconfig-export.xml'

if (-not (Test-Path $sysmon)) { throw "Sysmon64.exe is not staged at $sysmon." }
if (-not (Test-Path $config)) { throw "Sysmon config not found at $config." }

Write-Host 'Installing Sysmon with the SwiftOnSecurity config...'

if (Get-Service -Name 'Sysmon64' -ErrorAction SilentlyContinue) {
  & $sysmon -accepteula -c $config
} else {
  & $sysmon -accepteula -i $config
}
$rc = $LASTEXITCODE

if ($rc -ne 0) {
  Write-Host "[!] Sysmon returned exit $rc. A build newer than Win7 supports can"
  Write-Host "    fail here - vendor an older Win7-compatible Sysmon if so."
  Exit $rc
}
Write-Host '[+] Sysmon installed/configured.'
Exit 0
