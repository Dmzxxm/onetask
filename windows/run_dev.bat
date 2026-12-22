@echo off
rem Run from source during development (no console window).
rem Package only when stable:
rem   python -m PyInstaller --onefile --noconsole --name OneTask --clean onetask.py
start "" pythonw "%~dp0onetask.py"
