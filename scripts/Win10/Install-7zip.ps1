<#
  .SYNOPSIS
  Installs 7-Zip via Chocolatey.

  .DESCRIPTION
  7-Zip (at C:\Program Files\7-Zip\7z.exe) is needed to extract the pywin32
  bdist_wininst installer headlessly in Install-winpy32.ps1 — nothing else in
  this lab provided it, so that step used to fail. choco is already installed and
  on PATH by this point (common_windows reboots after installing it).
#>

Set-StrictMode -Version Latest

$p = Start-Process -FilePath "choco.exe" `
  -ArgumentList "install","7zip.install","-y","--limit-output","--no-progress" `
  -NoNewWindow -PassThru -Wait

if ($p.ExitCode -ne 0) {
  Write-Host "[!] 7-Zip install failed (choco exit $($p.ExitCode))."
  Exit $p.ExitCode
}

$sevenZip = 'C:\Program Files\7-Zip\7z.exe'
if (-not (Test-Path $sevenZip)) {
  Write-Host "[!] choco reported success but $sevenZip is missing."
  Exit 1
}
Write-Host "[+] 7-Zip installed: $sevenZip"
Exit 0
