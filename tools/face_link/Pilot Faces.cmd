@echo off
setlocal
set "GODOT=Godot_v4.7.2-stable_win64.exe"
where "%GODOT%" >nul 2>nul || set "GODOT=godot.exe"
where "%GODOT%" >nul 2>nul || (
  echo Open tools/face_link/studio.tscn in the NDIV Godot 4.7 project.
  pause
  exit /b 1
)
start "" "%GODOT%" --path "%~dp0..\.." --windowed --resolution 1280x720 res://tools/face_link/studio.tscn -- --auto=facelink --gfx=window:windowed,fps:off --keep-audio --settings-file=user://pilot_link_preview.cfg
