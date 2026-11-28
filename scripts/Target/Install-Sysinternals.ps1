<#
  .SYNOPSIS
  Place the vendored Sysinternals tools into the operator tools folder.

  .DESCRIPTION
  Author: Dane Stuckey (@cryps1s) / Francisco Donoso (@francisckrs); reworked for
  the Proxmox/Ansible lab. Replaces the choco "sysinternals" suite: copies the
  vendored Sysinternals tools (staged to C:\Windows\Temp) into the user's desktop
  tools folder, accepts the Sysinternals EULA registry-wide so they launch
  without the first-run prompt, and drops a shortcut to the folder.
#>

Set-StrictMode -Version Latest

$dest = Join-Path $env:USERPROFILE 'Desktop\tools'
New-Item -ItemType Directory -Path $dest -Force | Out-Null

# Accept the Sysinternals EULA so the tools launch without the first-run dialog.
$eula = 'HKCU:\Software\Sysinternals'
New-Item -Path $eula -Force | Out-Null
Set-ItemProperty -Path $eula -Name 'EulaAccepted' -Value 1

# Copy whatever Sysinternals tools were staged to Temp.
$copied = 0
foreach ($t in @('procexp64.exe', 'Sysmon64.exe', 'Autologon64.exe')) {
  $src = Join-Path 'C:\Windows\Temp' $t
  if (Test-Path $src) { Copy-Item $src -Destination $dest -Force; $copied++ }
}

Try {
  $sh = New-Object -ComObject WScript.Shell
  $lnk = $sh.CreateShortcut((Join-Path $dest 'Sysinternals.lnk'))
  $lnk.TargetPath = $dest
  $lnk.Save()
} Catch {
  Write-Host 'Could not create the Sysinternals shortcut. Not critical.'
}

Write-Host "[+] Staged $copied Sysinternals tool(s) into $dest"
Exit 0
