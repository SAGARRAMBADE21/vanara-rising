@echo off
rem Double-click: starts the game alone, without the editor, in full screen. Leave it with Alt+F4.
rem Close the editor first: both together do not fit into the memory of this computer.
start "" "C:\Program Files\Epic Games\UE_5.9\Engine\Binaries\Win64\UnrealEditor.exe" "%~dp0VanaraRising.uproject" -game -fullscreen -ResX=1920 -ResY=1080 -ExecCmds="r.ScreenPercentage 67"
