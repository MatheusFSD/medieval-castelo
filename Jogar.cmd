@echo off
setlocal
set "GODOT=%USERPROFILE%\Desktop\Godot_v4.7.2-stable_win64.exe"
if exist "%GODOT%" goto run
echo Abra project.godot no Godot 4.7 e pressione F5.
pause
exit /b 1
:run
"%GODOT%" --path "%~dp0." --log-file "%~dp0.qa-jogo.log"
