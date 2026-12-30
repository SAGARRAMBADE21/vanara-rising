@echo off
rem Double-click to look around in the world. Needs Godot in ..\..\tools\godot (see README).
cd /d "%~dp0.."
start "" "..\tools\godot\Godot_v4.8-stable_win64.exe" --path game --script ../tools/explore.gd --windowed --resolution 1600x900
