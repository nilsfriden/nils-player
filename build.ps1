# build.ps1 - Nils-Player v1.10
# Builds dist\Nils-Player-v<version>.exe on Windows. mpv and MediaInfo are taken from an unpacked
# Nils-Player, by default the one installed on this PC, so there is nothing else to collect.
#
#   .\build.ps1 [-From <unpacked Nils-Player folder>] [-Go <go.exe>]
#
# Needs Go and the Windows SDK (rc.exe).
param(
    [string]$From,
    [string]$Go
)
$ErrorActionPreference = 'Stop'
Set-Location $PSScriptRoot
$Version = '1.10'

function Find-Newest([string]$Pattern, [string]$What) {
    $f = Get-Item $Pattern -ErrorAction SilentlyContinue | Sort-Object FullName | Select-Object -Last 1
    if (-not $f) { throw "$What not found ($Pattern)" }
    $f.FullName
}
function Invoke-Tool([string]$Exe, [string[]]$Arguments) {
    & $Exe @Arguments
    if ($LASTEXITCODE -ne 0) { throw "$Exe failed ($LASTEXITCODE)" }
}

if (-not $Go) {
    $c = Get-Command go -ErrorAction SilentlyContinue
    if ($c) { $Go = $c.Source } else { $Go = Join-Path (Split-Path $PSScriptRoot) 'Tools\go\bin\go.exe' }
}
if (-not (Test-Path $Go)) { throw "Go not found: $Go" }
if (-not $From) {
    $From = Split-Path (Find-Newest "$env:LOCALAPPDATA\Nils-Player\*\.complete" 'An unpacked Nils-Player')
}
$rc = Find-Newest "${env:ProgramFiles(x86)}\Windows Kits\10\bin\*\x64\rc.exe" 'rc.exe'

$env:GOOS = 'windows'; $env:GOARCH = 'amd64'; $env:CGO_ENABLED = '0'; $env:GOTOOLCHAIN = 'local'
$work = Join-Path ([IO.Path]::GetTempPath()) "nils-player-build-$PID"
$stage = "$work\stage"
New-Item -ItemType Directory -Force $stage, dist | Out-Null
try {
    Write-Host "== mpv and MediaInfo from $From"
    Copy-Item "$From\mpv.exe", "$From\MediaInfo.dll", "$From\mpv", "$From\licenses" $stage -Recurse
    Copy-Item config "$stage\portable_config" -Recurse

    Write-Host '== helper'
    Invoke-Tool $Go @('build', '-C', 'helper', '-trimpath', '-ldflags', '-s -w', '-o', "$stage\mi-helper.exe", '.')

    Write-Host '== icon into mpv.exe (window + taskbar icon)'
    Invoke-Tool $Go @('build', '-C', 'seticon', '-trimpath', '-o', "$work\seticon.exe", '.')
    Invoke-Tool "$work\seticon.exe" @("$stage\mpv.exe", 'icon\nils-player.ico')

    Write-Host '== payload'
    # Windows' own tar writes zip files with forward slashes, which the launcher expects.
    # Name each item: packing '.' adds a './' entry that the launcher refuses.
    Remove-Item launcher\payload.zip, launcher\*.syso -ErrorAction SilentlyContinue
    Invoke-Tool "$env:SystemRoot\System32\tar.exe" (@('-a', '-c', '-f', 'launcher\payload.zip', '-C', $stage) + (Get-ChildItem $stage).Name)
    $id = "v$Version-" + (Get-FileHash launcher\payload.zip -Algorithm SHA256).Hash.Substring(0, 12).ToLower()

    Write-Host "== launcher ($id)"
    $out = "$PSScriptRoot\dist\Nils-Player-v$Version.exe"
    Invoke-Tool $Go @('build', '-C', 'launcher', '-trimpath', '-ldflags', "-s -w -H windowsgui -X main.buildID=$id", '-o', $out, '.')

    Write-Host '== icon and version into the launcher'
    Copy-Item icon\nils-player.ico launcher\app.ico
    Invoke-Tool $rc @('/nologo', '/fo', "$work\app.res", 'launcher\app.rc')
    Invoke-Tool "$work\seticon.exe" @($out, "$work\app.res")
    Get-Item $out | Select-Object Name, Length
} finally {
    Remove-Item $work -Recurse -Force -ErrorAction SilentlyContinue
}
