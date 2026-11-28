<#
  .SYNOPSIS
  Extracts and installs pywin32 build 221 for Python 2.6 (required by
  DanderSpritz / FuzzBunch).

  .DESCRIPTION
  Author: Francisco Donoso (@francisckrs)
  License: MIT
  (Upstream filename says "winpy32"; it actually installs pywin32, not WinPython.)

  Lab fixes:
  - Call 7-Zip by its full path with the & operator. The old
    `cmd /c "C:\Program Files\7-Zip\7z.exe" ...` lost its quotes by the time cmd
    saw it -> "'C:\Program' is not recognized". 7-Zip is installed just before
    this by Install-7zip.ps1 (nothing else provided it).
  - Use C:\Python26\python.exe explicitly: Python 2.6 was installed moments ago
    and its PATH entry (set via setx) is not visible in this WinRM session yet,
    so bare `python` is not found.
#>

Set-StrictMode -Version Latest

# Use TLS 1.2 which is required by sourceforge
[System.Net.ServicePointManager]::SecurityProtocol = [System.Net.SecurityProtocolType]::Tls12

$pywin32  = 'C:\Windows\Temp\pywin32-py2.6.exe'
$sevenZip = 'C:\Program Files\7-Zip\7z.exe'
$python   = 'C:\Python26\python.exe'
$extract  = 'C:\Windows\Temp\winpy'
$site     = 'C:\Python26\Lib\site-packages'

Try
{
  # Use a pre-staged copy (tools CD) if present, otherwise download it.
  if (-not (Test-Path $pywin32)) {
    (New-Object System.Net.WebClient).DownloadFile('https://jaist.dl.sourceforge.net/project/pywin32/pywin32/Build%20221/pywin32-221.win32-py2.6.exe', $pywin32)
  }

  if (-not (Test-Path $sevenZip)) { throw "7-Zip not found at $sevenZip (Install-7zip.ps1 runs first)." }
  if (-not (Test-Path $python))   { throw "Python not found at $python (Install-python.ps1 runs first)." }

  # pywin32-221 is a bdist_wininst exe (a zip with an exe stub); 7-Zip extracts
  # its PLATLIB\ and SCRIPTS\ trees. Full path + & so the spaces are safe.
  & $sevenZip x $pywin32 "-o$extract" -y
  if ($LASTEXITCODE -ne 0) { throw "7-Zip extraction failed (exit $LASTEXITCODE)." }

  if (-not (Test-Path "$extract\PLATLIB")) { throw "Extraction produced no PLATLIB under $extract." }

  Copy-Item "$extract\PLATLIB\*" -Destination $site -Recurse -Force
  Copy-Item "$extract\SCRIPTS\*" -Destination $site -Recurse -Force

  # Run pywin32's post-install step with the explicit python path.
  & $python "$site\pywin32_postinstall.py" -install
  if ($LASTEXITCODE -ne 0) { throw "pywin32_postinstall.py failed (exit $LASTEXITCODE)." }

  Write-Host "[+] pywin32 installed into $site"
}
Catch
{
  Write-Error "Could not install pywin32. Exiting..."
  Write-Host $_.Exception | Format-List -Force
  Exit 1
}
