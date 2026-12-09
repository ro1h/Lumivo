# Lumivo AMD Mochi (DLSSNR-AMD 0.0.9m11) Model Setup Helper
# Extracts proprietary NVIDIA NR weights from user-provided nvngx_dlssnr.dll (or official zip),
# applies open-source XOR deltas & INT4 layer weights, and verifies all 5 SHA-256 checksums.
param(
    [string]$Dll = '',
    [string]$OutDir = '',
    [switch]$NoPause,
    [switch]$Force
)

$ErrorActionPreference = 'Stop'
try {
    [Console]::OutputEncoding = [System.Text.Encoding]::UTF8
    $OutputEncoding = [System.Text.Encoding]::UTF8
} catch { }

function Get-NewestVersionDirectories([string]$baseDir) {
    $versionsDir = Join-Path $baseDir 'versions'
    if (-not (Test-Path -LiteralPath $versionsDir -PathType Container)) { return @() }
    return @(Get-ChildItem -LiteralPath $versionsDir -Directory -ErrorAction SilentlyContinue | Sort-Object -Descending -Property @(
        @{ Expression = {
            $m = [regex]::Matches($_.Name, '\d+')
            if ($m.Count -gt 0) { ($m | ForEach-Object { '{0:D8}' -f [int]$_.Value }) -join '.' } else { '' }
        } },
        'LastWriteTimeUtc',
        'Name'
    ))
}

$ToolsDir = $PSScriptRoot

$LumivoRoot = $ToolsDir
$probeRoot = $ToolsDir
for ($up = 0; $up -lt 8; $up++) {
    if ((Test-Path -LiteralPath (Join-Path $probeRoot 'Lumivo.exe') -PathType Leaf) -or
        (Test-Path -LiteralPath (Join-Path $probeRoot 'lumivo_qml_ui.exe') -PathType Leaf) -or
        (Test-Path -LiteralPath (Join-Path $probeRoot 'versions') -PathType Container)) {
        $LumivoRoot = $probeRoot
        break
    }
    $cand = Split-Path -Parent $probeRoot
    if (-not $cand -or $cand -eq $probeRoot) { break }
    $probeRoot = $cand
}

$outCandidates = New-Object System.Collections.Generic.List[string]
$outCandidates.Add([IO.Path]::GetFullPath((Join-Path $ToolsDir '..\dlssnr-amd')))
foreach ($root in @($ToolsDir, $LumivoRoot)) {
    $outCandidates.Add((Join-Path $root 'runtime\amd-nr-rdna3\mochi\dlssnr-amd'))
    $outCandidates.Add((Join-Path $root 'app\runtime\amd-nr-rdna3\mochi\dlssnr-amd'))
    foreach ($vDir in (Get-NewestVersionDirectories $root)) {
        $outCandidates.Add((Join-Path $vDir.FullName 'runtime\amd-nr-rdna3\mochi\dlssnr-amd'))
    }
}
$DefaultOut = $outCandidates[0]
foreach ($candOut in $outCandidates) {
    if (Test-Path -LiteralPath $candOut -PathType Container) {
        $DefaultOut = (Resolve-Path -LiteralPath $candOut).Path
        break
    }
}
if (-not $OutDir) {
    $OutDir = $DefaultOut
} else {
    New-Item -ItemType Directory -Force -Path $OutDir | Out-Null
    $OutDir = (Resolve-Path -LiteralPath $OutDir).Path
}

$Int4Data = Join-Path $OutDir 'int4-ultra'
if (-not (Test-Path -LiteralPath $Int4Data -PathType Container)) {
    $Int4Data = Join-Path $DefaultOut 'int4-ultra'
}

function Say([string]$msg) { Write-Host $msg }
function Ok([string]$msg) { Write-Host $msg -ForegroundColor Green }
function Warn([string]$msg) { Write-Host $msg -ForegroundColor Yellow }
function Finish([int]$code) {
    if (-not $NoPause) {
        Write-Host ''
        Read-Host 'Press Enter to close' | Out-Null
    }
    exit $code
}
function Fail([string]$msg) {
    Write-Host "[ERROR] $msg" -ForegroundColor Red
    Finish 1
}

function Read-ExpectedSha([string]$shaFile) {
    if (-not (Test-Path -LiteralPath $shaFile -PathType Leaf)) {
        Fail "Missing checksum file: $shaFile"
    }
    return ((Get-Content -LiteralPath $shaFile -Raw -Encoding UTF8).Trim() -split '\s+')[0].ToUpperInvariant()
}

