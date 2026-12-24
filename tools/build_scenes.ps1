# Rebuilds the generated scenes (Lofi, StrawDummy, TestRoom) from tools/build_scenes.gd.
. "$PSScriptRoot\godot.ps1"
# Import new or changed art first (the builder loads the PNGs as textures).
& $GodotConsole --headless --path $LofiProject --import
& $GodotConsole --headless --path $LofiProject --script res://tools/build_scenes.gd
# the village is now ChatGPT's paint-over (8 Dec); tools/build_village.gd (the old village) is kept, not built
& $GodotConsole --headless --path $LofiProject --script res://tools/build_village_b.gd
# the training yard is now part of the village scene (one continuous world, 12 Dec): tools/art/cut_yard2.py feeds
# build_village_b.gd. The separate yard (build_training_yard.gd) is no longer built.
