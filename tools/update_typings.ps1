# Copies the typings a server build generated into this repo: the three files in the root, and the opentruck.luau each
# plugin keeps next to its code for require("./opentruck").
# Usage: tools\update_typings.ps1 [typings dir]   (default: ..\server\build\server\typings)
param([string]$From)
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
if (-not $From) { $From = Join-Path (Split-Path -Parent $root) 'server\build\server\typings' }
if (-not (Test-Path (Join-Path $From 'opentruck.luau'))) { throw "no typings in $From, build the server first" }

$copies = @(@('opentruck.luau', 'opentruck.luau'), @('opentruck.d.luau', 'opentruck.d.luau'), @('opentruck_client.luau', 'opentruck_client.luau'))
foreach ($toml in Get-ChildItem $root -Depth 1 -Filter 'plugin.toml') {
    $id = $toml.Directory.Name
    if (Test-Path (Join-Path $root "$id\server\opentruck.luau")) { $copies += , @('opentruck.luau', "$id\server\opentruck.luau") }
    if (Test-Path (Join-Path $root "$id\client\opentruck.luau")) { $copies += , @('opentruck_client.luau', "$id\client\opentruck.luau") }
}
$changed = 0
foreach ($copy in $copies) {
    $src, $dst = (Join-Path $From $copy[0]), (Join-Path $root $copy[1])
    # a checkout may have CRLF, the generated files have LF
    $new = [IO.File]::ReadAllText($src)
    if ((Test-Path $dst) -and [IO.File]::ReadAllText($dst).Replace("`r`n", "`n") -ceq $new) { continue }
    [IO.File]::WriteAllText($dst, $new)
    Write-Host "updated $($copy[1])"
    $changed++
}
Write-Host "$($copies.Count) files, $changed changed"