function Test-Sha([string]$path, [string]$expectedUpper) {
    if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { return $false }
    $got = (Get-FileHash -LiteralPath $path -Algorithm SHA256).Hash.ToUpperInvariant()
    return ($got -eq $expectedUpper)
}

$ShaModel = '2B41C888CF4155B8958C665BA64018AB0BD25C85FC71A2B6DB86D0D04D1F7FBD'
$ShaSmall = '7E966E2639DBEC6596AA0BAC3B8761137D2C40CA8CB4ACA30DF7CA10043C6E33'
$ShaExp   = Read-ExpectedSha (Join-Path $ToolsDir 'CC_SMALL_FP8_EXPERIMENTAL.bin.sha256')
$ShaOpt   = Read-ExpectedSha (Join-Path $ToolsDir 'CC_SILVER_AARDWOLD_OPTIMIZED.bin.sha256')
$ShaInt4  = Read-ExpectedSha (Join-Path $ToolsDir 'dlssnr-int4.sha256')

$ExtractExe = Join-Path $ToolsDir 'dlssnr_extract_model.exe'
$Int4Exe    = Join-Path $ToolsDir 'dlssnr-int4-weights.exe'
$ExpDelta   = Join-Path $ToolsDir 'dlssnr-small-experimental.delta'
$OptDelta   = Join-Path $ToolsDir 'dlssnr-optimized.delta'

foreach ($req in @($ExtractExe, $Int4Exe, $ExpDelta, $OptDelta)) {
    if (-not (Test-Path -LiteralPath $req -PathType Leaf)) {
        Fail "Tool files are incomplete; extract the bundle again. Missing file: $req"
    }
}
if (-not (Test-Path -LiteralPath $Int4Data -PathType Container)) {
    Fail "Missing int4-ultra table directory: $Int4Data"
}

$OutSilver = Join-Path $OutDir 'CC_SILVER_AARDWOLD.bin'
$OutSmall  = Join-Path $OutDir 'CC_SMALL_FP8.bin'
$OutExp    = Join-Path $OutDir 'CC_SMALL_FP8_EXPERIMENTAL.bin'
$OutOpt    = Join-Path $OutDir 'CC_SILVER_AARDWOLD_OPTIMIZED.bin'
$OutInt4   = Join-Path $OutDir 'CC_SILVER_AARDWOLD_OPTIMIZED_INT4.bin'

$ExpectedMap = [ordered]@{
    'CC_SMALL_FP8.bin'                      = @{ Path = $OutSmall;  Sha = $ShaSmall }
    'CC_SMALL_FP8_EXPERIMENTAL.bin'         = @{ Path = $OutExp;    Sha = $ShaExp   }
    'CC_SILVER_AARDWOLD.bin'                = @{ Path = $OutSilver; Sha = $ShaModel }
    'CC_SILVER_AARDWOLD_OPTIMIZED.bin'      = @{ Path = $OutOpt;    Sha = $ShaOpt   }
    'CC_SILVER_AARDWOLD_OPTIMIZED_INT4.bin' = @{ Path = $OutInt4;   Sha = $ShaInt4  }
}

$allReady = $true
foreach ($k in $ExpectedMap.Keys) {
    $info = $ExpectedMap[$k]
    if (-not (Test-Sha $info.Path $info.Sha)) { $allReady = $false; break }
}
if ($allReady -and -not $Force -and -not $Dll) {
    Ok 'All 5 DLSSNR-AMD 0.0.9m11 model weights already exist and pass SHA-256 verification!'
    Say "Output directory: $OutDir"
    foreach ($k in $ExpectedMap.Keys) {
        $p = $ExpectedMap[$k].Path
        $sz = (Get-Item -LiteralPath $p).Length
        Say ("  [OK] {0,-39} {1,12:N0} bytes" -f $k, $sz)
    }
    Finish 0
}

# Compile tiny native-speed XOR helper for 100+ MB NRMODEL1 packs (fallback to PS loop if restricted).
$script:UseNativeXor = $false
try {
    Add-Type -TypeDefinition @'
using System;
public static class LumivoNrXor {
    public static void XorInPlace(byte[] dst, int dstOff, byte[] src, int srcOff, int len) {
        for (int i = 0; i < len; i++) {
            dst[dstOff + i] ^= src[srcOff + i];
        }
    }
    public static byte[] XorCopy(byte[] a, int aOff, byte[] b, int bOff, int len) {
        var r = new byte[len];
        for (int i = 0; i < len; i++) {
            r[i] = (byte)(a[aOff + i] ^ b[bOff + i]);
        }
        return r;
    }
}
'@ -Language CSharp
    $script:UseNativeXor = $true
} catch {
    $script:UseNativeXor = $false
}

