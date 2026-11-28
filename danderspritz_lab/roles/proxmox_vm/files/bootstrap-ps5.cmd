@echo off
rem ---------------------------------------------------------------------------
rem PowerShell 5.1 bootstrap for a cold Windows 7 / Server 2008 R2 box, run from
rem the tools CD at first logon. Modern ansible.windows needs PS 5.1 -> WMF 5.1
rem -> .NET 4.5.2, and on Win7 RTM, SP1 first.
rem
rem STATE MACHINE, ONE INSTALLER PER BOOT: each servicing step is installed with
rem a progress UI but no prompts, then the box REBOOTS before the next step. This
rem avoids the pending-reboot deadlock you get cramming /norestart installs back
rem to back (the next installer refuses while a reboot is pending). A few extra
rem reboots are fine. Progress is driven by %T%\step.txt and re-armed via RunOnce
rem (which auto-clears after each run, so we re-add it each boot).
rem
rem Steps:  1 = Win7 SP1 (skipped if already SP1)  2 = .NET 4.5.2  3 = WMF 5.1
rem         4 = KB2999226  5 = KB3033929  6 = KB3035131  (each skipped if its
rem         .msu is not on this box's CD, so only the Win7 target runs them; the
rem         DC has no KB .msu and falls through). These post-SP1 KBs install here
rem         via wusa BECAUSE wusa refuses to run over WinRM ("access denied"), so
rem         Ansible/choco cannot install them later.
rem On the boot after the last applicable step the box is PowerShell 5.1 and
rem Ansible can manage it.
rem ---------------------------------------------------------------------------
setlocal
set "T=C:\dsz-bootstrap"
if not exist "%T%" mkdir "%T%"

rem First run comes from the CD (%~dp0 = CD): copy installers + this script to a
rem persistent local dir so later boots need neither the CD nor its drive letter.
if not exist "%T%\bootstrap-ps5.cmd" (
  echo [bootstrap] Staging installers to %T% ...
  copy /y "%~dp0NDP452-KB2901907-x86-x64-AllOS-ENU.exe" "%T%\" >nul
  copy /y "%~dp0Win7AndW2K8R2-KB3191566-x64.msu" "%T%\" >nul
  copy /y "%~dp0windows6.1-KB976932-X64.exe" "%T%\" >nul 2>nul
  rem Post-SP1 KBs (target only; absent on the DC CD -> copy is a no-op).
  copy /y "%~dp0Windows6.1-KB2999226-x64.msu" "%T%\" >nul 2>nul
  copy /y "%~dp0Windows6.1-KB3033929-x64.msu" "%T%\" >nul 2>nul
  copy /y "%~dp0Windows6.1-KB3035131-x64.msu" "%T%\" >nul 2>nul
  copy /y "%~dp0bootstrap-ps5.cmd" "%T%\" >nul
)

set "STEP=1"
if exist "%T%\step.txt" set /p STEP=<"%T%\step.txt"

if "%STEP%"=="1" goto step_sp1
if "%STEP%"=="2" goto step_net
if "%STEP%"=="3" goto step_wmf
if "%STEP%"=="4" goto step_kb1
if "%STEP%"=="5" goto step_kb2
if "%STEP%"=="6" goto step_kb3
goto done

:step_sp1
rem Already SP1 (Server 2008 R2 SP1, or a SP1 ISO)? Skip straight to .NET.
reg query "HKLM\SOFTWARE\Microsoft\Windows NT\CurrentVersion" /v CSDVersion 2>nul | find "Service Pack 1" >nul
if not errorlevel 1 goto step_net
echo [bootstrap] Step 1/3: installing Windows 7 SP1 (progress window; ~30-40 min) ...
start /wait "" "%T%\windows6.1-KB976932-X64.exe" /unattend /norestart /log:%T%\sp1.log
> "%T%\step.txt" echo 2
call :arm
echo [bootstrap] SP1 done (log: %T%\sp1.log); rebooting (1/3) ...
shutdown /r /t 20 /c "DanderSpritz lab: SP1 installed, rebooting (1 of 3)"
goto end

:step_net
echo [bootstrap] Step 2/3: installing .NET Framework 4.5.2 (progress window) ...
start /wait "" "%T%\NDP452-KB2901907-x86-x64-AllOS-ENU.exe" /passive /norestart
> "%T%\step.txt" echo 3
call :arm
echo [bootstrap] .NET 4.5.2 done; rebooting (2/3) ...
shutdown /r /t 20 /c "DanderSpritz lab: .NET 4.5.2 installed, rebooting (2 of 3)"
goto end

:step_wmf
echo [bootstrap] Step 3/6: installing WMF 5.1 / PowerShell 5.1 (silent) ...
start /wait "" "wusa.exe" "%T%\Win7AndW2K8R2-KB3191566-x64.msu" /quiet /norestart
> "%T%\step.txt" echo 4
call :arm
echo [bootstrap] WMF 5.1 done; rebooting to activate PowerShell 5.1 (3/6) ...
shutdown /r /t 20 /c "DanderSpritz lab: WMF 5.1 installed, rebooting (3 of 6)"
goto end

rem Post-SP1 KBs. Each is skipped (goto next) if its .msu is not on this box
rem (the DC has none). wusa works here because this runs on the console at first
rem logon, not over WinRM. Reboot after each to avoid a pending-reboot deadlock.
:step_kb1
set "M=%T%\Windows6.1-KB2999226-x64.msu"
if not exist "%M%" goto step_kb2
echo [bootstrap] Step 4/6: installing KB2999226 (Universal C Runtime) ...
start /wait "" "wusa.exe" "%M%" /quiet /norestart
> "%T%\step.txt" echo 5
call :arm
echo [bootstrap] KB2999226 done; rebooting (4/6) ...
shutdown /r /t 20 /c "DanderSpritz lab: KB2999226 installed, rebooting (4 of 6)"
goto end

:step_kb2
set "M=%T%\Windows6.1-KB3033929-x64.msu"
if not exist "%M%" goto step_kb3
echo [bootstrap] Step 5/6: installing KB3033929 (SHA-2 code signing) ...
start /wait "" "wusa.exe" "%M%" /quiet /norestart
> "%T%\step.txt" echo 6
call :arm
echo [bootstrap] KB3033929 done; rebooting (5/6) ...
shutdown /r /t 20 /c "DanderSpritz lab: KB3033929 installed, rebooting (5 of 6)"
goto end

:step_kb3
set "M=%T%\Windows6.1-KB3035131-x64.msu"
if not exist "%M%" goto done
echo [bootstrap] Step 6/6: installing KB3035131 ...
start /wait "" "wusa.exe" "%M%" /quiet /norestart
> "%T%\step.txt" echo 7
call :arm
echo [bootstrap] KB3035131 done; final reboot (6/6) ...
shutdown /r /t 20 /c "DanderSpritz lab: KB3035131 installed, final reboot (6 of 6)"
goto end

:done
echo [bootstrap] PowerShell 5.1 bootstrap complete.
reg delete "HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\RunOnce" /v DszPs5 /f >nul 2>nul
goto end

rem Re-arm this script to run again at the next logon (RunOnce self-clears).
:arm
reg add "HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\RunOnce" /v DszPs5 /t REG_SZ /d "%T%\bootstrap-ps5.cmd" /f >nul
exit /b 0

:end
endlocal
