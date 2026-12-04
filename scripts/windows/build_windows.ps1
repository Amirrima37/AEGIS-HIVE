param(
    [switch]$SkipTests,
    [switch]$RunSetupOnly,
    [string]$GodotExe,
    [switch]$RequireInstaller
)

$ErrorActionPreference = "Stop"

$RepoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..\..")).Path
$BuildsWin = Join-Path $RepoRoot "builds\windows"
$BuildsInst = Join-Path $RepoRoot "builds\installer"
$IconIco = Join-Path $RepoRoot "assets\icon\aegis-hive.ico"
$SetupCs = Join-Path $RepoRoot "scripts\windows\AegisHiveSetup.cs"
$SetupExe = Join-Path $BuildsWin "AegisHive-Setup.exe"
$LauncherCs = Join-Path $RepoRoot "scripts\windows\AegisHiveLauncher.cs"
$RootLauncherExe = Join-Path $RepoRoot "AegisHive.exe"
$RootSetupExe = Join-Path $RepoRoot "AegisHive-Setup.exe"
$CscExe = "C:\Windows\Microsoft.NET\Framework64\v4.0.30319\csc.exe"

New-Item -ItemType Directory -Force -Path $BuildsWin | Out-Null
New-Item -ItemType Directory -Force -Path $BuildsInst | Out-Null

function Compile-GuiSetup {
    if (-not (Test-Path $CscExe)) {
        throw "Windows .NET Framework compiler (csc.exe) not found at $CscExe"
    }
    Write-Host "[BUILD] Compiling native Windows GUI installer: AegisHive-Setup.exe..." -ForegroundColor Cyan
    $cscArgs = @(
        "/nologo",
        "/target:winexe",
        "/optimize+",
        "/out:$SetupExe",
        "/r:System.dll",
        "/r:System.Drawing.dll",
        "/r:System.Windows.Forms.dll",
        "/r:System.IO.Compression.dll",
        "/r:System.IO.Compression.FileSystem.dll"
    )
    if (Test-Path $IconIco) {
        $cscArgs += "/win32icon:$IconIco"
    }
    $cscArgs += $SetupCs

    & $CscExe @cscArgs
    if ($LASTEXITCODE -ne 0) {
        throw "csc.exe failed with exit code $LASTEXITCODE"
    }
    Copy-Item $SetupExe $RootSetupExe -Force
    Copy-Item $SetupExe (Join-Path $BuildsInst "AegisHive-WebSetup.exe") -Force
    Write-Host "[OK] Built $SetupExe and $RootSetupExe ($((Get-Item $SetupExe).Length) bytes)" -ForegroundColor Green
}

function Compile-RootLauncher {
    if (-not (Test-Path $LauncherCs)) { return }
    Write-Host "[BUILD] Compiling root launcher: AegisHive.exe..." -ForegroundColor Cyan
    $cscArgs = @(
        "/nologo",
        "/target:winexe",
        "/optimize+",
        "/out:$RootLauncherExe",
        "/r:System.dll",
        "/r:System.Windows.Forms.dll"
    )
    if (Test-Path $IconIco) {
        $cscArgs += "/win32icon:$IconIco"
    }
    $cscArgs += $LauncherCs

    & $CscExe @cscArgs
    if ($LASTEXITCODE -ne 0) {
        throw "csc.exe failed to compile AegisHive.exe with exit code $LASTEXITCODE"
    }
    Copy-Item $RootLauncherExe (Join-Path $BuildsWin "AegisHive.exe") -Force
    Write-Host "[OK] Built $RootLauncherExe ($((Get-Item $RootLauncherExe).Length) bytes)" -ForegroundColor Green
}

Compile-GuiSetup
Compile-RootLauncher

if ($RunSetupOnly) {
    Start-Process $SetupExe
    exit 0
}

# Locate Godot 4.7.2 console binary
$GodotCandidates = @(
    "C:\Users\$env:USERNAME\Downloads\Godot_v4.7.2-stable_win64.exe\Godot_v4.7.2-stable_win64_console.exe",
    "$env:LOCALAPPDATA\AegisHive\godot\Godot_v4.7.2-stable_win64_console.exe",
    "C:\Program Files\Godot\Godot_v4.7.2-stable_win64_console.exe"
)
foreach ($c in $GodotCandidates) {
    if ($GodotExe) { break }
    if (Test-Path $c) { $GodotExe = $c; break }
}
if (-not $GodotExe) {
    $cmd = Get-Command godot4, godot -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($cmd) { $GodotExe = $cmd.Source }
}
if (-not $GodotExe) {
    throw "Godot 4.7.2 executable not found. Run AegisHive-Setup.exe to install Godot automatically."
}
Write-Host "[INFO] Using Godot: $GodotExe"

