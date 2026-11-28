@echo off
rem ---------------------------------------------------------------------------
rem PowerShell 5.1 bootstrap, run from the tools CD at first logon. Modern
rem ansible.windows needs PS 5.1 -> WMF 5.1 -> .NET 4.5.2.
rem
rem On Windows 7 RTM, WMF 5.1 is "not applicable" until SP1 is installed AND the
rem box has rebooted, so RTM takes a TWO-PHASE path:
rem   phase 1 (this script): stage installers to C:, arm a RunOnce for phase 2,
rem            install SP1, reboot.
rem   phase 2 (bootstrap-ps5-phase2.cmd, via that RunOnce after the SP1 reboot):
rem            install .NET 4.5.2 + WMF 5.1, reboot -> PS 5.1.
rem A box already at SP1 (Server 2008 R2 SP1) skips SP1 and runs phase 2 inline.
rem
rem Installers are copied to a persistent local dir (C:\dsz-bootstrap) so phase 2
rem needs neither the CD drive letter nor it staying the same across the reboot,
rem and the files survive the SP1 reboot regardless of temp policy. %~dp0 = CD.
rem ---------------------------------------------------------------------------
setlocal
rem A dedicated dir (NOT C:\Windows\Temp, which a policy or SP1's own servicing
rem could clear) so the staged installers + phase-2 script reliably survive the
rem SP1 reboot for the RunOnce to pick up.
set "T=C:\dsz-bootstrap"
if not exist "%T%" mkdir "%T%"

echo [bootstrap] Staging installers to %T% ...
copy /y "%~dp0NDP452-KB2901907-x86-x64-AllOS-ENU.exe" "%T%\" >nul
copy /y "%~dp0Win7AndW2K8R2-KB3191566-x64.msu" "%T%\" >nul
copy /y "%~dp0bootstrap-ps5-phase2.cmd" "%T%\" >nul

rem Already Service Pack 1? (Win7 SP1 or Server 2008 R2 SP1 report it here.)
reg query "HKLM\SOFTWARE\Microsoft\Windows NT\CurrentVersion" /v CSDVersion 2>nul | find "Service Pack 1" >nul
if not errorlevel 1 goto havesp1

echo [bootstrap] Windows 7 RTM detected - installing SP1 first (phase 1 of 2).
echo [bootstrap] A progress window appears; this takes ~30-40 min, then the box
echo [bootstrap] reboots and PowerShell 5.1 installs automatically.
reg add "HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\RunOnce" /v DszPs5Phase2 /t REG_SZ /d "%T%\bootstrap-ps5-phase2.cmd" /f >nul
rem /unattend = unattended WITH a progress window (vs /quiet = no UI), so the
rem console is not sitting apparently-idle. /log writes a log to confirm against.
rem NOTE on prerequisites (e.g. KB2533552): a clean RTM eval installs SP1 without
rem them, and pre-installing one can leave a pending reboot that makes SP1 refuse
rem - so we do NOT pre-install prereqs. If SP1 ever fails citing a prerequisite,
rem sp1-install.log says so and the prereq can be added then.
echo [bootstrap] Installing Windows 7 SP1 (progress window; ~30-40 min) ...
start /wait "" "%~dp0windows6.1-KB976932-X64.exe" /unattend /norestart /log:%T%\sp1-install.log
set "SP1RC=%ERRORLEVEL%"
echo [bootstrap] SP1 installer exit code: %SP1RC% (0 or 3010 = success; log: %T%\sp1-install.log).
echo [bootstrap] Rebooting to finalise SP1 (this boot is slow) ...
shutdown /r /t 30 /c "Finalising Windows 7 SP1 (phase 1 of 2)"
goto end

:havesp1
echo [bootstrap] SP1 already present - installing PowerShell 5.1 now.
call "%T%\bootstrap-ps5-phase2.cmd"

:end
endlocal
