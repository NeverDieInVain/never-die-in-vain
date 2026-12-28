@echo off
setlocal DisableDelayedExpansion
rem Flies a GAME OPERATIONS file with nobody at the controls and nothing on the screen, as fast as this PC can,
rem and prints what happened as JSON: when each event fired (or what it was still waiting for), when each wave set off,
rem who was lost, and the log. The AI flies your TSF, and it can't be hurt.
rem   test-operation.cmd "C:\absolute\path\to\operation.json" [minutes of mission, 10 if left out] [report.json] [luck] [players]
rem luck: a whole number, for "chance" and "one_of". The same number picks the same events every time.
rem players: 1 to 8, for "scale_players" and "min_players": the mission as that many players get it.
if "%~1"=="" (
    echo Usage: test-operation.cmd "C:\absolute\path\to\operation.json" [minutes] ["C:\absolute\path\to\report.json"] [luck] [players]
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
set "MINUTES=%~2"
if "%MINUTES%"=="" set "MINUTES=10"
set "LUCK="
if not "%~4"=="" set "LUCK=--op-luck=%~4"
set "PLAYERS="
if not "%~5"=="" set "PLAYERS=--op-players=%~5"
set "WORK=%TEMP%\ndiv-operation-test-%RANDOM%%RANDOM%"
mkdir "%WORK%" || exit /b 2
set "APPDATA=%WORK%\profile"
set "LOCALAPPDATA=%APPDATA%"
set "OPENROUTER_API_KEY="
start "" /wait /b "%~dp0..\NDIV.exe" --headless --fixed-fps 60 --render-thread safe --audio-driver Dummy -- "--op-file=%~f1" --op-watch "--op-test=%WORK%\report.json" --op-minutes=%MINUTES% %LUCK% %PLAYERS% --no-mods >"%WORK%\game.log" 2>&1
set "RC=%ERRORLEVEL%"
if not exist "%WORK%\report.json" (
    echo No report. Check the file with check-operation.cmd first.
    rmdir /s /q "%WORK%" 2>nul
    exit /b 3
)
type "%WORK%\report.json"
echo.
if not "%~3"=="" copy /y "%WORK%\report.json" "%~f3" >nul
rmdir /s /q "%WORK%" 2>nul
exit /b %RC%