# Verify Windows export template
$TplFile = Join-Path $env:APPDATA "Godot\export_templates\4.7.2.stable\windows_release_x86_64.exe"
if (-not (Test-Path $TplFile)) {
    Write-Host "[INFO] Windows export template missing — downloading via fetch_export_templates.py..." -ForegroundColor Yellow
    $PyExe = (Get-Command python, python3 -ErrorAction SilentlyContinue | Select-Object -First 1).Source
    if (-not $PyExe) {
        $PyExe = Get-ChildItem "C:\Program Files\Blender Foundation\Blender*\*\python\bin\python.exe" -ErrorAction SilentlyContinue | Select-Object -First 1 -ExpandProperty FullName
    }
    if (-not $PyExe) {
        throw "Python not found to download export templates. Install export templates in Godot Editor -> Manage Export Templates."
    }
    & $PyExe (Join-Path $RepoRoot "scripts\tools\fetch_export_templates.py") --platforms windows
    if ($LASTEXITCODE -ne 0) { throw "Failed to download Godot export templates." }
}

# Step 1: Import assets
Write-Host "[BUILD] Refreshing Godot asset import cache..." -ForegroundColor Cyan
& $GodotExe --path $RepoRoot --headless --import
if ($LASTEXITCODE -ne 0) { throw "Godot asset import failed." }

# Step 2: Run regression tests
if (-not $SkipTests) {
    Write-Host "[TEST] Running full automated test suite..." -ForegroundColor Cyan
    & $GodotExe --path $RepoRoot --headless "res://tests/test_runner.tscn"
    if ($LASTEXITCODE -ne 0) { throw "Test suite failed! Aborting release export." }
    Write-Host "[OK] All tests passed (exit code 0)." -ForegroundColor Green
}

# Step 3: Export Windows Desktop release binary
$OutExe = Join-Path $BuildsWin "aegis-hive.exe"
$OutPck = Join-Path $BuildsWin "aegis-hive.pck"
Write-Host "[EXPORT] Exporting Windows Desktop release -> $OutExe..." -ForegroundColor Cyan
& $GodotExe --path $RepoRoot --headless --export-release "Windows Desktop" $OutExe
if ($LASTEXITCODE -ne 0 -or -not (Test-Path $OutExe) -or -not (Test-Path $OutPck)) {
    throw "Godot Windows export failed!"
}
Write-Host "[OK] Exported aegis-hive.exe ($((Get-Item $OutExe).Length) bytes) + aegis-hive.pck ($((Get-Item $OutPck).Length) bytes)" -ForegroundColor Green

