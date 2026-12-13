@echo off
rem Opens the Corner Kingdoms map editor (docs/MAP_EDITOR_PLAN.md).
rem Double-click this file. Godot 4.7.2 is looked for beside this repo
rem (..\..\tools\godot\) unless GODOT says otherwise.
rem It writes nothing; the editor only writes when you press Save.
setlocal
set "REPO=%~dp0.."
if not defined GODOT set "GODOT=%REPO%\..\tools\godot\Godot_v4.7.2-stable_win64.exe"
if not exist "%GODOT%" (
	echo.
	echo The map editor needs Godot 4.7.2, and it was not found at:
	echo   %GODOT%
	echo.
	echo Put Godot there, or set GODOT to the Godot executable, and run me again.
	echo.
	pause
	exit /b 1
)
"%GODOT%" --path "%REPO%" res://scenes/map_editor.tscn %*
if errorlevel 1 pause
