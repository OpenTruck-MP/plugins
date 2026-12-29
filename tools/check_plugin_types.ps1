# Type-checks a plugin against the generated API stub (docs/18 "IDE typings") with luau-analyze from
# tools\fetch_luau_analyze.ps1. Same rules as luau-lsp in VS Code: the plugin's .luaurc (aliases @opentruck/@shared/@server,
# languageMode) applies. Copies opentruck.luau into the plugin's server\ when the plugin has no stub yet.
# Usage: tools\check_plugin_types.ps1 <plugin dir> [more dirs...]   (exit 1 on any type error or lint warning)
param([Parameter(Mandatory = $true, ValueFromRemainingArguments = $true)][string[]]$Plugins)
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$analyze = Join-Path $root 'third_party\luau-cli\luau-analyze.exe'
if (-not (Test-Path $analyze)) { throw "luau-analyze not found; run tools\fetch_luau_analyze.ps1" }
$stub = Join-Path $root 'opentruck.luau'
$failed = $false
foreach ($dir in $Plugins) {
    $dir = (Resolve-Path $dir).Path
    if (-not (Get-ChildItem $dir -Recurse -Filter 'opentruck.luau')) { Copy-Item $stub (Join-Path $dir 'server'); Write-Host "copied the API stub to $dir\server" }
    $files = Get-ChildItem $dir -Recurse -Include *.luau, *.lua | ForEach-Object { $_.FullName.Substring($dir.Length + 1) }
    Push-Location $dir
    try {
        & $analyze @files
        if ($LASTEXITCODE) { $failed = $true } else { Write-Host "ok: $dir ($($files.Count) files)" }
    } finally { Pop-Location }
}
if ($failed) { exit 1 }
