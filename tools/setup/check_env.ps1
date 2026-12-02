<#
.SYNOPSIS
  Read-only health check of the dev environment: Noita install, Entangled Worlds, mod link, mod list, unsafe-mods
  setting, Python venv, extracted data, generated palettes/stubs. Changes nothing.
#>
param([string]$NoitaDir)
$ErrorActionPreference = "Continue"
. "$PSScriptRoot\common.ps1"
$MinEw = [version]"1.6.8"   # latest EW release known when the plan was written (2026-10-20)

function Row($label, $ok, $detail) {
    $mark = if ($ok -eq $true) { "[ OK ]" } elseif ($ok -eq $false) { "[FAIL]" } else { "[INFO]" }
    Write-Output ("{0} {1,-28} {2}" -f $mark, $label, $detail)
}

Write-Output "Noita Kilpakentta environment check   (repo: $RepoRoot)"
try { $noita = Get-NoitaDir $NoitaDir; Row "Noita install" $true $noita } catch { Row "Noita install" $false $_; exit 1 }
$branch = (Get-Content (Join-Path $noita "_branch.txt") -ErrorAction SilentlyContinue)
$hash = (Get-Content (Join-Path $noita "_version_hash.txt") -ErrorAction SilentlyContinue)
Row "Noita branch / build" $null "$branch / $hash"
Row "noita_dev.exe" (Test-Path (Join-Path $noita "noita_dev.exe")) ""

# Entangled Worlds
$ewDir = Join-Path $noita "mods\quant.ew"
if (Test-Path $ewDir) {
    $verText = (Get-Content (Join-Path $ewDir "files\version.lua") -ErrorAction SilentlyContinue) -join ""
    $ver = if ($verText -match '"([0-9.]+)"') { [version]$Matches[1] } else { $null }
    Row "Entangled Worlds mod" ($ver -ge $MinEw) ("installed {0}; plan targets >= {1} (update via the EW proxy)" -f $ver, $MinEw)
} else { Row "Entangled Worlds mod" $false "not installed (mods\quant.ew missing)" }
Row "EW proxy (noita_proxy.exe)" (Test-Path (Join-Path $noita "noita_proxy.exe")) ""

# Mod link
$dst = Join-Path $noita "mods\$ModId"
if (Test-Path $dst) {
    $it = Get-Item $dst -Force
    Row "Mod link" ($it.LinkType -in @("Junction", "SymbolicLink")) ("{0} -> {1}" -f $it.LinkType, (@($it.Target)[0]))
} else { Row "Mod link" $false "not linked yet: run tools\setup\link_mod.ps1" }

# Mod list + unsafe mods
$modCfg = Join-Path $NoitaSaveRoot "save00\mod_config.xml"
if (Test-Path $modCfg) {
    [xml]$x = Get-Content $modCfg
    $order = 0
    foreach ($m in $x.Mods.Mod) {
        $order++
        if ($m.name -in @("quant.ew", $ModId)) { Row ("mod '" + $m.name + "'") ($m.enabled -eq "1") ("enabled=" + $m.enabled + ", load position " + $order) }
    }
    if (-not ($x.Mods.Mod | Where-Object { $_.name -eq $ModId })) { Row "mod '$ModId'" $null "not in mod list yet (appears after linking + starting Noita)" }
}
$shared = Join-Path $NoitaSaveRoot "save_shared\config.xml"
if (Test-Path $shared) {
    $sb = (Select-String -Path $shared -Pattern 'mods_sandbox_enabled="(\d)"').Matches
    if ($sb.Count) {
        $unsafeAllowed = $sb[0].Groups[1].Value -eq "0"
        Row "Unsafe mods allowed" $unsafeAllowed ("mods_sandbox_enabled=" + $sb[0].Groups[1].Value + " (EW needs unsafe mods: Mods menu -> 'Unsafe mods: Allowed')")
    }
}

# Python tooling
$py = Get-VenvPython
if ($py) {
    $out = & $py -c "import PIL, luaparser; print('Pillow', PIL.__version__)" 2>&1
    Row "Python venv" ($LASTEXITCODE -eq 0) "$out"
} else { Row "Python venv" $false "missing: python -m venv .venv; .venv\Scripts\python -m pip install -r tools\requirements.txt" }

$manifest = Join-Path $RepoRoot "vendor\noita-data\.manifest.json"
if (Test-Path $manifest) {
    $mf = Get-Content $manifest -Raw | ConvertFrom-Json
    Row "Extracted game data" ($mf.version_hash -eq $hash) ("{0} files, extracted {1}{2}" -f $mf.file_count, $mf.extracted_at, $(if ($mf.version_hash -ne $hash) { " - GAME UPDATED: re-run wak_extract.py" } else { "" }))
} else { Row "Extracted game data" $false "run: .venv\Scripts\python tools\wak\wak_extract.py" }
Row "Arena palette" (Test-Path (Join-Path $RepoRoot "vendor\palette\noita_arena.gpl")) "vendor\palette (tools\arena\palette.py)"
Row "LuaLS API stubs" (Test-Path (Join-Path $RepoRoot "vendor\luals\noita_api.lua")) "vendor\luals (tools\api\gen_luals_stubs.py)"
$arenaCount = @(Get-ChildItem (Join-Path $ModSource "files\arenas") -Directory -ErrorAction SilentlyContinue).Count
Row "Built arenas" ($arenaCount -gt 0) "$arenaCount in mods\$ModId\files\arenas"
