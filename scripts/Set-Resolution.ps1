<#
  .SYNOPSIS
  Set the primary display to 1280x960 (32-bit).

  .DESCRIPTION
  Best-effort: if the virtual display adapter does not offer the mode,
  ChangeDisplaySettings returns non-zero and we leave the current mode (the
  resolution is cosmetic, not required by the lab). If it never takes, bump the
  VM's display adapter / memory on the Proxmox side.
#>

$width = 1280
$height = 960
$bpp = 32

Add-Type @"
using System;
using System.Runtime.InteropServices;
public class DisplayTools {
  [DllImport("user32.dll", CharSet = CharSet.Ansi)]
  public static extern int ChangeDisplaySettings(ref DEVMODE devMode, int flags);
  [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Ansi)]
  public struct DEVMODE {
    [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 32)] public string dmDeviceName;
    public ushort dmSpecVersion;
    public ushort dmDriverVersion;
    public ushort dmSize;
    public ushort dmDriverExtra;
    public uint dmFields;
    public int dmPositionX;
    public int dmPositionY;
    public uint dmDisplayOrientation;
    public uint dmDisplayFixedOutput;
    public short dmColor;
    public short dmDuplex;
    public short dmYResolution;
    public short dmTTOption;
    public short dmCollate;
    [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 32)] public string dmFormName;
    public ushort dmLogPixels;
    public uint dmBitsPerPel;
    public uint dmPelsWidth;
    public uint dmPelsHeight;
    public uint dmDisplayFlags;
    public uint dmDisplayFrequency;
    public uint dmICMMethod;
    public uint dmICMIntent;
    public uint dmMediaType;
    public uint dmDitherType;
    public uint dmReserved1;
    public uint dmReserved2;
    public uint dmPanningWidth;
    public uint dmPanningHeight;
  }
}
"@

$dm = New-Object DisplayTools+DEVMODE
$dm.dmDeviceName = ""
$dm.dmFormName = ""
$dm.dmSize = [System.Runtime.InteropServices.Marshal]::SizeOf($dm)
$dm.dmPelsWidth = $width
$dm.dmPelsHeight = $height
$dm.dmBitsPerPel = $bpp
# DM_BITSPERPEL (0x40000) | DM_PELSWIDTH (0x80000) | DM_PELSHEIGHT (0x100000)
$dm.dmFields = 0x40000 -bor 0x80000 -bor 0x100000

$ret = [DisplayTools]::ChangeDisplaySettings([ref]$dm, 0)
if ($ret -eq 0) {
  Write-Host "[+] Display set to ${width}x${height}."
} else {
  Write-Host "[!] Could not set ${width}x${height} (ChangeDisplaySettings returned $ret); left as-is."
}
Exit 0
