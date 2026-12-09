param([Parameter(Mandatory)][string]$EvidenceDirectory)
$ErrorActionPreference='Stop'
Import-Module (Join-Path $PSHOME 'Modules/Microsoft.PowerShell.Utility/Microsoft.PowerShell.Utility.psd1') -Force
$encoding=New-Object System.Text.UTF8Encoding($false)
$root=[IO.Path]::GetFullPath($EvidenceDirectory)
$summary=@{units='MiB = 1048576 bytes';allocationOwner='unconfirmed';notes=@(
    'DXGI and WDDM are separate process accounting sources. They do not equal physical board residency.',
    'Tracked resources cover selected graph/NR textures and graph uploads only; not Qt/decoder/SDK internal allocations.',
    'User markers annotate phases; use engine logs to verify actual changes. Whole-session endpoints mix stages and are not a steady-state leak rate.')}
$lines=New-Object 'System.Collections.Generic.List[string]'
$lines.Add('Lumivo VRAM diagnostic summary (root cause unconfirmed; this alone cannot prove a driver leak)')
function Add-Range($Rows,$TimeColumn,$ValueColumn,$Label){
    if($Rows.Count -lt 2){$lines.Add($Label+': not enough valid samples');return $null}
    $first=$Rows[0];$last=$Rows[-1];$seconds=([double]$last.$TimeColumn-[double]$first.$TimeColumn)/1000
    if($seconds -le 0){$lines.Add($Label+': time span too short');return $null}
    $begin=[double]$first.$ValueColumn/1MB;$end=[double]$last.$ValueColumn/1MB
    $peak=($Rows | ForEach-Object {[double]$_.$ValueColumn/1MB} | Measure-Object -Maximum).Maximum
    $result=@{samples=$Rows.Count;seconds=$seconds;firstMiB=$begin;lastMiB=$end;peakMiB=$peak;netMiB=$end-$begin;endpointMiBPerMinute=($end-$begin)*60/$seconds}
    $lines.Add(('{0}: {1:N1} → {2:N1} MiB, peak {3:N1}, net change {4:N1}; {5:N1} s / {6} samples' -f $Label,$begin,$end,$peak,($end-$begin),$seconds,$Rows.Count))
    return $result
}
$dxgiFile=Join-Path $root 'dxgi-memory.csv'
if(Test-Path -LiteralPath $dxgiFile){
    $rows=@(Import-Csv -LiteralPath $dxgiFile)
    $summary.dxgi=@()
    foreach($group in @($rows | Group-Object luid,generation,segment)){
        $valid=@($group.Group | Where-Object {$_.queryHr -eq '0' -and $_.usageBytes -ne ''})
        $range=Add-Range $valid 'tickMs' 'usageBytes' ('DXGI '+$group.Name)
        $summary.dxgi+=@{identity=$group.Name;failedSamples=@($group.Group | Where-Object {$_.queryHr -ne '0'}).Count;range=$range}
    }
    if($rows.Count){
        $last=$rows[-1];$summary.trackedAtLastSample=@{created=$last.trackedCreated;destroyed=$last.trackedDestroyed;live=$last.trackedLive;bytesEstimate=$last.trackedBytesEstimate;attachFailures=$last.attachFailures;unknownSizes=$last.unknownSizes}
        $lines.Add(('Tracked resources at last sample: created {0}, destroyed {1}, live {2}, estimated allocation {3:N1} MiB (not total VRAM)' -f $last.trackedCreated,$last.trackedDestroyed,$last.trackedLive,([double]$last.trackedBytesEstimate/1MB)))
    }
}else{$lines.Add('DXGI: no file; no video may have been opened yet, or device creation failed.')}
$processFile=Join-Path $root 'process-memory.jsonl'
if(Test-Path -LiteralPath $processFile){
    $samples=@(Get-Content -LiteralPath $processFile -Encoding UTF8 | ForEach-Object {$_ | ConvertFrom-Json} | Where-Object {$_.type -eq 'sample'})
    $wddm=@($samples | Where-Object {$_.gpuAvailable} | ForEach-Object {
        [pscustomobject]@{elapsedMs=$_.elapsedMs;dedicated=($_.gpu | Measure-Object DedicatedUsage -Sum).Sum;shared=($_.gpu | Measure-Object SharedUsage -Sum).Sum;phase=$_.phase}
    })
    $summary.wddmDedicated=Add-Range $wddm 'elapsedMs' 'dedicated' 'WDDM Dedicated (all instances combined)'
    $summary.wddmShared=Add-Range $wddm 'elapsedMs' 'shared' 'WDDM Shared (all instances combined)'
    $summary.gpuUnavailableSamples=@($samples | Where-Object {-not $_.gpuAvailable}).Count
    $summary.markedPhases=@()
    # Each contiguous phase is kept separate; repeated phase names are never merged.
    $phaseRows=@();$phaseName=$null;$ordinal=0
    foreach($row in $wddm+@([pscustomobject]@{phase='__end__'})){
        if($row.phase -ne $phaseName -and $phaseRows.Count){
            $ordinal++;$range=Add-Range $phaseRows 'elapsedMs' 'dedicated' ('Marked phase '+$ordinal+' '+$phaseName)
            $summary.markedPhases+=@{ordinal=$ordinal;phase=$phaseName;wddmDedicated=$range};$phaseRows=@()
        }
        $phaseName=$row.phase;if($row.phase -ne '__end__'){$phaseRows+=,$row}
    }
}
$lines.Add('If growth continues: keep the same PID and record the recovery after turning NR off / stopping playback; no need to wait until VRAM runs out.')
$lines.Add('Just return the evidence ZIP; the raw JSONL/CSV and engine logs matter more than this summary.')
[IO.File]::WriteAllText((Join-Path $root 'summary.txt'),($lines -join [Environment]::NewLine),$encoding)
[IO.File]::WriteAllText((Join-Path $root 'summary.json'),($summary | ConvertTo-Json -Depth 14),$encoding)
