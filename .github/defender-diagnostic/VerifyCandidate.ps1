param(
 [Parameter(Mandatory=$true)][string]$CandidateDirectory,
 [Parameter(Mandatory=$true)][string]$ExpectedCommit,
 [Parameter(Mandatory=$true)][string]$ExpectedSha256
)
$ErrorActionPreference='Stop'
Set-StrictMode -Version 2.0
if($env:CI -cne 'true' -or $env:GITHUB_ACTIONS -cne 'true' -or $env:RUNNER_ENVIRONMENT -cne 'github-hosted' -or $env:RUNNER_OS -cne 'Windows'){
 throw 'This check requires a disposable hosted Windows runner.'
}
if($ExpectedCommit -cnotmatch '^[a-f0-9]{40}$'){throw 'Invalid expected source revision.'}
if($ExpectedSha256 -cnotmatch '^[a-f0-9]{64}$'){throw 'Invalid expected installer hash.'}
$runner=[IO.Path]::GetFullPath($env:RUNNER_TEMP).TrimEnd('\')+'\'
$root=[IO.Path]::GetFullPath($CandidateDirectory).TrimEnd('\')+'\'
if(-not $root.StartsWith($runner,[StringComparison]::OrdinalIgnoreCase)){throw 'Candidate is outside runner temporary storage.'}
foreach($item in @([IO.DirectoryInfo]::new($root.TrimEnd('\')))){
 for($dir=$item;$null -ne $dir -and $dir.FullName.Length -ge $runner.TrimEnd('\').Length;$dir=$dir.Parent){
  if(-not $dir.Exists -or ($dir.Attributes -band [IO.FileAttributes]::ReparsePoint)){throw 'Candidate directory is unavailable or redirected.'}
 }
}
$installer=[IO.Path]::Combine($root,'AITaskMonitorSetup.exe')
$hashFile=[IO.Path]::Combine($root,'SHA256SUMS-windows.txt')
$commitFile=[IO.Path]::Combine($root,'SOURCE-REVISION.txt')
foreach($path in @($installer,$hashFile,$commitFile)){
 if(-not [IO.File]::Exists($path) -or (([IO.File]::GetAttributes($path) -band [IO.FileAttributes]::ReparsePoint) -ne 0)){throw 'Candidate or provenance file is missing or redirected.'}
}
if([IO.File]::ReadAllText($commitFile).Trim() -cne $ExpectedCommit){throw 'Candidate source revision does not match.'}
$line=[IO.File]::ReadAllText($hashFile).Trim()
if($line -cnotmatch '^([a-f0-9]{64})  AITaskMonitorSetup\.exe$'){throw 'Invalid candidate hash record.'}
$expectedHash=$Matches[1]
if($expectedHash -cne $ExpectedSha256){throw 'Candidate hash record differs from the independently verified installer.'}
if((Get-FileHash -LiteralPath $installer -Algorithm SHA256).Hash.ToLowerInvariant() -cne $expectedHash){throw 'Candidate hash does not match.'}
$status=Get-MpComputerStatus -ErrorAction Stop
if(-not $status.AMServiceEnabled -or -not $status.AntivirusEnabled -or -not $status.RealTimeProtectionEnabled -or $status.AMRunningMode -cne 'Normal'){
 throw 'Microsoft Defender Antivirus is not active; the scan is unverified.'
}
Write-Output ('Defender active; engine='+$status.AMEngineVersion+'; signatures='+$status.AntivirusSignatureVersion+'; source='+$ExpectedCommit+'; sha256='+$expectedHash+'.')
$platform=[IO.Path]::Combine([Environment]::GetFolderPath('CommonApplicationData'),'Microsoft','Windows Defender','Platform')
$selected=$null
if([IO.Directory]::Exists($platform)){
 $candidates=foreach($directory in [IO.Directory]::EnumerateDirectories($platform)){
  $name=[IO.Path]::GetFileName($directory);$versionText=($name -split '-')[0];$version=$null
  if([Version]::TryParse($versionText,[ref]$version)){
   $binary=[IO.Path]::Combine($directory,'MpCmdRun.exe')
   if([IO.File]::Exists($binary)){[PSCustomObject]@{Version=$version;Name=$name;Path=$binary}}
  }
 }
 $selected=@($candidates | Sort-Object -Property Version,Name -Descending | Select-Object -First 1)
}
$tool=if($null -ne $selected -and $selected.Count){[string]$selected[0].Path}else{[IO.Path]::Combine([Environment]::GetFolderPath('ProgramFiles'),'Windows Defender','MpCmdRun.exe')}
if(-not [IO.File]::Exists($tool)){throw 'Defender scan command is unavailable.'}
$signature=Get-AuthenticodeSignature -LiteralPath $tool
if($signature.Status -ne 'Valid' -or $null -eq $signature.SignerCertificate -or $signature.SignerCertificate.Subject -notmatch '(?i)Microsoft'){
 throw 'Defender scan command signature could not be verified.'
}
function Invoke-Defender([string]$arguments){
 $start=[Diagnostics.ProcessStartInfo]::new();$start.FileName=$tool;$start.Arguments=$arguments
 $start.UseShellExecute=$false;$start.CreateNoWindow=$true;$start.RedirectStandardOutput=$true;$start.RedirectStandardError=$true
 $process=[Diagnostics.Process]::Start($start)
 try{
  $output=$process.StandardOutput.ReadToEndAsync();$errors=$process.StandardError.ReadToEndAsync()
  if(-not $process.WaitForExit(120000)){try{if(-not $process.HasExited){$process.Kill()}}catch{};throw 'The Defender command timed out.'}
  if(-not $output.Wait(2000) -or -not $errors.Wait(2000)){throw 'The Defender command output did not close.'}
  return [PSCustomObject]@{ExitCode=$process.ExitCode;Output=$output.Result;Errors=$errors.Result}
 }finally{$process.Dispose()}
}
if($installer.Contains('"')){throw 'Invalid candidate path.'}
$exclusion=Invoke-Defender ('-CheckExclusion -Path "'+$installer+'"')
if($exclusion.ExitCode -ne 1 -or $exclusion.Output -notmatch '(?i)\bis not excluded\b'){
 throw 'Cannot establish that the exact candidate is outside Defender exclusions.'
}
$scanStart=[DateTime]::Now.AddSeconds(-5)
$scan=Invoke-Defender ('-Scan -ScanType 3 -File "'+$installer+'"')
Write-Output ('Defender custom scan command exited with code '+$scan.ExitCode+'.')
$log='Microsoft-Windows-Windows Defender/Operational'
$started=@{};$finished=@{};$cancelled=@{}
$clock=[Diagnostics.Stopwatch]::StartNew()
do{
 $events=@(Get-WinEvent -FilterHashtable @{LogName=$log;Id=1000,1001,1002;StartTime=$scanStart} -ErrorAction SilentlyContinue)
 foreach($event in $events){
  $xml=[xml]$event.ToXml();$data=@{}
  foreach($entry in $xml.Event.EventData.Data){$data[$entry.GetAttribute('Name')]=[string]$entry.'#text'}
  $id=[string]$data['Scan ID'];if(-not $id){continue}
  if($event.Id -eq 1000 -and ([string]$data['Scan Resources']).IndexOf($installer,[StringComparison]::OrdinalIgnoreCase) -ge 0){$started[$id]=$true}
  if($event.Id -eq 1001){$finished[$id]=$true}
  if($event.Id -eq 1002){$cancelled[$id]=$true}
 }
 $matched=@($started.Keys | Where-Object {$finished.ContainsKey($_)})
 if($matched.Count){break}
 [Threading.Thread]::Sleep(250)
}while($clock.ElapsedMilliseconds -lt 15000)
$matching=@(Get-MpThreatDetection -ErrorAction Stop | Where-Object {
 $found=$false
 foreach($resource in @($_.Resources)){if($null -ne $resource -and ([string]$resource).IndexOf($installer,[StringComparison]::OrdinalIgnoreCase) -ge 0){$found=$true}}
 $found
})
if($matching.Count){
 foreach($item in $matching){
  $threat=Get-MpThreat -ThreatID $item.ThreatID -ErrorAction SilentlyContinue
  $name=if($null -ne $threat){[string]$threat.ThreatName}else{'unavailable'}
  Write-Output ('Defender detected the candidate: threat='+$name+'; id='+$item.ThreatID+'.')
 }
 throw 'Defender reported a detection for the candidate.'
}
if($scan.ExitCode -ne 0){throw 'Defender custom scan returned an error or requires action.'}
if(-not $started.Count -or -not $matched.Count){throw 'A completed Defender scan of the exact file could not be confirmed.'}
foreach($id in $started.Keys){if($cancelled.ContainsKey($id)){throw 'A Defender scan of the candidate was cancelled.'}}
if(-not [IO.File]::Exists($installer) -or (Get-FileHash -LiteralPath $installer -Algorithm SHA256).Hash.ToLowerInvariant() -cne $expectedHash){throw 'The candidate changed or became unavailable after scanning.'}
Write-Output 'Defender completed a custom scan of the exact candidate; no matching detection was reported and the SHA-256 remained unchanged.'
