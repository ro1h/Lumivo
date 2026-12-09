<#
.SYNOPSIS
  Post-build verification: unit tests + deployment consistency + zero runtime log errors.

.DESCRIPTION
  Covers the three kinds of problems found when upgrading to 2.1.4 on 2026-11-10; run it
  after every build:
    1. Unit tests (preset library encode/decode, effect chain, repair contract): catch
       version number / self-check regressions;
    2. Deployment consistency (the exe in the deploy folder must equal the freshly built
       exe): catch a source change without a replaced program;
    3. Runtime start/exit, looking only at log lines added by this run: catch errors that
       only appear when running (for example the 2.1.4 mode session encoding check
       failure, or QML bindings to removed properties).

  If any step fails, the exit code is 1 and the failed steps are printed.

.PARAMETER BuildDir
  Build folder; must be given explicitly.

.PARAMETER DeployDir
  Deployed run folder; must be given explicitly. Verification only writes to the task
  evidence folder.

.PARAMETER SkipBuild
  Skip the build; only run the tests and the runtime check.

.PARAMETER RunSeconds
  How long the runtime check runs, default 8 seconds (--exit-after).

.EXAMPLE
  powershell -ExecutionPolicy Bypass -File scripts/verify-build.ps1

.EXAMPLE
  powershell -ExecutionPolicy Bypass -File scripts/verify-build.ps1 -SkipBuild
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory=$true)][string]$BuildDir,
    [Parameter(Mandatory=$true)][string]$DeployDir,
    # The project folder name in this path is Chinese ("project"), written as [char] codes.
    [string]$EvidenceDir = "E:/$([char]0x9879)$([char]0x76EE)/Lumivo/tests/verify-build",
    [string]$VcVars = '',
    [switch]$SkipBuild,
    [ValidateRange(1,240)][int]$RunSeconds = 8
)

$ErrorActionPreference = 'Stop'
$failures = New-Object System.Collections.Generic.List[string]

function Fail([string]$msg) {
    $failures.Add($msg) | Out-Null
    Write-Host "FAIL  $msg" -ForegroundColor Red
}
function Ok([string]$msg) {
    Write-Host "OK    $msg" -ForegroundColor Green
}
function Info([string]$msg) {
    Write-Host "      $msg" -ForegroundColor DarkGray
}

Write-Host '=== 1/4 Build ===' -ForegroundColor Cyan
if ($SkipBuild) {
    Info 'Skipped (-SkipBuild)'
} else {
    $vcvars = $VcVars
    if (-not $vcvars) {
        $vswhere = Join-Path ${env:ProgramFiles(x86)} 'Microsoft Visual Studio/Installer/vswhere.exe'
        if (Test-Path -LiteralPath $vswhere) {
            $vs = & $vswhere -latest -products '*' -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath
            if ($vs) { $vcvars = Join-Path $vs 'VC/Auxiliary/Build/vcvars64.bat' }
        }
    }
    if (-not (Test-Path $vcvars)) { Fail "vcvars64.bat not found: $vcvars" }
    $targets = 'lumivo_qml_ui lumivo_preset_library_tests lumivo_effect_chain_tests lumivo_repair_contract_tests lumivo_live_timing_tests'
    $cmd = "call `"$vcvars`" >nul && cmake --build `"$BuildDir`" --target $targets -j 2"
    cmd /c $cmd
    if ($LASTEXITCODE -ne 0) { Fail "Build failed (exit $LASTEXITCODE)" } else { Ok 'Build passed' }
}

Write-Host ''
Write-Host '=== 2/4 Unit tests ===' -ForegroundColor Cyan

# Some tests link FFmpeg dynamically (lumivo_engine's AV libraries) and the DLLs are not in the
# build folder: find the FFmpeg root in CMakeCache and put its bin on PATH, otherwise the tests
# exit with 0xC0000135.
$ffmpegBin = $null
$cache = Join-Path $BuildDir 'CMakeCache.txt'
if (Test-Path $cache) {
    $m = Select-String -Path $cache -Pattern '^LUMIVO_FFMPEG_ROOT:PATH=(.+)$' | Select-Object -First 1
    if ($m) {
        $root = $m.Matches[0].Groups[1].Value.Trim()
        $candidate = Join-Path $root 'bin'
        if (Test-Path $candidate) { $ffmpegBin = $candidate }
    }
}
if ($ffmpegBin) {
    $env:PATH = "$ffmpegBin;$env:PATH"
    Info "FFmpeg DLL: $ffmpegBin"
} else {
    Info 'FFmpeg bin not found; if tests fail with 0xC0000135, check LUMIVO_FFMPEG_ROOT in CMakeCache'
}
$tests = @('lumivo_preset_library_tests', 'lumivo_effect_chain_tests', 'lumivo_repair_contract_tests', 'lumivo_live_timing_tests')
foreach ($t in $tests) {
    $exe = Join-Path $BuildDir "$t.exe"
    if (-not (Test-Path $exe)) { Fail "$t.exe does not exist"; continue }
    # Run from the build directory: the test binaries load runtime DLLs relative to cwd.
    Push-Location $BuildDir
    try { $out = & $exe 2>&1 | Out-String; $rc = $LASTEXITCODE }
    finally { Pop-Location }
    $pass = ([regex]::Matches($out, 'PASS')).Count
    $fail = ([regex]::Matches($out, 'FAIL')).Count
    if ($rc -ne 0) {
        Fail "$t exit code $rc"
        $out -split "`n" | Select-String -Pattern 'FAIL' | Select-Object -First 5 | ForEach-Object { Info $_.Line.Trim() }
    } elseif ($fail -gt 0) {
        Fail "$t has $fail FAIL (PASS $pass)"
    } else {
        Ok "$t passed (PASS $pass)"
    }
}

