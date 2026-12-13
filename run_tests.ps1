# Runs every gdUnit4 test without opening the editor.
# Usage:  .\run_tests.ps1            (all tests in res://tests)
#         .\run_tests.ps1 res://tests/test_smoke.gd
param([string]$Target = "res://tests")

$godot = "C:\Users\ckell\Desktop\Godot Stuff\Godot_v4.8-stable_win64.exe\Godot_v4.8-stable_win64_console.exe"
if ($env:GODOT_BIN) { $godot = $env:GODOT_BIN }

Push-Location $PSScriptRoot
try {
    & $godot --headless --path . -s -d res://addons/gdUnit4/bin/GdUnitCmdTool.gd -a $Target --ignoreHeadlessMode -c
    $code = $LASTEXITCODE
}
finally {
    Pop-Location
}
exit $code
