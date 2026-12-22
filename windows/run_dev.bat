@echo off
rem 开发期：直接运行 py 源码（无控制台窗口），免去每次打包 exe
rem 稳定后再执行：python -m PyInstaller --onefile --noconsole --name OneTask --clean onetask.py
start "" pythonw "%~dp0onetask.py"