# Verify the shipped EXE and PCK outside the checkout.
$probeDir = New-Item -ItemType Directory -Path (Join-Path $env:TEMP ("aegis-pack-" + [guid]::NewGuid()))
try {
    Copy-Item -LiteralPath $OutExe,$OutPck -Destination $probeDir.FullName
    Copy-Item (Join-Path $RepoRoot "scripts/tools/verify_release_pack.gd") $probeDir.FullName
    $smokeLog = Join-Path $probeDir "release.log"
    $stderrLog = Join-Path $probeDir "stderr.txt"
    $proc = Start-Process (Join-Path $probeDir "aegis-hive.exe") -WorkingDirectory $probeDir -WindowStyle Hidden -Wait -PassThru -ArgumentList ('--headless --quit-after 15 --log-file "{0}"' -f $smokeLog) -RedirectStandardError $stderrLog
    $smokeOutput = (Get-Content -Raw -LiteralPath $smokeLog) + (Get-Content -Raw -LiteralPath $stderrLog)
    if ($proc.ExitCode -or $smokeOutput -notmatch 'Godot Engine' -or $smokeOutput -match '(?m)^(SCRIPT ERROR|ERROR):') {
        throw "Release EXE failed: $smokeOutput"
    }
    Push-Location -LiteralPath $probeDir
    try {
        & $GodotExe --headless --main-pack (Join-Path $probeDir "aegis-hive.pck") --script (Join-Path $probeDir "verify_release_pack.gd") --quit-after 180 --log-file (Join-Path $probeDir "verify.log")
        if ($LASTEXITCODE) { throw "PCK verification failed" }
    } finally { Pop-Location }
    $log = Get-Content -LiteralPath (Join-Path $probeDir "verify.log") -Raw
    if ($proc.ExitCode -ne 0 -or $log -notmatch 'AEGIS_PACK_OK' -or $log -match '(?m)^(SCRIPT ERROR|ERROR):') {
        throw "Exported scene validation failed: $log"
    }
    foreach ($category in "buildings","research") {
        $ids = Get-ChildItem (Join-Path $RepoRoot "data/$category/*.tres") | ForEach-Object {
            $match = Select-String -LiteralPath $_.FullName -Pattern '^id = &"([^"]+)"$'
            if (-not $match) { throw "Missing ID: $($_.Name)" }
            $match.Matches[0].Groups[1].Value
        }
        $expected = "CATALOG $category " + (($ids | Sort-Object) -join ",")
        if ($expected -cnotin ($log -split "\r?\n")) { throw "Catalog mismatch: $expected" }
    }
} finally {
    foreach ($name in "aegis-hive.exe","aegis-hive.pck","verify_release_pack.gd","verify.log","release.log","stderr.txt") {
        Remove-Item -LiteralPath (Join-Path $probeDir $name) -ErrorAction SilentlyContinue
    }
    if (-not (Get-ChildItem -Force -LiteralPath $probeDir)) { Remove-Item -LiteralPath $probeDir }
}
$commit = git -C $RepoRoot rev-parse HEAD
if ($LASTEXITCODE) { throw "Cannot identify build revision" }
$changes = git -C $RepoRoot status --porcelain
if ($LASTEXITCODE) { throw "Cannot determine working tree status" }
@{
    revision = $commit
    dirty = [bool]$changes
    godot = (& $GodotExe --version | Out-String).Trim()
    pck_sha256 = (Get-FileHash $OutPck -Algorithm SHA256).Hash
} | ConvertTo-Json | Set-Content -Encoding UTF8 (Join-Path $BuildsWin "build-info.json")

# Step 4: Copy helper launchers, icon, docs
Copy-Item (Join-Path $RepoRoot "scripts\windows\aegis-hive.bat") $BuildsWin -Force
Copy-Item (Join-Path $RepoRoot "scripts\windows\aegis-hive-opengl.bat") $BuildsWin -Force
if (Test-Path $IconIco) { Copy-Item $IconIco $BuildsWin -Force }
Copy-Item (Join-Path $RepoRoot "README.md") $BuildsWin -Force
Copy-Item (Join-Path $RepoRoot "LICENSE") $BuildsWin -Force

# Step 5: Build Inno Setup offline single-file installer if ISCC is available
$IsccCandidates = @(
    $env:ISCC_EXE,
    "$env:LOCALAPPDATA\Programs\Inno Setup 6\ISCC.exe",
    "C:\Program Files (x86)\Inno Setup 6\ISCC.exe",
    "C:\Program Files\Inno Setup 6\ISCC.exe"
)
$IsccExe = $null
foreach ($i in $IsccCandidates) {
    if ($i -and (Test-Path $i)) { $IsccExe = $i; break }
}
if ($IsccExe) {
    Write-Host "[INSTALLER] Building Inno Setup offline installer via $IsccExe..." -ForegroundColor Cyan
    & $IsccExe (Join-Path $RepoRoot "scripts\windows\aegis-hive-setup.iss")
    if ($LASTEXITCODE -ne 0) { throw "ISCC.exe failed." }
    Write-Host "[OK] Built builds\installer\AegisHive-Setup-x64.exe" -ForegroundColor Green
} elseif ($RequireInstaller) {
    throw "Inno Setup compiler not found"
} else {
    Write-Host "[INFO] Inno Setup 6 (ISCC.exe) not installed locally; native GUI AegisHive-Setup.exe is ready (Inno Setup builds automatically in GitHub Actions)." -ForegroundColor Yellow
}

# Step 6: Package portable ZIP
$ZipPath = Join-Path $RepoRoot "builds\aegis-hive-windows-x86_64-portable.zip"
Write-Host "[PACKAGE] Creating portable archive -> $ZipPath..." -ForegroundColor Cyan
Compress-Archive -Path "$BuildsWin\*" -DestinationPath $ZipPath -CompressionLevel Optimal -Force
Write-Host "[SUCCESS] Windows build complete!" -ForegroundColor Green
Write-Host "  Game Binary : $OutExe"
Write-Host "  Game Pack   : $OutPck"
Write-Host "  GUI Setup   : $SetupExe"
Write-Host "  Portable ZIP: $ZipPath"
