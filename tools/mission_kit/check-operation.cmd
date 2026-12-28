@echo off
setlocal DisableDelayedExpansion
rem Checks a GAME OPERATIONS file with the installed game, as the game checks it when a player opens it.
rem Prints one JSON line: "ok": true and what it will fly, or "ok": false and every problem in "problems",
rem each with its place in the file ("path") and, where the game can tell, the nearest value it takes ("try").
rem A second argument ending in .png: a map of the mission from above is written there.
if "%~1"=="" (
    echo Usage: check-operation.cmd "C:\absolute\path\to\operation.json" ["C:\absolute\path\to\picture.png"]
    exit /b 2
)
if not exist "%~f1" (
    echo Cannot find the operation file.
    exit /b 2
)
if not exist "%~dp0..\NDIV.exe" (
    echo Keep MISSION_KIT next to NDIV.exe.
    exit /b 2
)
set "WORK=%TEMP%\ndiv-operation-check-%RANDOM%%RANDOM%"
mkdir "%WORK%" || exit /b 2
set "PICTURE="
if not "%~2"=="" set "PICTURE="--mk-picture=%~f2""
set "APPDATA=%WORK%\profile"
set "LOCALAPPDATA=%APPDATA%"
set "OPENROUTER_API_KEY="
start "" /wait /b "%~dp0..\NDIV.exe" --headless --render-thread safe --audio-driver Dummy --quit-after 72000 -- --mission-kit "--mk-operation=%~f1" "--mk-result=%WORK%\result.json" %PICTURE% --no-mods
set "RC=%ERRORLEVEL%"
if not exist "%WORK%\result.json" (
    echo No result. Check that MISSION_KIT came with this version of the game.
    rmdir /s /q "%WORK%" 2>nul
    exit /b 3
)
type "%WORK%\result.json"
echo.
rmdir /s /q "%WORK%" 2>nul
exit /b %RC%
