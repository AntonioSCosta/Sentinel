@echo off
setlocal
set "SCRIPT_DIR=%~dp0"
if defined GODOT_BIN (
  "%GODOT_BIN%" --path "%SCRIPT_DIR%" %*
) else (
  godot --path "%SCRIPT_DIR%" %*
)
