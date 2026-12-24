# Makes a web build in which a robot plays survival by itself (tests/soak_player.gd), to find what stops the game in a browser:
#   tools/web_soak.ps1; python tools/serve_web.py 4398 build/web_soak; node tools/web_probe.mjs soak --url=http://localhost:4398/ --minutes=5
# The same engine and the same game as the real build; the big drawings are taken from build/web. -Kind debug names the script line of an error.
param([string]$Kind = "release")
. "$PSScriptRoot\godot.ps1"
$name = if ($Kind -eq "debug") { "web_soak_debug" } else { "web_soak" }
$out = Join-Path $LofiProject "build\$name"
New-Item -ItemType Directory -Force $out | Out-Null
$presets = Join-Path $LofiProject "export_presets.cfg"
$was = [IO.File]::ReadAllText($presets)
try {
    $soak = $was.Replace('name="Web"', 'name="WebSoak"').Replace('custom_features=""', 'custom_features="soak"').Replace('exclude_filter="tests/*, ', 'exclude_filter="tests/run_tests.gd, tests/test_*, tests/probe_*, ')
    $soak = $soak.Replace('[preset.0]', '[preset.1]').Replace('[preset.0.options]', '[preset.1.options]')
    [IO.File]::WriteAllText($presets, $was.TrimEnd() + "`n`n" + $soak, (New-Object Text.UTF8Encoding($false)))
    & $GodotConsole --headless --path $LofiProject "--export-$Kind" "WebSoak" "build/$name/index.html"
} finally {
    [IO.File]::WriteAllText($presets, $was, (New-Object Text.UTF8Encoding($false)))
}
Copy-Item (Join-Path $LofiProject "build\web\late_*.pck") $out -Force
Copy-Item (Join-Path $LofiProject "tools\web\index.*") $out -Force
python (Join-Path $LofiProject "tools\web\files_json.py") $out
