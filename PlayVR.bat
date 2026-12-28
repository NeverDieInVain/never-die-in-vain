@echo off
rem VR (docs/VR_CONTROL_SCHEME.md): SteamVR running and the headset connected FIRST, then put it on: the main menu, the base and
rem loading are on a screen in it (scripts/vr_front.gd), a sortie is the cockpit (scripts/vr_rig.gd). --xr-mode on is an
rem engine switch (no user arguments: the window stays a normal player window); without it the game is the flat one.
start "" "%LOCALAPPDATA%\Microsoft\WinGet\Packages\GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe\Godot_v4.7.2-stable_win64.exe" --path "%~dp0." --xr-mode on --fullscreen
