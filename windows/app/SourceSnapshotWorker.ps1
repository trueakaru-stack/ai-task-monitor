param(
 [Parameter(Mandatory=$true)]$Mailbox,
 [Parameter(Mandatory=$true)][hashtable]$Initial,
 [Parameter(Mandatory=$true)][string]$Definitions,
 [Parameter(Mandatory=$true)][string]$ApplicationRoot
)

Set-StrictMode -Version 2.0
$ErrorActionPreference='Stop'
$script:workerAppRoot=$ApplicationRoot
foreach($entry in $Initial.GetEnumerator()){Set-Variable -Scope Script -Name ([string]$entry.Key) -Value $entry.Value}
$script:showingSettings=$false
if($null -eq (Get-Variable -Scope Script -Name diagnosticRuntime -ErrorAction SilentlyContinue)){$script:diagnosticRuntime=$null}
if($null -eq (Get-Variable -Scope Script -Name diagnosticModulesAvailable -ErrorAction SilentlyContinue)){$script:diagnosticModulesAvailable=$false}
if($null -eq (Get-Variable -Scope Script -Name diagnosticError -ErrorAction SilentlyContinue)){$script:diagnosticError=''}
$script:workerFixtureClock=[Diagnostics.Stopwatch]::StartNew()
function Write-WorkerFixtureStage([string]$name) {
 $stages=Get-Variable -Scope Script -Name workerFixtureStages -ErrorAction SilentlyContinue
 if($null -eq $stages -or $null -eq $stages.Value){return}
 $line=$name+' elapsed-ms='+$script:workerFixtureClock.ElapsedMilliseconds
 try{$stages.Value.Enqueue($line)}catch{}
 $stageFile=Get-Variable -Scope Script -Name workerFixtureStageFile -ErrorAction SilentlyContinue
 if($null -eq $stageFile -or -not $stageFile.Value){return}
 try{
  $path=[string]$stageFile.Value
  if([IO.File]::Exists($path) -and (([IO.File]::GetAttributes($path) -band [IO.FileAttributes]::ReparsePoint) -ne 0)){return}
  [IO.File]::AppendAllText($path,($line+"`n"),[Text.UTF8Encoding]::new($false))
 }catch{}
}
Write-WorkerFixtureStage 'worker-start'

function Copy-RequestView($controller) {
 if($null -eq $controller -or $null -eq $controller.Request){return $null}
 $action=if($null -ne $controller.Request.PSObject.Properties['Action']){[string]$controller.Request.Action}else{'busy'}
 return [PSCustomObject]@{Action=$action}
}
function Source-ControllerViews {
 $cloud=$null;$kimi=$null;$deep=$null;$hermes=$null;$diagnostics=$null
 if($null -ne $script:codexCloudController){$c=$script:codexCloudController;$cloud=[PSCustomObject]@{Enabled=[bool]$c.Enabled;LastError=[string]$c.LastError;Scanned=[bool]$c.Scanned;Partial=[bool]$c.Partial;Request=(Copy-RequestView $c)}}
 if($null -ne $script:kimiController){$c=$script:kimiController;$kimi=[PSCustomObject]@{State=[string]$c.State;LastError=[string]$c.LastError;Scanned=[bool]$c.Scanned;Request=(Copy-RequestView $c)}}
 if($null -ne $script:deepSeekController){$c=$script:deepSeekController;$deep=[PSCustomObject]@{Profiles=@($c.Profiles);LastError=[string]$c.LastError;ActionError=[string]$c.ActionError;Scanned=[bool]$c.Scanned;Request=(Copy-RequestView $c)}}
 if($null -ne $script:hermesController){
  $c=$script:hermesController;$context=$null
  if($null -ne $c.Context){$context=[PSCustomObject]@{Python=[string]$c.Context.Python;Assets=[string]$c.Context.Assets;Home=[string]$c.Context.Home;Project=[string]$c.Context.Project}}
  $hermes=[PSCustomObject]@{Profiles=@($c.Profiles);Context=$context;LastError=[string]$c.LastError;ActionError=[string]$c.ActionError;Scanned=[bool]$c.Scanned;Request=(Copy-RequestView $c)}
 }
 if($null -ne $script:diagnosticRuntime){
  $runtime=$script:diagnosticRuntime;$loops=@{}
  foreach($key in @($runtime.LoopStates.Keys)){$loop=$runtime.LoopStates[$key];$loops[[string]$key]=[PSCustomObject]@{Warning=[bool]$loop.Warning;WarningId=[string]$loop.WarningId;Dismissed=[bool]$loop.Dismissed;Threshold=[int]$loop.Threshold;WindowMinutes=[int]$loop.WindowMinutes;VerifiedSource=[bool]$loop.VerifiedSource;CanShow=[bool]$loop.CanShow;SourcePath=[string]$loop.SourcePath;SourceIdentity=[string]$loop.SourceIdentity;StartKey=[string]$loop.StartKey}}
  $diagnostics=[PSCustomObject]@{Settings=$runtime.Settings;Key=[byte[]]$runtime.Key;LoopStates=$loops}
 }
 return [PSCustomObject]@{Cloud=$cloud;Kimi=$kimi;DeepSeek=$deep;Hermes=$hermes;Diagnostics=$diagnostics;DiagnosticError=[string]$script:diagnosticError}
}

