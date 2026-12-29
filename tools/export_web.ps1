# Exports the Web build to build/web/index.html (needs the 4.7.2 web export templates).
. "$PSScriptRoot\godot.ps1"
New-Item -ItemType Directory -Force (Join-Path $LofiProject "build\web") | Out-Null
& $GodotConsole --headless --path $LofiProject --export-release "Web" "build/web/index.html"
# the big drawings, in files of their own (each once more, smaller, for phones)
& $GodotConsole --headless --path $LofiProject --script res://tools/pack_late.gd -- (Join-Path $LofiProject "build\web")
# the mammoth's drawings once more, packed tighter (the same pictures)
node (Join-Path $LofiProject "tools\squeeze_packs.mjs") (Join-Path $LofiProject "build\web")
# the main file once more for phones, with smaller pictures of the village
python (Join-Path $LofiProject "tools\pack_phone.py") (Join-Path $LofiProject "build\web")
# the engine, squeezed as hard as it goes (three minutes the first time, then it is kept)
node (Join-Path $LofiProject "tools\squeeze_wasm.mjs") (Join-Path $LofiProject "build\web")
# the loading screen, and the list of files the page downloads and keeps
Copy-Item (Join-Path $LofiProject "tools\web\index.*") (Join-Path $LofiProject "build\web") -Force
python (Join-Path $LofiProject "tools\web\files_json.py") (Join-Path $LofiProject "build\web")
Get-ChildItem (Join-Path $LofiProject "build\web") | Select-Object Name, @{n = 'MB'; e = { [math]::Round($_.Length / 1MB, 2) } }
