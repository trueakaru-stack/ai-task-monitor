param(
 [Parameter(Mandatory=$true)][ValidateSet('kimi','deepseek','hermes')][string]$Provider,
 [Parameter(Mandatory=$true)][string]$AppRoot
)
$ErrorActionPreference='Stop'
$ProgressPreference='SilentlyContinue'
[Console]::OutputEncoding=[Text.UTF8Encoding]::new($false)
try{
 $modules=@{kimi='KimiRuntime.ps1';deepseek='DeepSeekRuntime.ps1';hermes='HermesRuntime.ps1'}
 $names=@{kimi='Get-KimiRuntimeContext';deepseek='Get-DeepSeekRuntimeContext';hermes='Get-HermesRuntimeContext'}
 if(-not [IO.Path]::IsPathRooted($AppRoot)){throw 'Invalid discovery request.'}
 # Do not leave a hung lookup behind if its owning monitor is terminated.
 # The start time protects against reusing an unrelated process with the same ID.
 $ownerId=0;$ownerStarted=[long]0
 if(-not [int]::TryParse($env:AITM_PROVIDER_DISCOVERY_OWNER,[ref]$ownerId) -or
    -not [long]::TryParse($env:AITM_PROVIDER_DISCOVERY_OWNER_START,[ref]$ownerStarted)){throw 'Invalid discovery owner.'}
 $owner=[Diagnostics.Process]::GetProcessById($ownerId)
 if($owner.StartTime.ToUniversalTime().Ticks -ne $ownerStarted){throw 'The discovery owner changed.'}
 $waitMethod=[Diagnostics.Process].GetMethod('WaitForExit',[Type[]]@())
 $killMethod=[Diagnostics.Process].GetMethod('Kill',[Type[]]@())
 $wait=[Delegate]::CreateDelegate([Threading.ThreadStart],$owner,$waitMethod)
 $kill=[Delegate]::CreateDelegate([Threading.ThreadStart],[Diagnostics.Process]::GetCurrentProcess(),$killMethod)
 $watchdog=[Threading.Thread]::new([Threading.ThreadStart][Delegate]::Combine($wait,$kill))
 $watchdog.IsBackground=$true;$watchdog.Start()
 if($env:AITM_PROVIDER_DISCOVERY_ENTERED){
  $entered=[Threading.EventWaitHandle]::OpenExisting($env:AITM_PROVIDER_DISCOVERY_ENTERED)
  $release=[Threading.EventWaitHandle]::OpenExisting($env:AITM_PROVIDER_DISCOVERY_RELEASE)
  try{[void]$entered.Set();if(-not $release.WaitOne(30000)){throw 'Synthetic discovery timed out.'}}finally{$entered.Dispose();$release.Dispose()}
 }
 . (Join-Path (Join-Path $AppRoot 'integrations') $modules[$Provider])
 $context=& $names[$Provider] -AppRoot $AppRoot
 $json=ConvertTo-Json -InputObject ([PSCustomObject]@{ok=$true;context=$context}) -Compress -Depth 5
 [Console]::Out.WriteLine($json)
}catch{[Console]::Error.Write('Provider discovery failed.');exit 1}