function Dismiss-VerifiedLoop($runtime,[string]$key,[string]$payload) {
 if($null -eq $runtime -or -not $runtime.LoopStates.ContainsKey($key) -or -not $payload -or $payload.Length -gt 131072){return $false}
 try{$proof=ConvertFrom-Json -InputObject $payload -ErrorAction Stop}catch{return $false}
 foreach($name in @('WarningId','StartKey','SourceIdentity','SourcePath')){
  if($null -eq $proof -or $null -eq $proof.PSObject.Properties[$name] -or $proof.$name -isnot [string] -or -not $proof.$name){return $false}
 }
 if($proof.WarningId -cnotmatch '^[0-9a-f]{32}$'){return $false}
 $loop=$runtime.LoopStates[$key]
 if(-not $loop.Warning -or -not $loop.VerifiedSource -or -not $loop.CanShow -or
    [string]$loop.WarningId -cne $proof.WarningId -or [string]$loop.StartKey -cne $proof.StartKey -or
    [string]$loop.SourceIdentity -cne $proof.SourceIdentity -or
    -not [string]::Equals([string]$loop.SourcePath,$proof.SourcePath,[StringComparison]::OrdinalIgnoreCase)){return $false}
 $loop.Dismissed=$true
 return $true
}

try {
 . ([scriptblock]::Create($Definitions))
 Write-WorkerFixtureStage 'definitions-ready'
 . (Join-Path $ApplicationRoot 'ClaudeReaderCore.ps1')
 Write-WorkerFixtureStage 'claude-ready'
 if($script:diagnosticModulesAvailable){foreach($module in @('DiagnosticPolicy.ps1','DiagnosticStore.ps1','LoopDetection.ps1','DiagnosticCollector.ps1','DiagnosticRuntime.ps1')){. (Join-Path $ApplicationRoot $module)}}
 if($script:externalProviderModulesAvailable){. (Join-Path $ApplicationRoot 'integrations\ProviderEventView.ps1');. (Join-Path $ApplicationRoot 'integrations\ProviderRuntime.ps1')}
 if($script:kimiModulesAvailable){. (Join-Path $ApplicationRoot 'integrations\KimiRuntime.ps1')}
 if($script:deepSeekModulesAvailable){. (Join-Path $ApplicationRoot 'integrations\DeepSeekRuntime.ps1')}
 if($script:hermesModulesAvailable){. (Join-Path $ApplicationRoot 'integrations\HermesRuntime.ps1')}
 if($script:codexCloudModulesAvailable){. (Join-Path $ApplicationRoot 'integrations\CodexCloudRuntime.ps1')}
 Write-WorkerFixtureStage 'modules-ready'
 # Store locks and provider callbacks use GetNewClosure(), which resolves
 # helpers through the runspace's global scope. Export only function bodies
 # into this private runspace; source state remains owned by this worker.
 $exportFiles=@('CodexProgress.ps1','ClaudeReaderCore.ps1')
 if($script:diagnosticModulesAvailable){$exportFiles+=@('DiagnosticPolicy.ps1','DiagnosticStore.ps1','LoopDetection.ps1','DiagnosticCollector.ps1','DiagnosticRuntime.ps1')}
 if($script:externalProviderModulesAvailable){$exportFiles+=@('integrations\ProviderEventView.ps1','integrations\ProviderRuntime.ps1')}
 if($script:kimiModulesAvailable){$exportFiles+='integrations\KimiRuntime.ps1'}
 if($script:deepSeekModulesAvailable){$exportFiles+='integrations\DeepSeekRuntime.ps1'}
 if($script:hermesModulesAvailable){$exportFiles+='integrations\HermesRuntime.ps1'}
 if($script:codexCloudModulesAvailable){$exportFiles+='integrations\CodexCloudRuntime.ps1'}
 foreach($relative in $exportFiles){
  Write-WorkerFixtureStage ('parse-start '+$relative)
  $exportTokens=$null;$exportErrors=$null
  $exportAst=[Management.Automation.Language.Parser]::ParseFile((Join-Path $ApplicationRoot $relative),[ref]$exportTokens,[ref]$exportErrors)
  if($exportErrors.Count){throw 'Source worker function definitions are invalid.'}
  Write-WorkerFixtureStage ('parse-end '+$relative)
  foreach($node in $exportAst.EndBlock.Statements){
   if($node -isnot [Management.Automation.Language.FunctionDefinitionAst]){continue}
   # Get-Command searches module paths for every absent function. The worker
   # needs only functions already loaded in this runspace.
   $command=Get-Item -LiteralPath ('Function:'+$node.Name) -ErrorAction SilentlyContinue
   if($null -ne $command){Set-Item -Path ('Function:global:'+$node.Name) -Value $command.ScriptBlock}
  }
  Write-WorkerFixtureStage ('export-end '+$relative)
 }
 Write-WorkerFixtureStage 'mailbox-ready'
 while($true){
  $request=$Mailbox.Take(1000)
  if($null -eq $request){continue}
  if($request.Kind -ceq 'stop'){break}
  if($request.Kind -ceq 'command'){
   try{
    switch -CaseSensitive ($request.Name){
     'invalidate' { }
     'language' {if($request.Value -in @('ru','en')){$script:resolvedLanguage=$request.Value}}
     'cloud' {if($null -ne $script:codexCloudController){Set-CodexCloudControllerEnabled $script:codexCloudController ($request.Value -ceq 'enabled')}}
     'deepseek-clear' {if($null -ne $script:deepSeekController){$script:deepSeekController.ActionError=''}}
     'deepseek' {if($null -ne $script:deepSeekController){Request-DeepSeekProfileConnection $script:deepSeekController $request.Argument ($request.Value -ceq 'connect')}}
     'hermes-clear' {if($null -ne $script:hermesController){$script:hermesController.ActionError=''}}
     'hermes' {if($null -ne $script:hermesController){Request-HermesProfilePrepare $script:hermesController $request.Argument}}
     'diagnostic-settings' {
      if($null -ne $script:diagnosticRuntime){
       $runtime=$script:diagnosticRuntime;$runtime.Settings=Get-DiagnosticSettings -Directory $script:diagnosticDirectory
       if($request.Value -ceq 'cleanup'){
        $now=[DateTimeOffset]::UtcNow;$limit=[long]$runtime.Settings.MaximumMB*1000000
        Remove-ExpiredDiagnosticEvents -Directory $script:diagnosticDirectory -Now $now -RetentionDays $runtime.Settings.RetentionDays -MaximumBytes $limit
        $events=@(Read-DiagnosticEvents -Directory $script:diagnosticDirectory -Now $now -RetentionDays $runtime.Settings.RetentionDays -MaximumBytes $limit)
        Set-DiagnosticNextCleanup $runtime $events
       }
      }
     }
     'diagnostic-dismiss' {[void](Dismiss-VerifiedLoop $script:diagnosticRuntime $request.Argument $request.Value)}
     'diagnostic-clear' {
      Clear-DiagnosticEvents -Directory $script:diagnosticDirectory
      if($null -ne $script:diagnosticRuntime){$script:diagnosticRuntime.NextCleanup=[DateTimeOffset]::MaxValue}
      else{$script:diagnosticRuntime=New-DiagnosticRuntime -Directory $script:diagnosticDirectory -Since ([DateTimeOffset]$script:monitorStartedUtc) -Now ([DateTimeOffset]::UtcNow)}
      $script:diagnosticError=''
     }
     'fixture-block' {if($null -eq (Get-Variable -Scope Script -Name sourceFixtureEnabled -ErrorAction SilentlyContinue) -or -not $script:sourceFixtureEnabled){throw 'Synthetic source gate is unavailable.'};$script:sourceFixtureBlock=$true}
     default {throw 'Unknown source command.'}
    }
   }catch{
    if($request.Name -ceq 'deepseek' -and $null -ne $script:deepSeekController){$script:deepSeekController.ActionError='operation-failed'}
    if($request.Name -ceq 'hermes' -and $null -ne $script:hermesController){$script:hermesController.ActionError='operation-failed'}
    if($request.Name -like 'diagnostic-*'){$script:diagnosticError=[Text.Encoding]::UTF8.GetString([Convert]::FromBase64String('0J3QtSDRg9C00LDQu9C+0YHRjCDQvtCx0L3QvtCy0LjRgtGMINC20YPRgNC90LDQuw=='))}
   }
   continue
  }
  $payload=$null
  try{
   if($null -ne (Get-Variable -Scope Script -Name sourceFixtureBlock -ErrorAction SilentlyContinue) -and $script:sourceFixtureBlock){
    $script:sourceFixtureBlock=$false;$script:sourceFixtureEntered.Set()
    if(-not $script:sourceFixtureRelease.Wait(10000)){throw 'The synthetic source gate timed out.'}
   }
   Write-WorkerFixtureStage 'snapshot-start'
   $snapshot=Source-Snapshot
   Write-WorkerFixtureStage 'snapshot-end'
   if($script:diagnosticModulesAvailable -and $null -ne $script:diagnosticRuntime){Write-WorkerFixtureStage 'diagnostics-start';$script:sourceErrors=@($snapshot.Unavailable);Refresh-Diagnostics @($snapshot.DiagnosticTasks);Write-WorkerFixtureStage 'diagnostics-end'}
   $snapshot.PSObject.Properties.Remove('DiagnosticTasks')
   $result=[PSCustomObject]@{Snapshot=$snapshot;Views=(Source-ControllerViews);Error=''}
   Write-WorkerFixtureStage 'serialize-start'
   $payload=[Management.Automation.PSSerializer]::Serialize($result,20)
   Write-WorkerFixtureStage 'serialize-end'
  }catch{
   $result=[PSCustomObject]@{Snapshot=$null;Views=$null;Error='refresh-failed'}
   $payload=[Management.Automation.PSSerializer]::Serialize($result,4)
  }finally{$Mailbox.Complete($request.Generation,$payload)}
 }
}catch{
 Write-WorkerFixtureStage ('worker-failed '+$_.Exception.GetType().Name)
 throw
}finally{
 Write-WorkerFixtureStage 'worker-stopping'
 try{$cursor=Get-Variable -Scope Script -Name unindexedCursor -ErrorAction SilentlyContinue;if($null -ne $cursor -and $null -ne $cursor.Value -and $null -ne $cursor.Value.Enumerator){$cursor.Value.Enumerator.Dispose()}}catch{}
 Write-WorkerFixtureStage 'worker-cursor-stopped'
 try{if($null -ne $script:externalProviderController){Stop-ExternalProviderController $script:externalProviderController}}catch{}
 try{if($script:kimiModulesAvailable -and $null -ne $script:kimiController){Stop-KimiMonitorController $script:kimiController}}catch{}
 try{if($script:deepSeekModulesAvailable -and $null -ne $script:deepSeekController){Stop-DeepSeekMonitorController $script:deepSeekController}}catch{}
 try{if($script:hermesModulesAvailable -and $null -ne $script:hermesController){Stop-HermesMonitorController $script:hermesController}}catch{}
 try{if($script:codexCloudModulesAvailable -and $null -ne $script:codexCloudController){Set-CodexCloudControllerEnabled $script:codexCloudController $false}}catch{}
 Write-WorkerFixtureStage 'worker-providers-stopped'
 foreach($name in @('codexTitleReader','codexRolloutReader','codexRecentEventObserver','codexRootEvidenceReader')){
  try{$reader=Get-Variable -Scope Script -Name $name -ErrorAction SilentlyContinue;if($null -ne $reader -and $null -ne $reader.Value){$reader.Value.Dispose()}}catch{}
  Write-WorkerFixtureStage ('worker-reader-stopped '+$name)
 }
 Write-WorkerFixtureStage 'worker-signaling-stopped'
 $Mailbox.MarkStopped()
 Write-WorkerFixtureStage 'worker-stopped'
}