Write-Host ''
Write-Host '=== 3/4 Deployment consistency ===' -ForegroundColor Cyan
$built = Join-Path $BuildDir 'lumivo_qml_ui.exe'
$deployed = Join-Path $DeployDir 'lumivo_qml_ui.exe'
$runtimeOk = $false
if (-not (Test-Path $built)) {
    Fail "Build output does not exist: $built"
} elseif (-not (Test-Path $deployed)) {
    Fail "Deploy folder missing or has no exe: $deployed"
} else {
    $h1 = (Get-FileHash $built -Algorithm SHA256).Hash.ToLower()
    $h2 = (Get-FileHash $deployed -Algorithm SHA256).Hash.ToLower()
    if ($h1 -ne $h2) {
        Fail "Deployed exe differs from the build (deployed $($h2.Substring(0,16)) / built $($h1.Substring(0,16))); deploy first, then verify"
    } else {
        Ok "Deployed exe matches ($($h1.Substring(0,16))…)"
        $runtimeOk = $true
    }
}

Write-Host ''
Write-Host '=== 4/4 Runtime log ===' -ForegroundColor Cyan
if (-not $runtimeOk) {
    Info 'Skipped (deployment mismatched or missing)'
} else {
    $logsDir = Join-Path $EvidenceDir ('run-' + [guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory -Force -Path $logsDir | Out-Null
    $log = Join-Path $logsDir 'lumivo-qml.log'
    $before = 0
    if (Test-Path $log) { $before = (Get-Item $log).Length }
    $dataDir = Join-Path $logsDir 'profile'
    New-Item -ItemType Directory -Force -Path $dataDir | Out-Null
    '{"introMusic":false,"introAnimation":false,"prewarmEnhancement":false}' | Set-Content -LiteralPath (Join-Path $dataDir 'qml-preferences.v1.json') -Encoding utf8
    $previousLog = $env:LUMIVO_LOG_FILE
    $env:LUMIVO_LOG_FILE = $log
    $proc = Start-Process -FilePath $deployed `
        -ArgumentList @('--data-dir', ('"' + $dataDir + '"'), '--exit-after', "$($RunSeconds * 1000)") `
        -WorkingDirectory $DeployDir -WindowStyle Hidden -PassThru -Wait
    $env:LUMIVO_LOG_FILE = $previousLog
    if ($proc.ExitCode -ne 0) {
        Fail "Runtime start exit code $($proc.ExitCode)"
    } else {
        Ok "Runtime start/exit OK (--exit-after $RunSeconds)"
    }
    Start-Sleep -Milliseconds 500
    $text = ''
    if (Test-Path $log) {
        $fs = [System.IO.File]::Open($log, 'Open', 'Read', 'ReadWrite')
        try {
            if ($fs.Length -gt $before) {
                $fs.Position = $before
                $sr = New-Object System.IO.StreamReader($fs)
                $text = $sr.ReadToEnd()
                $sr.Dispose()
            }
        } finally { $fs.Dispose() }
    }
    $errors = @($text -split "`n" | Where-Object { $_ -match '\[ERROR\]' })
    $warns  = @($text -split "`n" | Where-Object { $_ -match '\[WARN \]' })
    if ($errors.Count -gt 0) {
        Fail "This run logged $($errors.Count) ERROR lines"
        $errors | Select-Object -First 5 | ForEach-Object { Info $_.Trim() }
    } else {
        Ok 'This run logged 0 ERROR lines'
    }
    if ($warns.Count -gt 0) {
        Info "Also $($warns.Count) WARN lines (not a failure; take a look)"
        $warns | Select-Object -First 5 | ForEach-Object { Info $_.Trim() }
    }
}

Write-Host ''
if ($failures.Count -eq 0) {
    Write-Host '=== All passed ===' -ForegroundColor Green
    exit 0
} else {
    Write-Host "=== $($failures.Count) failed ===" -ForegroundColor Red
    $failures | ForEach-Object { Write-Host "  - $_" -ForegroundColor Red }
    exit 1
}
