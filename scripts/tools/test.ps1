param(
    [Parameter(Position = 0)]
    [string]$Target = "unit",

    [Parameter(Position = 1)]
    [string]$TestName = ""
)

$ErrorActionPreference = "Stop"

$Root = (Resolve-Path (Join-Path $PSScriptRoot "..\..")).Path
$Godot = "C:\Users\Amirrima37\Downloads\Godot_v4.7.2-stable_win64.exe\Godot_v4.7.2-stable_win64_console.exe"
$Python = "C:\Users\Amirrima37\.local\bin\python3.14.exe"
if (-not (Test-Path $Python)) {
    $cmd = Get-Command python -ErrorAction SilentlyContinue
    if ($cmd) { $Python = $cmd.Source }
}

$SuiteMap = @{
    "core"      = "res://tests/unit/test_core_unit.gd"
    "terrain"   = "res://tests/unit/test_terrain_and_addressing.gd"
    "linux"     = "res://tests/unit/test_linux_paths_and_settings.gd"
    "economy"   = "res://tests/systems/test_economy_and_layers.gd"
    "layers"    = "res://tests/systems/test_economy_and_layers.gd"
    "networks"  = "res://tests/systems/test_networks.gd"
    "defense"   = "res://tests/systems/test_defense_system.gd"
    "combat"    = "res://tests/systems/test_combat_system.gd"
    "tech"      = "res://tests/systems/test_tech_tree.gd"
    "ux"        = "res://tests/systems/test_ux_polish.gd"
    "megacity"  = "res://tests/systems/test_procedural_megacity.gd"
    "hud"       = "res://tests/e2e/test_hud_layout_e2e.gd"
    "colony"    = "res://tests/e2e/test_colony_e2e.gd"
}

function Invoke-Lint {
    Write-Host "[test.ps1] Running lint_file_casing.py..."
    & $Python (Join-Path $Root "scripts\tools\lint_file_casing.py")
    if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
}

function Invoke-GutDir([string]$ResDir) {
    $args = @("--headless", "--path", $Root, "-s", "res://addons/gut/gut_cmdln.gd", "-gdir=$ResDir", "-gexit")
    & $Godot @args
    exit $LASTEXITCODE
}

function Invoke-GutFile([string]$ResFile, [string]$Method) {
    $args = @("--headless", "--path", $Root, "-s", "res://addons/gut/gut_cmdln.gd", "-gtest=$ResFile", "-gexit")
    if ($Method -ne "") {
        $args += "-gunit_test_name=$Method"
    }
    & $Godot @args
    exit $LASTEXITCODE
}

switch ($Target.ToLowerInvariant()) {
    "lint"    { Invoke-Lint; exit 0 }
    "unit"    { Invoke-GutDir "res://tests/unit" }
    "systems" { Invoke-GutDir "res://tests/systems" }
    "e2e"     { Invoke-GutDir "res://tests/e2e" }
    "fast"    {
        & $Godot --headless --path $Root "res://tests/test_runner.tscn" -- --tier=fast
        exit $LASTEXITCODE
    }
    "all"     {
        Invoke-Lint
        & $Godot --headless --path $Root "res://tests/test_runner.tscn"
        exit $LASTEXITCODE
    }
    default {
        if ($SuiteMap.ContainsKey($Target.ToLowerInvariant())) {
            Invoke-GutFile $SuiteMap[$Target.ToLowerInvariant()] $TestName
        } elseif ($Target.StartsWith("res://")) {
            Invoke-GutFile $Target $TestName
        } elseif (Test-Path (Join-Path $Root $Target)) {
            $rel = $Target.Replace("\", "/").TrimStart("./")
            Invoke-GutFile "res://$rel" $TestName
        } else {
            Write-Error "Unknown target '$Target'. Use: unit | systems | e2e | fast | all | lint | core | terrain | linux | economy | networks | defense | combat | tech | ux | megacity | hud | colony | res://..."
            exit 2
        }
    }
}
