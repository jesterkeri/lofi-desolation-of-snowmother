# Runs the headless logic tests, five parts side by side on a fixed clock (so a busy machine can't change the results),
# then a 3-second smoke run of the main scene.
. "$PSScriptRoot\godot.ps1"
$parts = 5
$logs = 1..$parts | ForEach-Object { Join-Path $env:TEMP "lofi_tests_$_.txt" }
$runs = 1..$parts | ForEach-Object {
	Start-Process $GodotConsole -NoNewWindow -PassThru -RedirectStandardOutput $logs[$_ - 1] -RedirectStandardError "$($logs[$_ - 1]).err" `
		-ArgumentList "--headless", "--fixed-fps", "60", "--path", "`"$LofiProject`"", "--script", "res://tests/run_tests.gd", "--", "--part=$_/$parts"
}
$null = $runs | ForEach-Object { $_.Handle }
$runs | Wait-Process
$ok = 0; $bad = 0; $missing = 0
foreach ($l in $logs) {
	$t = Get-Content $l
	$t | Select-String "FAIL"
	Get-Content "$l.err" | Select-String "SCRIPT ERROR|Parse Error|previously freed" | Select-Object -First 3
	$m = $t | Select-String "^(\d+) passed, (\d+) failed" | Select-Object -Last 1
	if ($m) { $ok += [int]$m.Matches[0].Groups[1].Value; $bad += [int]$m.Matches[0].Groups[2].Value } else { $missing++; "NO RESULT in $l" }
}
"$ok passed, $bad failed" + $(if ($missing) { ", $missing parts gave no result" })
& $GodotConsole --headless --path $LofiProject --quit-after 180
if ($bad -or $missing) { exit 1 }
