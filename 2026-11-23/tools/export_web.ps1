# Exports the Web build to build/web/index.html (needs the 4.7.2 web export templates).
. "$PSScriptRoot\godot.ps1"
New-Item -ItemType Directory -Force (Join-Path $LofiProject "build\web") | Out-Null
& $GodotConsole --headless --path $LofiProject --export-release "Web" "build/web/index.html"
Get-ChildItem (Join-Path $LofiProject "build\web") | Select-Object Name, @{n = 'MB'; e = { [math]::Round($_.Length / 1MB, 2) } }
