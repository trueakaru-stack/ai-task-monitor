# Installation discovery can touch slow PATH entries or network shares. Run
# it in an owned, hidden process so it cannot block other source snapshots or
# keep the monitor alive when a network share stops responding.
if($env:AITM_PROVIDER_DISCOVERY_ENTERED){try{Signal-DiscoveryFixtureStage 'provider-enter'}catch{}}
function Start-ProviderDiscovery {
 param(
  [Parameter(Mandatory=$true)][ValidateSet('kimi','deepseek','hermes')][string]$Provider,
  [Parameter(Mandatory=$true)][string]$AppRoot,
  $FixtureGate=$null
 )
 if($null -ne $FixtureGate){
  if($FixtureGate.Entered -isnot [Threading.EventWaitHandle] -or $FixtureGate.Release -isnot [Threading.EventWaitHandle] -or
     $FixtureGate.EnteredName -cnotmatch '^Local\\AITM-Discovery-([0-9a-f]{32})-entered$'){throw 'Invalid synthetic discovery gate.'}
  if($FixtureGate.ReleaseName -cne ('Local\AITM-Discovery-'+$Matches[1]+'-release')){throw 'Invalid synthetic discovery gate.'}
 }
 $root=[IO.Path]::GetFullPath($AppRoot).TrimEnd('\')
 $hostFile=Join-Path (Join-Path $root 'integrations') 'ProviderDiscoveryHost.ps1'
 if($root.Contains('"') -or $hostFile.Contains('"') -or -not [IO.File]::Exists($hostFile)){throw 'Provider discovery host is unavailable.'}
 $start=[Diagnostics.ProcessStartInfo]::new()
 $start.FileName=[IO.Path]::Combine([Environment]::GetFolderPath('System'),'WindowsPowerShell\v1.0\powershell.exe')
 $start.Arguments='-NoProfile -NonInteractive -ExecutionPolicy Bypass -File "'+$hostFile+'" -Provider '+$Provider+' -AppRoot "'+$root+'"'
 $start.UseShellExecute=$false;$start.CreateNoWindow=$true;$start.WindowStyle=[Diagnostics.ProcessWindowStyle]::Hidden
 $start.RedirectStandardOutput=$true;$start.RedirectStandardError=$true
 $start.StandardOutputEncoding=[Text.UTF8Encoding]::new($false);$start.StandardErrorEncoding=[Text.UTF8Encoding]::new($false)
 $owner=[Diagnostics.Process]::GetCurrentProcess()
 try{
  $start.EnvironmentVariables['AITM_PROVIDER_DISCOVERY_OWNER']=[string]$owner.Id
  $start.EnvironmentVariables['AITM_PROVIDER_DISCOVERY_OWNER_START']=[string]$owner.StartTime.ToUniversalTime().Ticks
 }finally{$owner.Dispose()}
 [void]$start.EnvironmentVariables.Remove('AITM_PROVIDER_DISCOVERY_ENTERED');[void]$start.EnvironmentVariables.Remove('AITM_PROVIDER_DISCOVERY_RELEASE')
 if($null -ne $FixtureGate){$start.EnvironmentVariables['AITM_PROVIDER_DISCOVERY_ENTERED']=$FixtureGate.EnteredName;$start.EnvironmentVariables['AITM_PROVIDER_DISCOVERY_RELEASE']=$FixtureGate.ReleaseName}
 $process=[Diagnostics.Process]::Start($start)
 try{
  $output=$process.StandardOutput.ReadToEndAsync();$errors=$process.StandardError.ReadToEndAsync()
  return [PSCustomObject]@{Process=$process;Output=$output;Errors=$errors;Started=[DateTimeOffset]::UtcNow;TimedOut=$false}
 }catch{try{if(-not $process.HasExited){$process.Kill()}}catch{};$process.Dispose();throw}
}

function Receive-ProviderDiscovery {
 param([Parameter(Mandatory=$true)]$Discovery)
 try{
  if(-not $Discovery.Process.HasExited){
   if(([DateTimeOffset]::UtcNow-$Discovery.Started).TotalSeconds -ge 30){
    $Discovery.TimedOut=$true
    try{if(-not $Discovery.Process.HasExited){$Discovery.Process.Kill()}}catch{}
   }
   return $null
  }
  if(-not $Discovery.Output.IsCompleted -or -not $Discovery.Errors.IsCompleted){
   if(([DateTimeOffset]::UtcNow-$Discovery.Started).TotalSeconds -lt 30){return $null}
   $Discovery.TimedOut=$true
  }
  if($Discovery.TimedOut){$Discovery.Process.Dispose();return [PSCustomObject]@{Context=$null;Failed=$true}}
  try{
   $output=$Discovery.Output.GetAwaiter().GetResult();$errors=$Discovery.Errors.GetAwaiter().GetResult()
   if($Discovery.Process.ExitCode -ne 0 -or $output.Length -gt 131072 -or $errors.Length -gt 0){throw 'Provider discovery returned invalid output.'}
   $result=$output | ConvertFrom-Json -ErrorAction Stop
   if($null -eq $result -or $null -eq $result.PSObject.Properties['ok'] -or $result.ok -isnot [bool] -or -not $result.ok -or $null -eq $result.PSObject.Properties['context']){throw 'Provider discovery returned invalid output.'}
   return [PSCustomObject]@{Context=$result.context;Failed=$false}
  }finally{$Discovery.Process.Dispose()}
 }catch{try{$Discovery.Process.Dispose()}catch{};return [PSCustomObject]@{Context=$null;Failed=$true}}
}

function Stop-ProviderDiscovery {
 param($Discovery)
 if($null -eq $Discovery){return}
 try{if(-not $Discovery.Process.HasExited){$Discovery.Process.Kill()}}catch{}
 try{$Discovery.Process.Dispose()}catch{}
}
if($env:AITM_PROVIDER_DISCOVERY_ENTERED){try{Signal-DiscoveryFixtureStage 'provider-ready'}catch{}}
