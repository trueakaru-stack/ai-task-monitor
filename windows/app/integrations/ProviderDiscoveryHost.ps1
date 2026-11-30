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
 if($name -cnotin @('module-start','module-start-return','path-inner-start','path-inner-end','path-outer-start','path-outer-end','module-path-ready','hermes-import-start','hermes-management-end','hermes-utility-end','runtime-enter','strict-ready','provider-enter','provider-ready','module-ready','node-start','node-command-end','node-end','kimi-start','kimi-command-end','kimi-end','context-ready','serialize-start','serialize-end','stdout-start','stdout-end')){return}
 if($env:AITM_PROVIDER_DISCOVERY_ENTERED -cnotmatch '^Local\\AITM-Discovery-([0-9a-f]{32})-entered$'){return}
 try{
  $signal=[Threading.EventWaitHandle]::OpenExisting('Local\AITM-Discovery-'+$Matches[1]+'-'+$name)
  try{[void]$signal.Set()}finally{$signal.Dispose()}
 }catch{}
}
function Convert-DiscoveryResponse {
 param([Parameter(Mandatory=$true)][ValidateSet('kimi','deepseek','hermes')][string]$Provider,$Context)
 $fields=@{
  kimi=@('Node','Home','Assets','Anchor','Bridge')
  deepseek=@('Node','Home','Assets','Anchor','Pnpm','Bridge')
  hermes=@('Home','Project','Python','Assets','Bridge','Managed')
 }
 $selected=$null
 if($null -ne $Context){
  $selected=@{}
  foreach($name in $fields[$Provider]){
   $property=$Context.PSObject.Properties[$name]
   if($null -eq $property){throw 'Invalid discovery context.'}
   $value=$property.Value
   if(($name -ceq 'Managed' -and $value -isnot [bool]) -or ($name -cne 'Managed' -and $value -isnot [string])){throw 'Invalid discovery context.'}
   if($name -ceq 'Managed'){$selected[$name]=[bool]$value}else{$selected[$name]=[string]$value}
  }
 }
 $serializerType=[type]::GetType('System.Web.Script.Serialization.JavaScriptSerializer, System.Web.Extensions, Version=4.0.0.0, Culture=neutral, PublicKeyToken=31bf3856ad364e35',$true)
 $serializer=[Activator]::CreateInstance($serializerType)
 return $serializer.Serialize(@{ok=$true;context=$selected})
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
 if($Provider -ceq 'hermes'){
  # The verified Hermes discovery path uses built-in PowerShell commands.
  # Load only the system modules directly, without searching module paths.
  if($env:AITM_PROVIDER_DISCOVERY_ENTERED){Signal-DiscoveryFixtureStage 'hermes-import-start'}
  $management=[IO.Path]::Combine($PSHOME,'Modules','Microsoft.PowerShell.Management','Microsoft.PowerShell.Management.psd1')
  Import-Module -Name $management -ErrorAction Stop
  if($env:AITM_PROVIDER_DISCOVERY_ENTERED){Signal-DiscoveryFixtureStage 'hermes-management-end'}
  $utility=[IO.Path]::Combine($PSHOME,'Modules','Microsoft.PowerShell.Utility','Microsoft.PowerShell.Utility.psd1')
  Import-Module -Name $utility -ErrorAction Stop
  if($env:AITM_PROVIDER_DISCOVERY_ENTERED){Signal-DiscoveryFixtureStage 'hermes-utility-end'}
 }
 . $modulePath
 if($env:AITM_PROVIDER_DISCOVERY_ENTERED){Signal-DiscoveryFixtureStage 'module-ready'}
 $context=& $names[$Provider] -AppRoot $AppRoot
 if($env:AITM_PROVIDER_DISCOVERY_ENTERED){Signal-DiscoveryFixtureStage 'context-ready'}
 if($env:AITM_PROVIDER_DISCOVERY_ENTERED){Signal-DiscoveryFixtureStage 'serialize-start'}
 $json=Convert-DiscoveryResponse -Provider $Provider -Context $context
 if($env:AITM_PROVIDER_DISCOVERY_ENTERED){Signal-DiscoveryFixtureStage 'serialize-end'}
 if($env:AITM_PROVIDER_DISCOVERY_ENTERED){Signal-DiscoveryFixtureStage 'stdout-start'}
 [Console]::Out.WriteLine($json)
 if($env:AITM_PROVIDER_DISCOVERY_ENTERED){Signal-DiscoveryFixtureStage 'stdout-end'}
}catch{[Console]::Error.Write('Provider discovery failed.');exit 1}
