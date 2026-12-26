# Runs the headless logic tests, then a 3-second smoke run of the main scene.
. "$PSScriptRoot\godot.ps1"
& $GodotConsole --headless --path $LofiProject --script res://tests/run_tests.gd
$testExit = $LASTEXITCODE
& $GodotConsole --headless --path $LofiProject --quit-after 180
exit $testExit
