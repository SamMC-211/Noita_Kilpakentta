<#
.SYNOPSIS
  Zip the mod for friends: dist\noita_kilpakentta-<version>.zip containing a single "noita_kilpakentta" folder.
  Recipients extract it into <Noita>\mods\ (and need Entangled Worlds for multiplayer).
  Version comes from MOD_VERSION in mods\noita_kilpakentta\files\scripts\core\config.lua.
#>
param([switch]$SkipChecks)
$ErrorActionPreference = "Stop"
. "$PSScriptRoot\common.ps1"

$cfg = Get-Content (Join-Path $ModSource "files\scripts\core\config.lua") -Raw
if ($cfg -notmatch 'MOD_VERSION\s*=\s*"([^"]+)"') { throw "MOD_VERSION not found in config.lua" }
$version = $Matches[1]

if (-not $SkipChecks) {
    $py = Get-VenvPython
    if (-not $py) { throw "Python venv missing (or pass -SkipChecks)" }
    & $py (Join-Path $RepoRoot "tools\lint\check_lua.py"); if ($LASTEXITCODE -ne 0) { throw "Lua checks failed" }
    & $py (Join-Path $RepoRoot "tools\arena\validate.py"); if ($LASTEXITCODE -ne 0) { throw "Arena validation failed" }
}

$dist = Join-Path $RepoRoot "dist"
$stage = Join-Path $dist "stage\$ModId"
if (Test-Path (Join-Path $dist "stage")) { Remove-Item (Join-Path $dist "stage") -Recurse -Force }
New-Item -ItemType Directory -Force $stage | Out-Null
Copy-Item (Join-Path $ModSource "*") $stage -Recurse -Force
Get-ChildItem $stage -Recurse -Force -Include ".gitkeep", "*.md", "*.psd", "*.ase", "*.aseprite" | Remove-Item -Force
$zip = Join-Path $dist "$ModId-$version.zip"
if (Test-Path $zip) { Remove-Item $zip -Force }
Compress-Archive -Path $stage -DestinationPath $zip
Remove-Item (Join-Path $dist "stage") -Recurse -Force
Write-Output "Packaged $zip"
