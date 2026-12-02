<#
.SYNOPSIS
  Remove the <Noita>\mods\noita_kilpakentta junction created by link_mod.ps1. Never deletes a real folder.
.PARAMETER Force
  Also remove a junction that points somewhere other than this repo.
#>
[CmdletBinding(SupportsShouldProcess = $true)]
param([string]$NoitaDir, [switch]$Force)
$ErrorActionPreference = "Stop"
. "$PSScriptRoot\common.ps1"

$noita = Get-NoitaDir $NoitaDir
$dst = Join-Path $noita "mods\$ModId"
if (-not (Test-Path $dst)) { Write-Output "Nothing to do: $dst does not exist."; exit 0 }
$item = Get-Item $dst -Force
if ($item.LinkType -notin @("Junction", "SymbolicLink")) { throw "$dst is a real folder - refusing to delete it." }
$target = @($item.Target)[0]
$ours = $target -and (Test-Path $target) -and ((Resolve-Path $target).Path -eq (Resolve-Path $ModSource).Path)
if (-not $ours -and -not $Force) { throw "$dst points to '$target' (not this repo). Use -Force to remove it anyway." }
if ($PSCmdlet.ShouldProcess($dst, "Remove junction (target files are NOT touched)")) {
    # Removing a junction with .Delete() removes only the link, never the target's contents.
    $item.Delete()
    Write-Output "Removed junction $dst"
}