function Apply-NrWeightDelta([string]$basePackPath, [string]$deltaPath, [string]$outPackPath) {
    $pack = [System.IO.File]::ReadAllBytes($basePackPath)
    if ($pack.Length -lt 16 -or [System.Text.Encoding]::ASCII.GetString($pack, 0, 8) -ne 'NRMODEL1') {
        throw "$basePackPath is not a valid NRMODEL1 model pack"
    }
    $countPack = [BitConverter]::ToUInt32($pack, 8)
    $index = @{}
    $at = 16
    for ($k = 0; $k -lt $countPack; $k++) {
        $n = [BitConverter]::ToUInt32($pack, $at)
        $name = [System.Text.Encoding]::UTF8.GetString($pack, $at + 4, $n)
        $off = [BitConverter]::ToUInt64($pack, $at + 4 + $n)
        $sz  = [BitConverter]::ToUInt64($pack, $at + 12 + $n)
        $index[$name] = @($off, $sz)
        $at += 4 + $n + 16
    }
    $indexEnd = $at

    $d = [System.IO.File]::ReadAllBytes($deltaPath)
    if ($d.Length -lt 12 -or [System.Text.Encoding]::ASCII.GetString($d, 0, 8) -ne 'NRXDIFF1') {
        throw "$deltaPath is not a valid NRXDIFF1 delta patch"
    }
    $count = [BitConverter]::ToUInt32($d, 8)
    $orig = $null
    $at = 12
    for ($k = 0; $k -lt $count; $k++) {
        $n = [BitConverter]::ToUInt32($d, $at)
        $ename = [System.Text.Encoding]::UTF8.GetString($d, $at + 4, $n)
        if (-not $index.ContainsKey($ename)) {
            $orig = [byte[]]$pack.Clone()
            break
        }
        $at += 4 + $n + 8 + [int64][BitConverter]::ToUInt64($d, $at + 4 + $n)
    }

    $added = New-Object System.Collections.Generic.List[object]
    $at = 12
    for ($k = 0; $k -lt $count; $k++) {
        $n = [BitConverter]::ToUInt32($d, $at)
        $name = [System.Text.Encoding]::UTF8.GetString($d, $at + 4, $n)
        $size = [int][BitConverter]::ToUInt64($d, $at + 4 + $n)
        $at += 4 + $n + 8
        if (-not $index.ContainsKey($name)) {
            $slash = $name.IndexOf('/')
            $base = if ($slash -ge 0) { $name.Substring($slash + 1) } else { '' }
            if (-not $index.ContainsKey($base) -or [int]$index[$base][1] -ne $size) {
                throw "${name}: cannot find a matching $base ($size bytes) in the base model"
            }
            $boff = [int]$index[$base][0]
            if ($script:UseNativeXor) {
                $bytes = [LumivoNrXor]::XorCopy($orig, $boff, $d, $at, $size)
            } else {
                $bytes = New-Object byte[] $size
                for ($i = 0; $i -lt $size; $i++) { $bytes[$i] = $orig[$boff + $i] -bxor $d[$at + $i] }
            }
            $added.Add(@($name, $bytes))
        } else {
            if ([int]$index[$name][1] -ne $size) {
                throw "${name}: size mismatch (expected $size bytes)"
            }
            $off = [int]$index[$name][0]
            if ($script:UseNativeXor) {
                [LumivoNrXor]::XorInPlace($pack, $off, $d, $at, $size)
            } else {
                for ($i = 0; $i -lt $size; $i++) { $pack[$off + $i] = $pack[$off + $i] -bxor $d[$at + $i] }
            }
        }
        $at += $size
    }
    if ($at -ne $d.Length) {
        throw "${deltaPath}: extra bytes at the end of the patch ($($d.Length - $at))"
    }

    if ($added.Count -gt 0) {
        $grow = 0
        foreach ($e in $added) { $grow += 4 + [System.Text.Encoding]::UTF8.GetByteCount($e[0]) + 16 }
        $ms = New-Object System.IO.MemoryStream
        $bw = New-Object System.IO.BinaryWriter($ms)
        $bw.Write($pack, 0, 8)
        $bw.Write([uint32]($countPack + $added.Count))
        $bw.Write($pack, 12, 4)
        $pos = 16
        for ($k = 0; $k -lt $countPack; $k++) {
            $n = [BitConverter]::ToUInt32($pack, $pos)
            $bw.Write($pack, $pos, 4 + $n)
            $bw.Write([uint64]([BitConverter]::ToUInt64($pack, $pos + 4 + $n) + $grow))
            $bw.Write([uint64]([BitConverter]::ToUInt64($pack, $pos + 12 + $n)))
            $pos += 4 + $n + 16
        }
        $end = [uint64]($pack.Length + $grow)
        foreach ($e in $added) {
            $nb = [System.Text.Encoding]::UTF8.GetBytes($e[0])
            $bw.Write([uint32]$nb.Length)
            $bw.Write($nb)
            $bw.Write([uint64]$end)
            $bw.Write([uint64]$e[1].Length)
            $end += [uint64]$e[1].Length
        }
        $bw.Write($pack, $indexEnd, $pack.Length - $indexEnd)
        foreach ($e in $added) { $bw.Write([byte[]]$e[1]) }
        $bw.Flush()
        $pack = $ms.ToArray()
        $bw.Dispose()
    }
    [System.IO.File]::WriteAllBytes($outPackPath, $pack)
}

