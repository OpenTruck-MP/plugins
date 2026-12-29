# Downloads luau-analyze (pinned Luau release, Windows) into third_party\luau-cli (gitignored) for tools\check_plugin_types.ps1.
# Same tag as the server and client build with (shared\tools\fetch_luau.ps1 there).
$ErrorActionPreference = 'Stop'
$tag = '0.740'
$root = Split-Path -Parent $PSScriptRoot
$dest = Join-Path $root 'third_party\luau-cli'
$stamp = Join-Path $dest 'VERSION.txt'
if ((Test-Path $stamp) -and ((Get-Content $stamp -Raw).Trim() -eq $tag)) { Write-Host "luau-cli $tag already present: $dest"; exit 0 }
if (Test-Path $dest) { Remove-Item -Recurse -Force $dest }
New-Item -ItemType Directory -Force $dest | Out-Null
$zip = Join-Path $dest 'luau-windows.zip'
Invoke-WebRequest "https://github.com/luau-lang/luau/releases/download/$tag/luau-windows.zip" -OutFile $zip
Expand-Archive $zip -DestinationPath $dest
Remove-Item $zip
Set-Content $stamp $tag
Write-Host "luau-cli $tag installed to $dest"
