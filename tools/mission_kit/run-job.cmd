@echo off
setlocal DisableDelayedExpansion
if "%~1"=="" (
    echo Usage: run-job.cmd C:\absolute\path\to\request.json [mod_id_to_verify]
    exit /b 2
)
if not exist "%~f1" (
    echo Cannot find request file.
    exit /b 2
)
if not exist "%~dp0..\NDIV.exe" (
    echo Keep MISSION_KIT next to NDIV.exe.
    exit /b 2
)
if exist "%~dp1result.json" (
    echo This job already has a result. Use a new folder.
    exit /b 2
)
set "APPDATA=%~dp1profile"
set "LOCALAPPDATA=%APPDATA%"
set "OPENROUTER_API_KEY="
set "LOAD=--no-mods"
if not "%~2"=="" set "LOAD=--mods=%~2"
start "" /wait /b "%~dp0..\NDIV.exe" --headless --render-thread safe --audio-driver Dummy --fixed-fps 60 --quit-after 300000 -- --mission-kit "--mk-request=%~f1" --auto --loadscreen "%LOAD%"
set "RC=%ERRORLEVEL%"
if not exist "%~dp1result.json" (
    echo No result. Check write_result and the game version.
    exit /b 3
)
type "%~dp1result.json"
echo.
exit /b %RC%
