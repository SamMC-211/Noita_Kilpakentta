<#
.SYNOPSIS
  Link the repo's mod into Noita's mods folder with a directory junction (no admin rights needed).
.DESCRIPTION
  Creates   <Noita>\mods\noita_kilpakentta  ->  <repo>\mods\noita_kilpakentta
  so edits in the repo are live in the game. Refuses to touch a real folder or a link pointing elsewhere.
  Changes the Noita install folder (adds one junction). Undo with unlink_mod.ps1.
.EXAMPLE
  powershell -ExecutionPolicy Bypass -File tools\setup\link_mod.ps1 -WhatIf
  powershell -ExecutionPolicy Bypass -File tools\setup\link_mod.ps1
#>
[CmdletBinding(SupportsShouldProcess = $true)]
param([string]$NoitaDir)
$ErrorActionPreference = "Stop"
. "$PSScriptRoot\common.ps1"

$noita = Get-NoitaDir $NoitaDir
$dst = Join-Path $noita "mods\$ModId"
if (-not (Test-Path (Join-Path $ModSource "mod.xml"))) { throw "Mod source not found: $ModSource" }

$item = Get-Item -LiteralPath $dst -Force -ErrorAction SilentlyContinue   # also finds dangling junctions
if ($item) {
    if ($item.LinkType -notin @("Junction", "SymbolicLink")) {
        throw "$dst is a real folder. Move it out of the way first - this script never deletes real folders."
    }
    $target = @($item.Target)[0]
    if ($target -and (Test-Path -LiteralPath $target)) {
        if ((Resolve-Path -LiteralPath $target).Path -eq (Resolve-Path -LiteralPath $ModSource).Path) {
            Write-Output "Already linked: $dst -> $ModSource"
            exit 0
        }
        throw "$dst is a link to '$target', not to this repo. Remove it first (unlink_mod.ps1 -Force)."
    }
    # dangling link (e.g. the project folder was renamed/moved): safe to replace, it points nowhere
    if ($PSCmdlet.ShouldProcess($dst, "Replace dangling link (old target '$target' no longer exists)")) {
        $item.Delete()
        Write-Output "Removed dangling link to $target"
    }
}

if ($PSCmdlet.ShouldProcess($dst, "Create junction to $ModSource")) {
    New-Item -ItemType Junction -Path $dst -Target $ModSource | Out-Null
    Write-Output "Linked $dst -> $ModSource"
    Write-Output "Next: start Noita, Mods menu -> enable 'Noita Kilpakentta (dev)' (and Entangled Worlds for multiplayer)."
}
