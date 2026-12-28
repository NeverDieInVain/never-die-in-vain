@echo off
rem The lobby layout editor: opens in your browser. Close this window to stop it.
cd /d "%~dp0"
python tools\lobby_editor\serve.py
