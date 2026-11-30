param(
 [Parameter(Mandatory=$true)][ValidateSet('kimi','deepseek','hermes')][string]$Provider,
 [Parameter(Mandatory=$true)][string]$AppRoot
)
$ErrorActionPreference='Stop'
$ProgressPreference='SilentlyContinue'
[Console]::OutputEncoding=[Text.UTF8Encoding]::new($false)
# These named checkpoints exist only in explicitly gated synthetic tests.
# No file, environment value or provider data is written to the checkpoint.
function Signal-DiscoveryFixtureStage([string]$name){
 if($name -cnotin @('module-start','module-start-return','path-inner-start','path-inner-end','path-outer-start','path-outer-end','module-path-ready','runtime-enter','strict-ready','provider-enter','provider-ready','module-ready','node-start','node-command-end','node-end','kimi-start','kimi-command-end','kimi-end','context-ready')){return}
 if($env:AITM_PROVIDER_DISCOVERY_ENTERED -cnotmatch '^Local\\AITM-Discovery-([0-9a-f]{32})-entered$'){return}
 try{
  $signal=[Threading.EventWaitHandle]::OpenExisting('Local\AITM-Discovery-'+$Matches[1]+'-'+$name)
  try{[void]$signal.Set()}finally{$signal.Dispose()}
 }catch{}
}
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
 if($env:AITM_PROVIDER_DISCOVERY_ENTERED){Signal-DiscoveryFixtureStage 'module-start'}
 if($env:AITM_PROVIDER_DISCOVERY_ENTERED){Signal-DiscoveryFixtureStage 'module-start-return'}
 if($env:AITM_PROVIDER_DISCOVERY_ENTERED){Signal-DiscoveryFixtureStage 'path-inner-start'}
 $integrationPath=[IO.Path]::Combine($AppRoot,'integrations')
 if($env:AITM_PROVIDER_DISCOVERY_ENTERED){Signal-DiscoveryFixtureStage 'path-inner-end'}
 if($env:AITM_PROVIDER_DISCOVERY_ENTERED){Signal-DiscoveryFixtureStage 'path-outer-start'}
 $modulePath=[IO.Path]::Combine($integrationPath,$modules[$Provider])
 if($env:AITM_PROVIDER_DISCOVERY_ENTERED){Signal-DiscoveryFixtureStage 'path-outer-end'}
 if($env:AITM_PROVIDER_DISCOVERY_ENTERED){Signal-DiscoveryFixtureStage 'module-path-ready'}
 . $modulePath
 if($env:AITM_PROVIDER_DISCOVERY_ENTERED){Signal-DiscoveryFixtureStage 'module-ready'}
 $context=& $names[$Provider] -AppRoot $AppRoot
 if($env:AITM_PROVIDER_DISCOVERY_ENTERED){Signal-DiscoveryFixtureStage 'context-ready'}
 $json=ConvertTo-Json -InputObject ([PSCustomObject]@{ok=$true;context=$context}) -Compress -Depth 5
 [Console]::Out.WriteLine($json)
}catch{[Console]::Error.Write('Provider discovery failed.');exit 1}
