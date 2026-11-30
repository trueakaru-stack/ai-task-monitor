$ErrorActionPreference='Stop'
Set-StrictMode -Version 2.0
if($env:CI -cne 'true' -or $env:GITHUB_ACTIONS -cne 'true' -or
   $env:RUNNER_ENVIRONMENT -cne 'github-hosted' -or $env:RUNNER_OS -cne 'Windows' -or
   $env:GITHUB_REPOSITORY -cne 'trueakaru-stack/ai-task-monitor' -or
   $env:GITHUB_EVENT_NAME -cne 'push' -or
   $env:GITHUB_REF -cne 'refs/heads/codex/defender-scan-6c33ceb'){
 throw 'This check requires the dedicated disposable GitHub-hosted Windows runner.'
}
$before=Get-MpPreference -ErrorAction Stop
$exclusions=@($before.ExclusionPath | Where-Object {$_})
if(@($before.ExclusionExtension | Where-Object {$_}).Count -or @($before.ExclusionProcess | Where-Object {$_}).Count){
 throw 'Unexpected Defender exclusions; cannot prepare a controlled comparison.'
}
foreach($item in $exclusions){
 if($item -cnotmatch '^[A-Za-z]:\\$'){throw 'Unexpected Defender path exclusion; no changes made.'}
}
# Standard hosted images may exclude whole drives and disable realtime scanning.
# Only strengthen protection on this disposable runner.
Set-MpPreference -DisableRealtimeMonitoring $false -ErrorAction Stop
foreach($item in $exclusions){Remove-MpPreference -ExclusionPath $item -ErrorAction Stop}
$clock=[Diagnostics.Stopwatch]::StartNew()
do{
 $after=Get-MpPreference -ErrorAction Stop
 $state=Get-MpComputerStatus -ErrorAction Stop
 if(-not @($after.ExclusionPath | Where-Object {$_}).Count -and
    -not @($after.ExclusionExtension | Where-Object {$_}).Count -and
    -not @($after.ExclusionProcess | Where-Object {$_}).Count -and
    $state.AMServiceEnabled -and $state.AntivirusEnabled -and
    $state.RealTimeProtectionEnabled -and $state.AMRunningMode -ceq 'Normal'){break}
 [Threading.Thread]::Sleep(1000)
}while($clock.ElapsedMilliseconds -lt 30000)
if(@($after.ExclusionPath | Where-Object {$_}).Count -or
   @($after.ExclusionExtension | Where-Object {$_}).Count -or
   @($after.ExclusionProcess | Where-Object {$_}).Count -or
   -not $state.AMServiceEnabled -or -not $state.AntivirusEnabled -or
   -not $state.RealTimeProtectionEnabled -or $state.AMRunningMode -cne 'Normal'){
 throw 'Active Defender protection without exclusions could not be established.'
}
try{Update-MpSignature -ErrorAction Stop}catch{Write-Output 'Signature update unavailable; using installed definitions.'}
$state=Get-MpComputerStatus -ErrorAction Stop
Write-Output ('Defender active; engine='+$state.AMEngineVersion+'; signatures='+$state.AntivirusSignatureVersion+'.')
$root=[IO.Path]::GetFullPath($env:RUNNER_TEMP)
if(-not [IO.Directory]::Exists($root) -or ([IO.File]::GetAttributes($root) -band [IO.FileAttributes]::ReparsePoint)){
 throw 'Runner temporary storage is unavailable or redirected.'
}
$fixture=[IO.Path]::Combine($root,('aitm-defender-selftest-'+[guid]::NewGuid().ToString('N')))
[void][IO.Directory]::CreateDirectory($fixture)
$samplePath=[IO.Path]::Combine($fixture,'eicar-test.com')
$sample='X5O!P%@AP[4\PZX54(P^)7CC)7}'+'$EICAR-STANDARD-ANTIVIRUS-TEST-FILE!$H+H*'
try{[IO.File]::WriteAllText($samplePath,$sample,[Text.Encoding]::ASCII)}catch{Write-Output 'The standard test file was blocked during creation.'}
$found=$false
$clock.Restart()
do{
 $found=@(Get-MpThreatDetection -ErrorAction Stop | Where-Object {
  $matched=$false
  foreach($resource in @($_.Resources)){if($resource -and ([string]$resource).IndexOf($samplePath,[StringComparison]::OrdinalIgnoreCase) -ge 0){$matched=$true}}
  $matched
 }).Count -gt 0
 if($found){break}
 [Threading.Thread]::Sleep(500)
}while($clock.ElapsedMilliseconds -lt 15000)
if(-not $found){throw 'The standard Defender self-test was not detected; the candidate scan is unverified.'}
Write-Output 'Standard Defender self-test detected on disposable runner.'