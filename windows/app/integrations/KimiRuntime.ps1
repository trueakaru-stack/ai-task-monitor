if($env:AITM_PROVIDER_DISCOVERY_ENTERED){try{Signal-DiscoveryFixtureStage 'runtime-enter'}catch{}}
Set-StrictMode -Version 2.0
if($env:AITM_PROVIDER_DISCOVERY_ENTERED){try{Signal-DiscoveryFixtureStage 'strict-ready'}catch{}}
. ([IO.Path]::Combine($PSScriptRoot,'ProviderDiscovery.ps1'))

# Match only the two fixed executable names in the process PATH. Empty PATH
# entries do not imply the current directory; an explicit '.' still does.
function Find-KimiApplication {
 param([Parameter(Mandatory=$true)][ValidateSet('node.exe','kimi.cmd')][string]$Name)
 $search=[Environment]::GetEnvironmentVariable('PATH','Process')
 if([string]::IsNullOrEmpty($search)){return}
 $seen=[Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
 foreach($directory in $search.Split(';')){
  if([string]::IsNullOrEmpty($directory)){continue}
  try{$candidate=[IO.Path]::Combine($directory,$Name)}catch{continue}
  if([IO.File]::Exists($candidate) -and $seen.Add($candidate)){$candidate}
 }
}

# Discover only npm installations with an identifiable executable and manifest.
function Get-KimiRuntimeContext {
 param([Parameter(Mandatory=$true)][string]$AppRoot)
 if($env:AITM_PROVIDER_DISCOVERY_ENTERED){try{Signal-DiscoveryFixtureStage 'node-start'}catch{}}
 $nodes=@(Find-KimiApplication 'node.exe')
 if($env:AITM_PROVIDER_DISCOVERY_ENTERED){try{Signal-DiscoveryFixtureStage 'node-command-end'}catch{}}
 $node=if($nodes.Count){[string]$nodes[0]}else{''}
 if($env:AITM_PROVIDER_DISCOVERY_ENTERED){try{Signal-DiscoveryFixtureStage 'node-end'}catch{}}
 if($env:AITM_PROVIDER_DISCOVERY_ENTERED){try{Signal-DiscoveryFixtureStage 'kimi-start'}catch{}}
 $commands=@(Find-KimiApplication 'kimi.cmd')
 if($env:AITM_PROVIDER_DISCOVERY_ENTERED){try{Signal-DiscoveryFixtureStage 'kimi-command-end'}catch{}}
 if($env:AITM_PROVIDER_DISCOVERY_ENTERED){try{Signal-DiscoveryFixtureStage 'kimi-end'}catch{}}
 $roots=[Collections.Generic.List[string]]::new()
 foreach($command in $commands){$roots.Add([IO.Path]::GetDirectoryName([string]$command))}
 if($env:APPDATA){$roots.Add([IO.Path]::Combine($env:APPDATA,'npm'))}
 $anchor=''
 foreach($root in $roots){
  $candidate=[IO.Path]::Combine($root,'node_modules\@moonshot-ai\kimi-code\package.json')
  if([IO.File]::Exists([IO.Path]::Combine($root,'kimi.cmd')) -and [IO.File]::Exists($candidate)){$anchor=$candidate;break}
 }
 $kimiHome=if($env:KIMI_CODE_HOME -and $env:KIMI_CODE_HOME.Trim()){
  $configured=$env:KIMI_CODE_HOME.Trim()
  if($configured -notmatch '^(?:[A-Za-z]:[\\/]|[\\/]{2}[^\\/.?][^\\/]*[\\/][^\\/]+(?:[\\/]|$))'){return $null}
  try{[IO.Path]::GetFullPath($configured)}catch{return $null}
 }elseif($env:USERPROFILE){[IO.Path]::Combine($env:USERPROFILE,'.kimi-code')}else{''}
 $integrations=[IO.Path]::Combine($AppRoot,'integrations')
 $assets=[IO.Path]::Combine($integrations,'kimi-plugin')
 $bridge=[IO.Path]::Combine($integrations,'kimi-setup.mjs')
 if(-not $node -or -not $anchor -or -not $kimiHome -or -not [IO.File]::Exists($bridge) -or -not [IO.Directory]::Exists($assets)){return $null}
 return [PSCustomObject]@{Node=[IO.Path]::GetFullPath($node);Home=[IO.Path]::GetFullPath($kimiHome);Assets=[IO.Path]::GetFullPath($assets);Anchor=[IO.Path]::GetFullPath($anchor);Bridge=[IO.Path]::GetFullPath($bridge)}
}

function Start-KimiRuntimeRequest {
 param([Parameter(Mandatory=$true)]$Context)
 $body=@{home=[string]$Context.Home;assets=[string]$Context.Assets;installAnchor=[string]$Context.Anchor} | ConvertTo-Json -Compress
 $start=[Diagnostics.ProcessStartInfo]::new()
 $start.FileName=[string]$Context.Node;$start.Arguments='"'+[string]$Context.Bridge+'"'
 $start.WorkingDirectory=[string]$Context.Assets
 $start.UseShellExecute=$false;$start.CreateNoWindow=$true;$start.WindowStyle=[Diagnostics.ProcessWindowStyle]::Hidden
 $start.RedirectStandardInput=$true;$start.RedirectStandardOutput=$true;$start.RedirectStandardError=$true
 $start.StandardOutputEncoding=[Text.UTF8Encoding]::new($false);$start.StandardErrorEncoding=[Text.UTF8Encoding]::new($false)
 $process=[Diagnostics.Process]::Start($start)
 try{
  $output=$process.StandardOutput.ReadToEndAsync();$errors=$process.StandardError.ReadToEndAsync()
  $bytes=[Text.Encoding]::UTF8.GetBytes($body)
  $process.StandardInput.BaseStream.Write($bytes,0,$bytes.Length);$process.StandardInput.Close()
  return [PSCustomObject]@{Process=$process;Output=$output;Errors=$errors;Started=[DateTimeOffset]::UtcNow}
 }catch{$process.Dispose();throw}
}

function Receive-KimiRuntimeRequest {
 param([Parameter(Mandatory=$true)]$Request)
 if(-not $Request.Process.HasExited){
  if(([DateTimeOffset]::UtcNow-$Request.Started).TotalSeconds -lt 30){return $null}
  try{$Request.Process.Kill()}catch{};$Request.Process.Dispose();throw 'Kimi source check timed out.'
 }
 if(-not $Request.Output.IsCompleted -or -not $Request.Errors.IsCompleted){
  if(([DateTimeOffset]::UtcNow-$Request.Started).TotalSeconds -lt 30){return $null}
  $Request.Process.Dispose();throw 'Kimi source output timed out.'
 }
 try{
  $output=$Request.Output.GetAwaiter().GetResult();$errors=$Request.Errors.GetAwaiter().GetResult()
  if($output.Length -gt 131072 -or $errors.Length -gt 0){throw 'Kimi source check returned invalid output.'}
  $response=$output | ConvertFrom-Json
  if($null -eq $response -or $response.ok -isnot [bool]){throw 'Kimi source check returned invalid output.'}
  if(-not $response.ok){return [PSCustomObject]@{Ok=$false;Error=[string]$response.error;Result=$null}}
  if($Request.Process.ExitCode -ne 0){throw 'Kimi source check failed.'}
  return [PSCustomObject]@{Ok=$true;Error='';Result=$response.result}
 }finally{$Request.Process.Dispose()}
}

function New-KimiMonitorController {
 param([Parameter(Mandatory=$true)][string]$AppRoot,$FixtureContext=$null,$FixtureDiscoveryGate=$null)
 return [PSCustomObject]@{AppRoot=$AppRoot;FixtureContext=$FixtureContext;FixtureDiscoveryGate=$FixtureDiscoveryGate;Discovery=$null;Context=$null;Request=$null;State='disconnected';Scope='';SeenScope='';Scanned=$false;LastError='';NextScan=[DateTimeOffset]::MinValue}
}

function Update-KimiMonitorController {
 param([Parameter(Mandatory=$true)]$Controller,[DateTimeOffset]$Now=[DateTimeOffset]::UtcNow)
 if($null -ne $Controller.Request){
  try{$reply=Receive-KimiRuntimeRequest $Controller.Request}
  catch{$reply=[PSCustomObject]@{Ok=$false;Error='operation-failed';Result=$null}}
  if($null -ne $reply){
   $Controller.Request=$null
   if($reply.Ok -and $null -ne $reply.Result -and $null -ne $reply.Result.PSObject.Properties['state']){
    $state=[string]$reply.Result.state
    $scope=if($null -ne $reply.Result.PSObject.Properties['scope']){[string]$reply.Result.scope}else{''}
    if($state -notin @('connected','disconnected','disabled') -or ($state -eq 'connected' -and $scope -cnotmatch '^[a-f0-9]{32}$') -or ($state -ne 'connected' -and $scope)){$Controller.LastError='invalid-response'}
    else{
     $Controller.State=$state;$Controller.Scope=$scope;$Controller.Scanned=$true;$Controller.LastError=''
     if($state -eq 'connected'){$Controller.SeenScope=$scope}else{$Controller.SeenScope=''}
    }
   }elseif($reply.Ok){$Controller.LastError='invalid-response'}else{$Controller.LastError=[string]$reply.Error}
   $Controller.NextScan=$Now.AddSeconds(15)
  }
 }
 if($null -eq $Controller.Request -and $Now -ge $Controller.NextScan){
  try{
   if($null -ne $Controller.FixtureContext){$Controller.Context=$Controller.FixtureContext}
   else{
    if($null -eq $Controller.Discovery){$Controller.Discovery=Start-ProviderDiscovery -Provider 'kimi' -AppRoot $Controller.AppRoot -FixtureGate $Controller.FixtureDiscoveryGate;return}
    $found=Receive-ProviderDiscovery $Controller.Discovery
    if($null -eq $found){if(($Now-$Controller.Discovery.Started).TotalSeconds -ge 30){$Controller.LastError='operation-failed'};return}
    $Controller.Discovery=$null
    if($found.Failed){throw 'Kimi discovery failed.'}
    $Controller.Context=$found.Context
   }
   if($null -eq $Controller.Context){$Controller.LastError='installation-unconfirmed';$Controller.NextScan=$Now.AddSeconds(15);return}
   $Controller.Request=Start-KimiRuntimeRequest $Controller.Context
  }catch{$Controller.LastError='operation-failed';$Controller.NextScan=$Now.AddSeconds(15)}
 }
}

function Get-KimiMonitorConnectionState {
 param([Parameter(Mandatory=$true)]$Controller)
 if($Controller.LastError){return $(if($Controller.SeenScope){'error'}else{'disconnected'})}
 return $(if($Controller.Scanned -and $Controller.State -eq 'connected'){'connected'}else{'disconnected'})
}

function Get-KimiAllowedScopes {
 param([Parameter(Mandatory=$true)]$Controller)
 if(-not $Controller.LastError -and $Controller.State -eq 'connected' -and $Controller.Scope -cmatch '^[a-f0-9]{32}$'){return @($Controller.Scope)}
 return @()
}

function Get-KimiUncertainScopes {
 param([Parameter(Mandatory=$true)]$Controller)
 if($Controller.LastError -and $Controller.SeenScope -cmatch '^[a-f0-9]{32}$'){return @($Controller.SeenScope)}
 return @()
}

function Stop-KimiMonitorController {
 param([Parameter(Mandatory=$true)]$Controller)
 Stop-ProviderDiscovery $Controller.Discovery;$Controller.Discovery=$null
 if($null -eq $Controller.Request){return}
 $process=$Controller.Request.Process
 try{if(-not $process.HasExited){$process.Kill()}}catch{}
 try{$process.Dispose()}catch{}
 $Controller.Request=$null
}
