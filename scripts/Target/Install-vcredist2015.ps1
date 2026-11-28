<#
  .SYNOPSIS
  Installs the Visual C++ 2015-2022 x64 redistributable.

  .DESCRIPTION
  Replaces the old Chocolatey vcredist2015 package. Uses a pre-staged copy
  (C:\Windows\Temp\VC_redist.x64.exe, put there by the target role from tools/)
  if present, otherwise downloads it, then installs it quietly. On Win7 this
  needs the Universal CRT (KB2999226) already present, which the bootstrap
  installs. If a very recent build refuses on Win7, pin an older 14.3x build in
  group_vars/all.yml (vcredist_url) and re-vendor.
#>

Set-StrictMode -Version Latest

$tls12 = [System.Net.SecurityProtocolType]::Tls12
[System.Net.ServicePointManager]::SecurityProtocol = [System.Net.ServicePointManager]::SecurityProtocol -bor $tls12

$exe = 'C:\Windows\Temp\VC_redist.x64.exe'
$url = 'https://download.visualstudio.microsoft.com/download/pr/6f02464a-5e9b-486d-a506-c99a17db9a83/8995548DFFFCDE7C49987029C764355612BA6850EE09A7B6F0FDDC85BDC5C280/VC_redist.x64.exe'

if (-not (Test-Path $exe)) {
  Write-Host "Downloading $url"
  (New-Object System.Net.WebClient).DownloadFile($url, $exe)
}

$p = Start-Process -FilePath $exe -ArgumentList '/install', '/quiet', '/norestart' -Wait -PassThru
$rc = $p.ExitCode

# 0 = installed, 3010 = installed (reboot needed), 1638 = a newer version is
# already present (both treated as success).
if ($rc -notin 0, 3010, 1638) {
  Write-Host "[!] VC++ redistributable install failed (exit $rc). On Win7 a very"
  Write-Host "    recent build can refuse with an OS-unsupported error - pin an"
  Write-Host "    older 14.3x build in vcredist_url if so."
  Exit $rc
}

Write-Host "[+] VC++ 2015-2022 redistributable installed (exit $rc)."
Exit 0
