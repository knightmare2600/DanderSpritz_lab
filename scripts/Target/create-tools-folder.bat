@echo off
rem Idempotent: a bare "mkdir" returns rc 1 ("already exists") on a re-run, which
rem aborted the target role. Only create the folder if it is not already there.
if not exist "C:\Users\vagrant\Desktop\tools" mkdir "C:\Users\vagrant\Desktop\tools"