function Extract-FromDll([string]$dllPath, [string]$workOutDir) {
    New-Item -ItemType Directory -Force -Path $workOutDir | Out-Null
    & $ExtractExe $dllPath $workOutDir | ForEach-Object { Say "  [extract] $_" }
    $exCode = $LASTEXITCODE
    $sPath = Join-Path $workOutDir 'CC_SILVER_AARDWOLD.bin'
    $mPath = Join-Path $workOutDir 'CC_SMALL_FP8.bin'
    $okSilver = ($exCode -eq 0) -and (Test-Sha $sPath $ShaModel)
    $okSmall  = ($exCode -eq 0) -and (Test-Sha $mPath $ShaSmall)
    return @{
        ExitCode = $exCode
        SilverOk = $okSilver
        SmallOk  = $okSmall
        Silver   = $sPath
        Small    = $mPath
    }
}

$needExtract = $Force -or ($Dll -ne '') -or (-not (Test-Sha $OutSilver $ShaModel)) -or (-not (Test-Sha $OutSmall $ShaSmall))
if ($needExtract) {
    if (-not $Dll) {
        $autoCands = New-Object System.Collections.Generic.List[string]
        $seenCands = New-Object 'System.Collections.Generic.HashSet[string]' ([System.StringComparer]::OrdinalIgnoreCase)
        $addCand = {
            param([string]$p)
            if (-not $p) { return }
            $full = [IO.Path]::GetFullPath($p)
            if ($seenCands.Add($full)) { $autoCands.Add($full) }
        }
        $addRuntimeDlls = {
            param([string]$rtDir)
            if (-not $rtDir) { return }
            & $addCand (Join-Path $rtDir 'amd-nr-rdna3\nvngx_dlssnr.dll')
            & $addCand (Join-Path $rtDir 'experimental\nr-ampere\nvngx_dlssnr.dll')
            & $addCand (Join-Path $rtDir 'experimental\nvngx_dlssnr.dll')
            & $addCand (Join-Path $rtDir 'experimental\nr-original\nvngx_dlssnr.dll')
        }
        & $addCand (Join-Path $ToolsDir 'nvngx_dlssnr.dll')
        & $addCand (Join-Path $LumivoRoot 'nvngx_dlssnr.dll')
        $mochiParent = Split-Path -Parent $OutDir
        $rdna3Dir = if ($mochiParent) { Split-Path -Parent $mochiParent } else { '' }
        $runtimeFromOut = if ($rdna3Dir) { Split-Path -Parent $rdna3Dir } else { '' }
        if ($runtimeFromOut) { & $addRuntimeDlls $runtimeFromOut }
        foreach ($root in @($ToolsDir, $LumivoRoot)) {
            & $addRuntimeDlls (Join-Path $root 'runtime')
            & $addRuntimeDlls (Join-Path $root 'app\runtime')
            foreach ($vDir in (Get-NewestVersionDirectories $root)) {
                & $addRuntimeDlls (Join-Path $vDir.FullName 'runtime')
            }
        }
        foreach ($c in $autoCands) {
            if (Test-Path -LiteralPath $c -PathType Leaf) {
                $Dll = $c
                Say "Detected local DLL: $Dll"
                break
            }
        }
    }
    if (-not $Dll) {
        Say 'This bundle does not include NVIDIA proprietary model weights. The first run needs to read the official NVIDIA nvngx_dlssnr.dll once (version 310.9.16 recommended)'
        Say 'or an official Lumivo archive (weight data is only extracted offline; the DLL is never run).'
        Say ''
        Add-Type -AssemblyName System.Windows.Forms
        $dlg = New-Object System.Windows.Forms.OpenFileDialog
        $dlg.Title = 'Select nvngx_dlssnr.dll (310.9.16) or an official Lumivo/DLSS .zip archive that contains it'
        $dlg.Filter = 'nvngx_dlssnr.dll or zip (*.dll;*.zip)|*.dll;*.zip'
        if ($dlg.ShowDialog() -ne [System.Windows.Forms.DialogResult]::OK) {
            Fail 'No nvngx_dlssnr.dll or archive selected. Cancelled.'
        }
        $Dll = $dlg.FileName
    }

    $Dll = $Dll.Trim('"')
    if (-not (Test-Path -LiteralPath $Dll -PathType Leaf)) {
        Fail "File not found: $Dll"
    }
    $srcPath = (Resolve-Path -LiteralPath $Dll).Path
    $work = Join-Path ([System.IO.Path]::GetTempPath()) ('lumivo-m11-models-' + [guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory -Force -Path $work | Out-Null

    try {
        $extRes = $null
        if ([System.IO.Path]::GetExtension($srcPath) -ieq '.zip') {
            Say "Looking for and extracting nvngx_dlssnr.dll from the archive: $srcPath"
            Add-Type -AssemblyName System.IO.Compression.FileSystem
            $zip = [System.IO.Compression.ZipFile]::OpenRead($srcPath)
            try {
                $entries = @($zip.Entries | Where-Object {
                    (-not $_.FullName.EndsWith('/')) -and
                    ([System.IO.Path]::GetFileName($_.FullName) -ieq 'nvngx_dlssnr.dll')
                })
                if ($entries.Count -eq 0) {
                    Fail "nvngx_dlssnr.dll not found in the archive: $srcPath"
                }
                $ranked = $entries | Sort-Object {
                    $fn = $_.FullName.Replace('\', '/').ToLowerInvariant()
                    if ($fn -like '*amd-nr-rdna3*') { 0 }
                    elseif ($fn -like '*nr-ampere*') { 1 }
                    elseif ($fn -like '*experimental*') { 2 }
                    elseif ($fn -like '*nr-original*') { 4 }
                    else { 3 }
                }
                $idx = 0
                foreach ($entry in $ranked) {
                    $idx++
                    $tmpDll = Join-Path $work "cand_${idx}_nvngx_dlssnr.dll"
                    $inStream = $entry.Open()
                    try {
                        $outFs = [System.IO.File]::Create($tmpDll)
                        try { $inStream.CopyTo($outFs) } finally { $outFs.Close() }
                    } finally {
                        $inStream.Close()
                    }
                    Say "Trying to extract ($idx/$($ranked.Count)): $($entry.FullName)"
                    $tryRes = Extract-FromDll $tmpDll (Join-Path $work "out_$idx")
                    Remove-Item -LiteralPath $tmpDll -Force -ErrorAction SilentlyContinue
                    if ($tryRes.SilverOk -and $tryRes.SmallOk) {
                        $extRes = $tryRes
                        break
                    }
                    if ($tryRes.SilverOk -and (-not $extRes)) {
                        $extRes = $tryRes
                    }
                }
            } finally {
                $zip.Dispose()
            }
        } else {
            Say "Extracting base model weights from the DLL: $srcPath"
            $extRes = Extract-FromDll $srcPath (Join-Path $work 'out')
        }

        if (-not $extRes -or -not $extRes.SilverOk) {
            Fail 'Could not extract a valid CC_SILVER_AARDWOLD.bin from the selected DLL (use nvngx_dlssnr.dll from NVIDIA 310.9.16 or 310.8.0)'
        }
        Copy-Item -LiteralPath $extRes.Silver -Destination $OutSilver -Force
        Ok "  [OK] CC_SILVER_AARDWOLD.bin generated and verified"
        if ($extRes.SmallOk) {
            Copy-Item -LiteralPath $extRes.Small -Destination $OutSmall -Force
            Ok "  [OK] CC_SMALL_FP8.bin generated and verified"
        } else {
            Warn '  [WARN] This DLL only contains 310.8.0 (CC_SILVER_AARDWOLD); CC_SMALL_FP8.bin was not generated (use the 310.9.16 DLL instead).'
        }
    } finally {
        Remove-Item -LiteralPath $work -Recurse -Force -ErrorAction SilentlyContinue
    }
}

# Build CC_SMALL_FP8_EXPERIMENTAL.bin via XOR delta
if ((Test-Sha $OutSmall $ShaSmall) -and ($Force -or -not (Test-Sha $OutExp $ShaExp))) {
    Say 'Building CC_SMALL_FP8_EXPERIMENTAL.bin ...'
    $tmpExp = "$OutExp.tmp"
    Apply-NrWeightDelta $OutSmall $ExpDelta $tmpExp
    if (-not (Test-Sha $tmpExp $ShaExp)) {
        Remove-Item -LiteralPath $tmpExp -Force -ErrorAction SilentlyContinue
        Fail 'CC_SMALL_FP8_EXPERIMENTAL.bin checksum mismatch'
    }
    Move-Item -LiteralPath $tmpExp -Destination $OutExp -Force
    Ok '  [OK] CC_SMALL_FP8_EXPERIMENTAL.bin verified'
}

# Build CC_SILVER_AARDWOLD_OPTIMIZED.bin via XOR delta
if ((Test-Sha $OutSilver $ShaModel) -and ($Force -or -not (Test-Sha $OutOpt $ShaOpt))) {
    Say 'Building CC_SILVER_AARDWOLD_OPTIMIZED.bin ...'
    $tmpOpt = "$OutOpt.tmp"
    Apply-NrWeightDelta $OutSilver $OptDelta $tmpOpt
    if (-not (Test-Sha $tmpOpt $ShaOpt)) {
        Remove-Item -LiteralPath $tmpOpt -Force -ErrorAction SilentlyContinue
        Fail 'CC_SILVER_AARDWOLD_OPTIMIZED.bin checksum mismatch'
    }
    Move-Item -LiteralPath $tmpOpt -Destination $OutOpt -Force
    Ok '  [OK] CC_SILVER_AARDWOLD_OPTIMIZED.bin verified'
}

# Build CC_SILVER_AARDWOLD_OPTIMIZED_INT4.bin via dlssnr-int4-weights.exe
if ((Test-Sha $OutOpt $ShaOpt) -and ($Force -or -not (Test-Sha $OutInt4 $ShaInt4))) {
    Say 'Generating the INT4 layered weight pack CC_SILVER_AARDWOLD_OPTIMIZED_INT4.bin ...'
    $tmpInt4 = "$OutInt4.tmp"
    & $Int4Exe $OutOpt $Int4Data $tmpInt4 | ForEach-Object { Say "  [int4] $_" }
    if ($LASTEXITCODE -ne 0 -or -not (Test-Sha $tmpInt4 $ShaInt4)) {
        Remove-Item -LiteralPath $tmpInt4 -Force -ErrorAction SilentlyContinue
        Fail 'CC_SILVER_AARDWOLD_OPTIMIZED_INT4.bin generation or verification failed'
    }
    Move-Item -LiteralPath $tmpInt4 -Destination $OutInt4 -Force
    Ok '  [OK] CC_SILVER_AARDWOLD_OPTIMIZED_INT4.bin verified'
}

Say ''
Say '=== DLSSNR-AMD 0.0.9m11 model verification summary ==='
$missingCount = 0
foreach ($k in $ExpectedMap.Keys) {
    $info = $ExpectedMap[$k]
    if (Test-Sha $info.Path $info.Sha) {
        $sz = (Get-Item -LiteralPath $info.Path).Length
        Ok ("  [OK] {0,-39} {1,12:N0} bytes  SHA256={2}" -f $k, $sz, $info.Sha.Substring(0, 12))
    } else {
        $missingCount++
        Warn ("  [MISSING] {0,-34} (needs 310.9.16 nvngx_dlssnr.dll)" -f $k)
    }
}

if ($missingCount -gt 0) {
    Fail "$missingCount models were not generated or verified; retry with nvngx_dlssnr.dll from NVIDIA 310.9.16."
}

Ok ''
Ok 'All 5 model weights are ready; you can now start Lumivo.exe directly!'
Finish 0
