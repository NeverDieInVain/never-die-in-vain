@echo off
setlocal
rem Start normal NDIV with animated comms for this process only.
set "NDIV_ANIMATED_COMMS=1"
call "%~dp0..\..\Play.bat"
endlocal
