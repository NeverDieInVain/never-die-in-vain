@echo off
rem THE CLOTHING STUDIO: a set 4 pilot body, pick the body and the clothing, the skeleton and the clothing's rig points (no arguments here: any user argument makes it a background helper window). Double-click.
start "" "%LOCALAPPDATA%\Microsoft\WinGet\Packages\GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe\Godot_v4.7.2-stable_win64.exe" --path "%~dp0." res://clothing_studio.tscn
