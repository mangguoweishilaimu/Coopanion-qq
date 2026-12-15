@echo off
cd /d "%~dp0"
set SNOWLUMA_ACCEPT_EULA=1
set SNOWLUMA_ACCEPT_PRIVACY=1
"%~dp0node.exe" "%~dp0index.mjs" >> "%~dp0snowluma.log" 2>&1
