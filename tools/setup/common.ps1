# Shared helpers for the setup scripts (dot-source: . "$PSScriptRoot\common.ps1"). Windows PowerShell 5.1+.
$RepoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..\..")).Path
$ModId = "noita_kilpakentta"
$ModSource = Join-Path $RepoRoot "mods\$ModId"
$NoitaSaveRoot = Join-Path $env:USERPROFILE "AppData\LocalLow\Nolla_Games_Noita"

function Get-NoitaDir {
    param([string]$Override)
    if ($Override) { if (Test-Path (Join-Path $Override "noita.exe")) { return (Resolve-Path $Override).Path } else { throw "No noita.exe in $Override" } }
    if ($env:NOITA_DIR -and (Test-Path (Join-Path $env:NOITA_DIR "noita.exe"))) { return $env:NOITA_DIR }
    $libs = @("C:\Program Files (x86)\Steam", "C:\Program Files\Steam")
    $vdf = "C:\Program Files (x86)\Steam\steamapps\libraryfolders.vdf"
    if (Test-Path $vdf) {
        foreach ($m in (Select-String -Path $vdf -Pattern '"path"\s+"([^"]+)"')) { $libs += $m.Matches[0].Groups[1].Value.Replace("\\", "\") }
    }
    foreach ($lib in $libs) {
        $p = Join-Path $lib "steamapps\common\Noita"
        if (Test-Path (Join-Path $p "noita.exe")) { return $p }
    }
    throw "Noita install not found. Pass -NoitaDir or set the NOITA_DIR environment variable."
}

function Get-VenvPython {
    $py = Join-Path $RepoRoot ".venv\Scripts\python.exe"
    if (Test-Path $py) { return $py }
    return $null
}
