@echo off
chcp 65001 >nul
cd /d "%~dp0"
java -Dstdout.encoding=UTF-8 -jar server\davinci-server.jar 30000
pause
