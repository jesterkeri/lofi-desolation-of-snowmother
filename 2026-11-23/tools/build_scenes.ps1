# Rebuilds the generated scenes (Lofi, StrawDummy, TestRoom) from tools/build_scenes.gd.
. "$PSScriptRoot\godot.ps1"
& $GodotConsole --headless --path $LofiProject --script res://tools/build_scenes.gd
