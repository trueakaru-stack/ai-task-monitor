$ErrorActionPreference='Stop'
Set-StrictMode -Version 2.0
. (Join-Path $PSScriptRoot 'Enter-SyntheticTestProcess.ps1')
$fixture=Enter-SyntheticTestProcess 'provider-discovery' $PSCommandPath
$appRoot=[IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..\app'))
foreach($name in @('KimiRuntime.ps1','DeepSeekRuntime.ps1','HermesRuntime.ps1')){. (Join-Path $appRoot ('integrations\'+$name))}
function Require([bool]$condition,[string]$message){if(-not $condition){throw $message}}
function Wait-Discovery($discovery,[string]$label='unlabelled',$gate=$null){
 $watch=[Diagnostics.Stopwatch]::StartNew();$result=$null
 while($null -eq $result -and $watch.ElapsedMilliseconds -lt 15000){$result=Receive-ProviderDiscovery $discovery;if($null -eq $result){[Threading.Thread]::Sleep(20)}}
 if($null -eq $result){
  $stages='not-instrumented';$cpu='unavailable'
  if($null -ne $gate){$observed=foreach($entry in $gate.StageEvents.GetEnumerator()){if($entry.Value.WaitOne(0)){[string]$entry.Key}};$stages=if(@($observed).Count){@($observed) -join ','}else{'none'}}
  try{$cpu=[string][int64]$discovery.Process.TotalProcessorTime.TotalMilliseconds}catch{}
  throw ('Synthetic provider discovery did not finish: '+$label+'; stages='+$stages+'; cpu-ms='+$cpu+'.')
 }
 return $result
}
function Wait-KimiDiscovery($controller,[string]$stage){
 $watch=[Diagnostics.Stopwatch]::StartNew()
 while($null -ne $controller.Discovery -and $watch.ElapsedMilliseconds -lt 15000){Update-KimiMonitorController $controller;[Threading.Thread]::Sleep(20)}
 if($null -ne $controller.Discovery){
  $deadlineMs=$watch.ElapsedMilliseconds
  $discovery=$controller.Discovery;$exited='unavailable'
  try{$exited=[string]$discovery.Process.HasExited}catch{}
  $bootstrap='not-instrumented'
  $stages='none';$cpu='unavailable'
  if($null -ne $controller.FixtureDiscoveryGate){
   $bootstrap=[string]$controller.FixtureDiscoveryGate.Entered.WaitOne(0)
   if($null -ne $controller.FixtureDiscoveryGate.PSObject.Properties['StageEvents']){
    $observed=foreach($entry in $controller.FixtureDiscoveryGate.StageEvents.GetEnumerator()){if($entry.Value.WaitOne(0)){[string]$entry.Key}}
    if(@($observed).Count){$stages=@($observed) -join ','}
   }
  }
  try{$cpu=[string][int64]$discovery.Process.TotalProcessorTime.TotalMilliseconds}catch{}
  $lateMs='not-observed';$lateStages='not-observed';$lateCpu='not-observed';$lateExited='not-observed';$lateExitCode='not-observed'
  if($stage -ceq 'absent' -and $null -ne $controller.FixtureDiscoveryGate){
   # The test has already failed its 15-second limit. Observe the same owned
   # synthetic process without polling or changing the product's 30-second
   # timeout, so diagnostics cannot turn a failed test into a pass.
   $lateWatch=[Diagnostics.Stopwatch]::StartNew()
   do{
    try{if($discovery.Process.HasExited){break}}catch{break}
    [Threading.Thread]::Sleep(50)
   }while($lateWatch.ElapsedMilliseconds -lt 20000)
   $lateMs=[string]($deadlineMs+$lateWatch.ElapsedMilliseconds)
   $observed=foreach($entry in $controller.FixtureDiscoveryGate.StageEvents.GetEnumerator()){if($entry.Value.WaitOne(0)){[string]$entry.Key}}
   $lateStages=if(@($observed).Count){@($observed) -join ','}else{'none'}
   try{$lateCpu=[string][int64]$discovery.Process.TotalProcessorTime.TotalMilliseconds}catch{$lateCpu='unavailable'}
   try{$lateExited=[string]$discovery.Process.HasExited;if($discovery.Process.HasExited){$lateExitCode=[string]$discovery.Process.ExitCode}}catch{$lateExited='unavailable'}
  }
  throw ('Synthetic Kimi discovery did not finish at '+$stage+' after '+$deadlineMs+' ms; bootstrap='+$bootstrap+' stages='+$stages+' cpu-ms='+$cpu+' exited='+$exited+' output='+$discovery.Output.IsCompleted+' errors='+$discovery.Errors.IsCompleted+'; observation-ms='+$lateMs+' stages='+$lateStages+' cpu-ms='+$lateCpu+' exited='+$lateExited+' exit-code='+$lateExitCode+'.')
 }
 Write-Output ('Synthetic Kimi discovery '+$stage+': '+$watch.ElapsedMilliseconds+' ms.')
}
function Wait-ControllerDiscovery($controller,[scriptblock]$update){
 $watch=[Diagnostics.Stopwatch]::StartNew()
 while($null -ne $controller.Discovery -and $watch.ElapsedMilliseconds -lt 15000){& $update $controller;[Threading.Thread]::Sleep(20)}
 if($null -ne $controller.Discovery){throw 'Synthetic provider discovery did not finish.'}
}
function New-DiscoveryGate {
 $prefix='Local\AITM-Discovery-'+[guid]::NewGuid().ToString('N')
 return [PSCustomObject]@{EnteredName=($prefix+'-entered');ReleaseName=($prefix+'-release');Entered=[Threading.EventWaitHandle]::new($false,[Threading.EventResetMode]::ManualReset,($prefix+'-entered'));Release=[Threading.EventWaitHandle]::new($false,[Threading.EventResetMode]::ManualReset,($prefix+'-release'))}
}
function Add-DiscoveryStages($gate,[string]$provider){
 [void]($gate|Add-Member NoteProperty StageEvents ([ordered]@{}))
 $prefix=$gate.EnteredName.Substring(0,$gate.EnteredName.Length-'-entered'.Length)
 $names=@('module-start','module-start-return','path-inner-start','path-inner-end','path-outer-start','path-outer-end','module-path-ready','provider-enter','provider-ready','module-ready','context-ready','serialize-start','serialize-end','stdout-start','stdout-end')
 if($provider -ceq 'kimi'){$names+=@('runtime-enter','strict-ready','node-start','node-command-end','node-end','kimi-start','kimi-command-end','kimi-end')}
 if($provider -ceq 'hermes'){$names+=@('hermes-import-start','hermes-management-end','hermes-utility-end')}
 foreach($name in $names){$gate.StageEvents[$name]=[Threading.EventWaitHandle]::new($false,[Threading.EventResetMode]::ManualReset,($prefix+'-'+$name))}
}
$unicode=-join @(0x41f,0x440,0x43e,0x432,0x435,0x440,0x43a,0x430 | ForEach-Object {[char]$_})
$bin=Join-Path $fixture ('bin-'+$unicode);[void][IO.Directory]::CreateDirectory($bin)
$env:PATH=$bin;$env:KIMI_CODE_HOME=Join-Path $fixture ('kimi-'+$unicode);$env:DSH_HOME=Join-Path $fixture ('dsh-'+$unicode);$env:HERMES_HOME=Join-Path $fixture ('hermes-'+$unicode)
$bootstrapGate=New-DiscoveryGate
Add-DiscoveryStages $bootstrapGate 'kimi'
[void]$bootstrapGate.Release.Set()
$controller=New-KimiMonitorController -AppRoot $appRoot -FixtureDiscoveryGate $bootstrapGate
$traceGates=[Collections.Generic.List[object]]::new();$pending=@{}
try{
 # Check the wire response separately from process startup, including string
 # escaping and booleans. Values here are synthetic and never used as paths.
 $source=Join-Path $appRoot 'integrations\ProviderDiscoveryHost.ps1'
 $tokens=$null;$parseErrors=$null
 $ast=[Management.Automation.Language.Parser]::ParseFile($source,[ref]$tokens,[ref]$parseErrors)
 if($parseErrors.Count){throw 'The discovery host could not be parsed.'}
 $convert=$ast.Find({param($item) $item -is [Management.Automation.Language.FunctionDefinitionAst] -and $item.Name -ceq 'Convert-DiscoveryResponse'},$true)
 if($null -eq $convert){throw 'The discovery response serializer is missing.'}
 . ([scriptblock]::Create($convert.Extent.Text))
 $wireNull=Convert-DiscoveryResponse 'kimi' $null | ConvertFrom-Json
 Require ($wireNull.ok -is [bool] -and $wireNull.ok -and $null -eq $wireNull.context) 'A missing discovery context changed its wire representation.'
 $quoted=('C:\synthetic\'+$unicode+' "quoted"')
 foreach($case in @(
  [PSCustomObject]@{Provider='kimi';Context=[PSCustomObject]@{Node=$quoted;Home=$quoted;Assets=$quoted;Anchor=$quoted;Bridge=$quoted}},
  [PSCustomObject]@{Provider='deepseek';Context=[PSCustomObject]@{Node=$quoted;Home=$quoted;Assets=$quoted;Anchor=$quoted;Pnpm=$quoted;Bridge=$quoted}},
  [PSCustomObject]@{Provider='hermes';Context=[PSCustomObject]@{Home=$quoted;Project=$quoted;Python=$quoted;Assets=$quoted;Bridge=$quoted;Managed=$false}}
 )){
  $wire=Convert-DiscoveryResponse $case.Provider $case.Context | ConvertFrom-Json
  Require ($wire.ok -is [bool] -and $wire.ok -and $null -ne $wire.context) 'A discovery context changed its wire representation.'
  Require (@($wire.context.PSObject.Properties).Count -eq @($case.Context.PSObject.Properties).Count) 'A discovery response changed its set of fields.'
  foreach($property in $case.Context.PSObject.Properties){Require ($wire.context.($property.Name) -ceq $property.Value) 'Discovery response data did not round-trip.'}
 }
 $managed=[PSCustomObject]@{Home=$quoted;Project=$quoted;Python=$quoted;Assets=$quoted;Bridge=$quoted;Managed=$true}
 $managedWire=Convert-DiscoveryResponse 'hermes' $managed | ConvertFrom-Json
 Require ($managedWire.context.Managed -is [bool] -and $managedWire.context.Managed) 'A true managed flag did not round-trip.'
 $invalid=[PSCustomObject]@{Home=$quoted;Project=$quoted;Python=$quoted;Assets=$quoted;Bridge=$quoted;Managed='false'}
 $rejected=$false;try{[void](Convert-DiscoveryResponse 'hermes' $invalid)}catch{$rejected=$true}
 Require $rejected 'An invalid discovery response value was accepted.'
 Update-KimiMonitorController $controller
 Require ($null -ne $controller.Discovery) 'An absent installation was not checked in the background.'
 Wait-KimiDiscovery $controller 'absent'
 Require ($bootstrapGate.Entered.WaitOne(0)) 'The synthetic Kimi process did not reach its startup checkpoint.'
 foreach($event in $bootstrapGate.StageEvents.Values){Require ($event.WaitOne(0)) 'The synthetic Kimi startup checkpoints were incomplete.'}
 $controller.FixtureDiscoveryGate=$null
 Require ($controller.LastError -ceq 'installation-unconfirmed' -and $null -eq $controller.Request) 'An absent installation was treated as connected.'
 # Exercise the actual child host from an installation directory with Unicode
 # and spaces. The separate UNC check compares path construction only: it
 # must never contact a network share during this synthetic test.
 $unicodeApp=Join-Path $fixture ('app '+$unicode)
 $unicodeIntegrations=Join-Path $unicodeApp 'integrations'
 [void][IO.Directory]::CreateDirectory($unicodeIntegrations)
 foreach($name in @('ProviderDiscoveryHost.ps1','ProviderDiscovery.ps1','KimiRuntime.ps1')){
  [IO.File]::Copy((Join-Path $appRoot ('integrations\'+$name)),(Join-Path $unicodeIntegrations $name))
 }
 $unicodeGate=New-DiscoveryGate;Add-DiscoveryStages $unicodeGate 'kimi';[void]$unicodeGate.Release.Set();$traceGates.Add($unicodeGate)
 $unicodeDiscovery=Start-ProviderDiscovery -Provider kimi -AppRoot $unicodeApp -FixtureGate $unicodeGate
 try{
  $unicodeResult=Wait-Discovery $unicodeDiscovery 'unicode-kimi' $unicodeGate
  Require (-not $unicodeResult.Failed -and $null -eq $unicodeResult.Context) 'A Unicode installation directory failed discovery.'
 }finally{Stop-ProviderDiscovery $unicodeDiscovery}
 $uncRoot='\\server.invalid\share '+$unicode
 $uncModule=[IO.Path]::Combine([IO.Path]::Combine($uncRoot,'integrations'),'KimiRuntime.ps1')
 Require ($uncModule -ceq ($uncRoot+'\integrations\KimiRuntime.ps1')) 'A UNC installation path was combined incorrectly.'
 $kimiPackage=Join-Path $bin 'node_modules\@moonshot-ai\kimi-code';$dshPackage=Join-Path $bin 'node_modules\@deepseek-ai\dsh';$pnpmBin=Join-Path $bin 'node_modules\pnpm\bin'
 foreach($dir in @($kimiPackage,$dshPackage,$pnpmBin)){[void][IO.Directory]::CreateDirectory($dir)}
 foreach($name in @('node.exe','kimi.cmd','dsh.cmd','pnpm.cmd')){[IO.File]::WriteAllText((Join-Path $bin $name),'synthetic')}
 # The direct fixed-name search must preserve PATH order and the distinction
 # between an explicit current directory and empty PATH components. None of
 # these inert files is executed.
 $secondBin=Join-Path $fixture ('second '+$unicode);[void][IO.Directory]::CreateDirectory($secondBin)
 $currentNode=Join-Path $fixture 'node.exe';$secondNode=Join-Path $secondBin 'node.exe';$secondKimi=Join-Path $secondBin 'kimi.cmd'
 $secondDsh=Join-Path $secondBin 'dsh.cmd';$secondPnpm=Join-Path $secondBin 'pnpm.cmd'
 foreach($file in @($currentNode,$secondNode,$secondKimi,$secondDsh,$secondPnpm)){[IO.File]::WriteAllText($file,'synthetic')}
 $previousPath=$env:PATH;$previousLocation=(Get-Location).Path;$previousCurrent=[Environment]::CurrentDirectory
 try{
  Set-Location -LiteralPath $fixture;[Environment]::CurrentDirectory=$fixture
  $env:PATH=$secondBin+';'+$bin+';'+$secondBin
  foreach($entry in @(@('kimi','node.exe'),@('kimi','kimi.cmd'),@('deepseek','node.exe'),@('deepseek','dsh.cmd'),@('deepseek','pnpm.cmd'))){
   $name=[string]$entry[1]
   $found=if($entry[0] -ceq 'kimi'){@(Find-KimiApplication $name)}else{@(Find-DeepSeekApplication $name)}
   Require ($found.Count -eq 2 -and $found[0] -ceq (Join-Path $secondBin $name) -and $found[1] -ceq (Join-Path $bin $name)) 'The direct lookup did not preserve PATH order and uniqueness.'
  }
  $env:PATH=';';Require (@(Find-KimiApplication 'node.exe').Count -eq 0 -and @(Find-DeepSeekApplication 'node.exe').Count -eq 0) 'An empty PATH component searched the current directory.'
  $env:PATH='.';$found=@(Find-KimiApplication 'node.exe')
  Require ($found.Count -eq 1 -and [IO.Path]::GetFullPath($found[0]) -ceq $currentNode) 'An explicit current-directory PATH entry was lost.'
  $found=@(Find-DeepSeekApplication 'node.exe')
  Require ($found.Count -eq 1 -and [IO.Path]::GetFullPath($found[0]) -ceq $currentNode) 'DeepSeek lost an explicit current-directory PATH entry.'
  $env:PATH=[IO.Path]::GetFileName($bin);$found=@(Find-KimiApplication 'node.exe')
  Require ($found.Count -eq 1 -and [IO.Path]::GetFullPath($found[0]) -ceq (Join-Path $bin 'node.exe')) 'A relative Unicode PATH entry was lost.'
  $found=@(Find-DeepSeekApplication 'node.exe')
  Require ($found.Count -eq 1 -and [IO.Path]::GetFullPath($found[0]) -ceq (Join-Path $bin 'node.exe')) 'DeepSeek lost a relative Unicode PATH entry.'
  $env:PATH='"'+$bin+'"';Require (@(Find-KimiApplication 'node.exe').Count -eq 0) 'A quoted PATH entry was interpreted differently.'
 }finally{
  $env:PATH=$previousPath;Set-Location -LiteralPath $previousLocation;[Environment]::CurrentDirectory=$previousCurrent
  foreach($file in @($currentNode,$secondNode,$secondKimi,$secondDsh,$secondPnpm)){[IO.File]::Delete($file)}
  [IO.Directory]::Delete($secondBin)
 }
 [IO.File]::WriteAllText((Join-Path $kimiPackage 'package.json'),'{}')
 [IO.File]::WriteAllText((Join-Path $dshPackage 'package.json'),'{}')
 [IO.File]::WriteAllText((Join-Path $pnpmBin 'pnpm.mjs'),'synthetic')
 $project=Join-Path $env:HERMES_HOME 'hermes-agent'
 foreach($dir in @($env:HERMES_HOME,(Join-Path $project 'hermes_cli'),(Join-Path $project 'pm'),(Join-Path $project 'venv\Scripts'))){[void][IO.Directory]::CreateDirectory($dir)}
 foreach($file in @((Join-Path $env:HERMES_HOME 'config.yaml'),(Join-Path $project 'hermes_cli\active_sessions.py'),(Join-Path $project 'pm\publication.py'),(Join-Path $project 'venv\pyvenv.cfg'),(Join-Path $project 'venv\Scripts\python.exe'))){[IO.File]::WriteAllText($file,'synthetic')}
 $syntheticHermes=Get-HermesRuntimeContext -AppRoot $appRoot
 Require ($null -ne $syntheticHermes) 'The synthetic Hermes context was unavailable.'
 $syntheticWire=Convert-DiscoveryResponse 'hermes' $syntheticHermes | ConvertFrom-Json
 Require ($syntheticWire.context.Python -ceq (Join-Path $project 'venv\Scripts\python.exe')) 'The synthetic Hermes context changed during serialization.'
 $pendingGates=@{}
 foreach($provider in @('kimi','deepseek','hermes')){
  $gate=New-DiscoveryGate;Add-DiscoveryStages $gate $provider;[void]$gate.Release.Set();$traceGates.Add($gate);$pendingGates[$provider]=$gate
  $pending[$provider]=Start-ProviderDiscovery -Provider $provider -AppRoot $appRoot -FixtureGate $gate
 }
 $kimi=Wait-Discovery $pending.kimi 'kimi-installed' $pendingGates.kimi
 $deep=Wait-Discovery $pending.deepseek 'deepseek-installed' $pendingGates.deepseek
 $hermes=Wait-Discovery $pending.hermes 'hermes-installed' $pendingGates.hermes
 Require (-not $kimi.Failed -and $kimi.Context.Anchor -ceq (Join-Path $kimiPackage 'package.json')) 'Background Kimi discovery lost its npm installation.'
 Require (-not $deep.Failed -and $deep.Context.Anchor -ceq (Join-Path $dshPackage 'package.json') -and $deep.Context.Pnpm -ceq (Join-Path $pnpmBin 'pnpm.mjs')) 'Background DeepSeek discovery lost its npm installation.'
 Require (-not $hermes.Failed -and $hermes.Context.Python -ceq (Join-Path $project 'venv\Scripts\python.exe')) 'Background Hermes discovery lost its verified environment.'
 # A later installation must be found without restarting the monitor. The
 # bridge is replaced only in this isolated process; no fake executable runs.
 function Start-KimiRuntimeRequest {param($Context) return [PSCustomObject]@{Fixture=$true}}
 $controller.NextScan=[DateTimeOffset]::MinValue
 Update-KimiMonitorController $controller;Wait-KimiDiscovery $controller 'installed'
 Require ($null -ne $controller.Request -and $controller.Context.Anchor -ceq (Join-Path $kimiPackage 'package.json')) 'A newly installed Kimi was not rediscovered.'
 $controller.Request=$null
 $gate=New-DiscoveryGate
 $connected=New-KimiMonitorController -AppRoot $appRoot -FixtureDiscoveryGate $gate
 $connected.Scanned=$true;$connected.State='connected';$connected.Scope='a'*32;$connected.SeenScope='a'*32
 Update-KimiMonitorController $connected
 Require ($gate.Entered.WaitOne(10000)) 'The synthetic reconnect did not enter discovery.'
 $connected.Discovery.Started=[DateTimeOffset]::UtcNow.AddSeconds(-31)
 Update-KimiMonitorController $connected
 Require ((Get-KimiMonitorConnectionState $connected) -ceq 'error' -and @(Get-KimiUncertainScopes $connected).Count -eq 1) 'A delayed reconnect silently discarded the known scope.'
 Wait-KimiDiscovery $connected 'timed-out'
 $connected.FixtureDiscoveryGate=$null;$connected.NextScan=[DateTimeOffset]::MinValue
 Update-KimiMonitorController $connected;Wait-KimiDiscovery $connected 'recovered'
 Require ($null -ne $connected.Request) 'A delayed source did not resume after discovery.'
 $connected.Request=$null;Stop-KimiMonitorController $connected
 [void]$gate.Release.Set();$gate.Entered.Dispose();$gate.Release.Dispose()
 $script:deepReply=@{ok=$true;result=@(@{name='default';state='connected';scope=('b'*32);error=''})}|ConvertTo-Json -Depth 5 -Compress
 function Start-DeepSeekRuntimeRequest {
  param($Context,$Action,[string]$Profile='',[string]$ExpectedScope='')
  $output=[Threading.Tasks.TaskCompletionSource[string]]::new();$output.SetResult($script:deepReply)
  $errors=[Threading.Tasks.TaskCompletionSource[string]]::new();$errors.SetResult('')
  $process=[PSCustomObject]@{HasExited=$true;ExitCode=0};$process|Add-Member ScriptMethod Dispose {}
  return [PSCustomObject]@{Process=$process;Output=$output.Task;Errors=$errors.Task;Action=$Action;Profile=$Profile;ExpectedScope=$ExpectedScope;Started=[DateTimeOffset]::UtcNow;ExitObserved=$null}
 }
 $script:hermesReply=@{ok=$true;result=@(@{id='root';name='default';state='prepared';enabled=$true;scope=('c'*32)})}|ConvertTo-Json -Depth 5 -Compress
 function Start-HermesRuntimeRequest {
  param($Context,$Action,[string]$Profile='')
  $command=[PSCustomObject]@{Completed=$true;Json=$script:hermesReply}
  $command|Add-Member ScriptMethod GetResult {return [PSCustomObject]@{Ok=$true;Json=$this.Json}}
  $command|Add-Member ScriptMethod Dispose {}
  return [PSCustomObject]@{Command=$command;Action=$Action;Profile=$Profile}
 }
 $deepController=New-DeepSeekMonitorController -AppRoot $appRoot
 $hermesController=New-HermesMonitorController -AppRoot $appRoot
 foreach($case in @(
  [PSCustomObject]@{Name='deepseek';Controller=$deepController;Update={param($c) Update-DeepSeekMonitorController $c};State={param($c) Get-DeepSeekMonitorConnectionState $c};Scopes={param($c) @(Get-DeepSeekAllowedScopes $c)};Uncertain={param($c) @(Get-DeepSeekUncertainScopes $c)};Stop={param($c) Stop-DeepSeekMonitorController $c}},
  [PSCustomObject]@{Name='hermes';Controller=$hermesController;Update={param($c) Update-HermesMonitorController $c};State={param($c) Get-HermesMonitorConnectionState $c};Scopes={param($c) @(Get-HermesAllowedScopes $c)};Uncertain={param($c) @(Get-HermesUncertainScopes $c)};Stop={param($c) Stop-HermesMonitorController $c}}
 )){
  $c=$case.Controller
  & $case.Update $c;Wait-ControllerDiscovery $c $case.Update;& $case.Update $c
  Require ((& $case.State $c) -ceq 'connected' -and @(& $case.Scopes $c).Count -eq 1) ('Synthetic '+$case.Name+' did not connect after discovery.')
  $slow=New-DiscoveryGate;$c.FixtureDiscoveryGate=$slow;$c.NextScan=[DateTimeOffset]::MinValue
  & $case.Update $c
  Require ($slow.Entered.WaitOne(10000)) ('Synthetic '+$case.Name+' reconnect did not enter discovery.')
  $c.Discovery.Started=[DateTimeOffset]::UtcNow.AddSeconds(-31);& $case.Update $c
  Require ((& $case.State $c) -ceq 'error' -and @(& $case.Uncertain $c).Count -eq 1) ('Synthetic '+$case.Name+' lost its known scope during a delayed reconnect.')
  Wait-ControllerDiscovery $c $case.Update
  $c.FixtureDiscoveryGate=$null;$c.NextScan=[DateTimeOffset]::MinValue
  & $case.Update $c;Wait-ControllerDiscovery $c $case.Update;& $case.Update $c
  Require ((& $case.State $c) -ceq 'connected' -and @(& $case.Scopes $c).Count -eq 1) ('Synthetic '+$case.Name+' did not recover after a delayed discovery.')
  & $case.Stop $c
  [void]$slow.Release.Set();$slow.Entered.Dispose();$slow.Release.Dispose()
 }
 $cleanupGate=New-DiscoveryGate
 $stopping=Start-ProviderDiscovery -Provider kimi -AppRoot $appRoot -FixtureGate $cleanupGate
 Require ($cleanupGate.Entered.WaitOne(10000)) 'The synthetic cleanup did not enter discovery.'
 $childProbe=[Diagnostics.Process]::GetProcessById($stopping.Process.Id)
 $watch=[Diagnostics.Stopwatch]::StartNew();Stop-ProviderDiscovery $stopping
 Require ($watch.ElapsedMilliseconds -lt 250 -and -not $cleanupGate.Release.WaitOne(0)) 'Closing waited for blocked provider discovery.'
 Require ($childProbe.WaitForExit(10000)) 'A blocked discovery process was not stopped.'
 $childProbe.Dispose();$cleanupGate.Entered.Dispose();$cleanupGate.Release.Dispose()
 $probePath=Join-Path $fixture 'discovery-exit.ps1'
 $probeStage=Join-Path $fixture 'discovery-exit-stages.txt'
 $probe=@'
param($appRoot,$stagePath)
function Mark([string]$value){[IO.File]::AppendAllText($stagePath,($value+"`n"))}
Mark 'start'
. ([IO.Path]::Combine($appRoot,'integrations','ProviderDiscovery.ps1'))
Mark 'module-ready'
$prefix='Local\AITM-Discovery-'+[guid]::NewGuid().ToString('N')
$gate=[PSCustomObject]@{EnteredName=($prefix+'-entered');ReleaseName=($prefix+'-release');Entered=[Threading.EventWaitHandle]::new($false,[Threading.EventResetMode]::ManualReset,($prefix+'-entered'));Release=[Threading.EventWaitHandle]::new($false,[Threading.EventResetMode]::ManualReset,($prefix+'-release'))}
$discovery=Start-ProviderDiscovery -Provider kimi -AppRoot $appRoot -FixtureGate $gate
Mark 'child-started'
if(-not $gate.Entered.WaitOne(10000)){exit 2}
Mark 'child-entered'
Stop-ProviderDiscovery $discovery
Mark 'stop-returned'
exit 0
'@
 [IO.File]::WriteAllText($probePath,$probe,[Text.UTF8Encoding]::new($false))
 $info=[Diagnostics.ProcessStartInfo]::new();$info.FileName=Join-Path ([Environment]::GetFolderPath('System')) 'WindowsPowerShell\v1.0\powershell.exe'
 $info.Arguments='-NoProfile -NonInteractive -ExecutionPolicy Bypass -File "'+$probePath+'" -appRoot "'+$appRoot+'" -stagePath "'+$probeStage+'"'
 $info.UseShellExecute=$false;$info.CreateNoWindow=$true;$info.RedirectStandardOutput=$true;$info.RedirectStandardError=$true
 $child=[Diagnostics.Process]::Start($info)
 try{
  $out=$child.StandardOutput.ReadToEndAsync();$err=$child.StandardError.ReadToEndAsync()
  if(-not $child.WaitForExit(12000)){
   $stages=if([IO.File]::Exists($probeStage)){@([IO.File]::ReadAllLines($probeStage) | Where-Object {$_ -cin @('start','module-ready','child-started','child-entered','stop-returned')}) -join ','}else{'none'}
   $cpu='unavailable';try{$cpu=[string][int64]$child.TotalProcessorTime.TotalMilliseconds}catch{}
   try{if(-not $child.HasExited){$child.Kill()}}catch{}
   throw ('A blocked discovery kept its synthetic process open; stages='+$stages+'; cpu-ms='+$cpu+'.')
  }
  Require ($child.ExitCode -eq 0 -and $out.Wait(2000) -and $err.Wait(2000)) 'The synthetic process did not close cleanly with a blocked discovery.'
 }finally{$child.Dispose()}
 $ownerName='Local\AITM-Owner-'+[guid]::NewGuid().ToString('N')
 $ownerRelease=[Threading.EventWaitHandle]::new($false,[Threading.EventResetMode]::ManualReset,$ownerName)
 $ownerProbe=Join-Path $fixture 'discovery-owner-exit.ps1';$ownerMarker=Join-Path $fixture 'discovery-owner-ready'
 $ownerScript=@'
param($appRoot,$marker,$releaseName)
. ([IO.Path]::Combine($appRoot,'integrations','ProviderDiscovery.ps1'))
$prefix='Local\AITM-Discovery-'+[guid]::NewGuid().ToString('N')
$gate=[PSCustomObject]@{EnteredName=($prefix+'-entered');ReleaseName=($prefix+'-release');Entered=[Threading.EventWaitHandle]::new($false,[Threading.EventResetMode]::ManualReset,($prefix+'-entered'));Release=[Threading.EventWaitHandle]::new($false,[Threading.EventResetMode]::ManualReset,($prefix+'-release'))}
$discovery=Start-ProviderDiscovery -Provider kimi -AppRoot $appRoot -FixtureGate $gate
if(-not $gate.Entered.WaitOne(10000)){exit 2}
[IO.File]::WriteAllText($marker,[string]$discovery.Process.Id)
$release=[Threading.EventWaitHandle]::OpenExisting($releaseName)
if(-not $release.WaitOne(10000)){exit 3}
exit 0
'@
 [IO.File]::WriteAllText($ownerProbe,$ownerScript,[Text.UTF8Encoding]::new($false))
 $ownerInfo=[Diagnostics.ProcessStartInfo]::new();$ownerInfo.FileName=$info.FileName
 $ownerInfo.Arguments='-NoProfile -NonInteractive -ExecutionPolicy Bypass -File "'+$ownerProbe+'" -appRoot "'+$appRoot+'" -marker "'+$ownerMarker+'" -releaseName "'+$ownerName+'"'
 $ownerInfo.UseShellExecute=$false;$ownerInfo.CreateNoWindow=$true
 $ownerInfo.RedirectStandardOutput=$true;$ownerInfo.RedirectStandardError=$true
 $owner=[Diagnostics.Process]::Start($ownerInfo);$ownedDiscovery=$null
 try{
  $ownerOut=$owner.StandardOutput.ReadToEndAsync();$ownerErr=$owner.StandardError.ReadToEndAsync();$ownerWatch=[Diagnostics.Stopwatch]::StartNew()
  while(-not [IO.File]::Exists($ownerMarker) -and -not $owner.HasExited -and $ownerWatch.ElapsedMilliseconds -lt 15000){[Threading.Thread]::Sleep(20)}
  Require ([IO.File]::Exists($ownerMarker)) 'The synthetic owner did not start its blocked discovery.'
  $discoveryId=0
  Require ([int]::TryParse([IO.File]::ReadAllText($ownerMarker),[ref]$discoveryId)) 'The synthetic discovery identifier was invalid.'
  $ownedDiscovery=[Diagnostics.Process]::GetProcessById($discoveryId)
  [void]$ownerRelease.Set()
  Require ($owner.WaitForExit(10000) -and $owner.ExitCode -eq 0) 'The synthetic owner did not exit.'
  Require ($ownedDiscovery.WaitForExit(10000)) 'A blocked discovery outlived its terminated synthetic owner.'
  Require ($ownerOut.Wait(2000) -and $ownerErr.Wait(2000)) 'The synthetic owner output did not close.'
 }finally{
  [void]$ownerRelease.Set()
  try{if(-not $owner.HasExited){$owner.Kill()}}catch{}
  if($null -ne $ownedDiscovery){try{if(-not $ownedDiscovery.HasExited){$ownedDiscovery.Kill()}}catch{};$ownedDiscovery.Dispose()}
  $owner.Dispose();$ownerRelease.Dispose()
 }
 # A finished bridge can leave a redirected pipe open. Polling that pipe must
 # not block other providers, and the stale output must eventually fail.
 $pendingOutput=[Threading.Tasks.TaskCompletionSource[string]]::new()
 $finishedError=[Threading.Tasks.TaskCompletionSource[string]]::new();$finishedError.SetResult('')
 $exited=[PSCustomObject]@{HasExited=$true;ExitCode=0};$exited|Add-Member ScriptMethod Dispose {}
 $kimiRequest=[PSCustomObject]@{Process=$exited;Output=$pendingOutput.Task;Errors=$finishedError.Task;Started=[DateTimeOffset]::UtcNow}
 $deepRequest=[PSCustomObject]@{Process=$exited;Output=$pendingOutput.Task;Errors=$finishedError.Task;Started=[DateTimeOffset]::UtcNow;ExitObserved=$null}
 $pipeWatch=[Diagnostics.Stopwatch]::StartNew()
 Require ($null -eq (Receive-KimiRuntimeRequest $kimiRequest) -and $null -eq (Receive-DeepSeekRuntimeRequest $deepRequest) -and $pipeWatch.ElapsedMilliseconds -lt 250) 'An open bridge output blocked source collection.'
 $kimiRequest.Started=[DateTimeOffset]::UtcNow.AddSeconds(-31);$deepRequest.ExitObserved=[DateTimeOffset]::UtcNow.AddSeconds(-6)
 $kimiFailed=$false;$deepFailed=$false
 try{Receive-KimiRuntimeRequest $kimiRequest}catch{$kimiFailed=$true}
 try{Receive-DeepSeekRuntimeRequest $deepRequest}catch{$deepFailed=$true}
 Require ($kimiFailed -and $deepFailed) 'A bridge output left open was not reported as failed.'
 $pendingOutput.SetResult('')
 'Provider discovery: absent and later installations, npm paths and Hermes environment verified in the background.'
}finally{
 Stop-KimiMonitorController $controller
 foreach($discovery in $pending.Values){Stop-ProviderDiscovery $discovery}
 foreach($gate in @($bootstrapGate)+@($traceGates)){
  [void]$gate.Release.Set();$gate.Entered.Dispose();$gate.Release.Dispose()
  foreach($event in $gate.StageEvents.Values){$event.Dispose()}
 }
}
