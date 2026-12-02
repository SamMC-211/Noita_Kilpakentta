<#
.SYNOPSIS
  Launch Noita from its install folder (dev build by default). Steam must be running.
.DESCRIPTION
  noita_dev.exe shows a console with print() output and Lua/XML errors, supports debug keys (F1 list, F5 debug
  mode, Ctrl+R reload pixel scenes, Alt+C restart) and is the build to use while developing.
  For Entangled Worlds sessions start the EW proxy (noita_proxy.exe) first and follow its instructions.
.EXAMPLE
  powershell -ExecutionPolicy Bypass -File tools\setup\launch_noita.ps1
  powershell -ExecutionPolicy Bypass -File tools\setup\launch_noita.ps1 -Release
  powershell -ExecutionPolicy Bypass -File tools\setup\launch_noita.ps1 -ExtraArgs "-no_logo_splashes"
#>
param([string]$NoitaDir, [switch]$Release, [string[]]$ExtraArgs = @("-no_logo_splashes"))
$ErrorActionPreference = "Stop"
. "$PSScriptRoot\common.ps1"
$noita = Get-NoitaDir $NoitaDir
$exe = if ($Release) { "noita.exe" } else { "noita_dev.exe" }
$path = Join-Path $noita $exe
if (-not (Test-Path $path)) { throw "$path not found" }
Write-Output "Starting $exe in $noita $ExtraArgs"
Start-Process -FilePath $path -WorkingDirectory $noita -ArgumentList $ExtraArgs
Write-Output "Logs: $noita\logger.txt  (print() output appears in the dev console window)"
