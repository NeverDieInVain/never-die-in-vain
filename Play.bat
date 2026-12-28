@echo off
rem RENDER THREAD (scripts/render_thread.gd): SEPARATE by default; SINGLE only when picked in the settings (override.cfg says 1).
set RT=--render-thread separate
if exist "%~dp0override.cfg" findstr /c:"thread_model=1" "%~dp0override.cfg" >nul && set RT=
start "" "%LOCALAPPDATA%\Microsoft\WinGet\Packages\GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe\Godot_v4.7.2-stable_win64.exe" --path "%~dp0." %RT%
