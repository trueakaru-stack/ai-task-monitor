$ErrorActionPreference='Stop'
Set-StrictMode -Version 2.0
. (Join-Path $PSScriptRoot 'Enter-SyntheticTestProcess.ps1')
$fixture=Enter-SyntheticTestProcess 'source-loop' $PSCommandPath
$app=[IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..\app'))
Add-Type -Path (Join-Path $app 'SnapshotMailbox.cs') -ErrorAction Stop
Add-Type -Path (Join-Path $app 'CodexRecentEventObserver.cs') -ErrorAction Stop
foreach($name in @('DiagnosticPolicy.ps1','DiagnosticStore.ps1','LoopDetection.ps1','DiagnosticCollector.ps1','DiagnosticRuntime.ps1')){. (Join-Path $app $name)}
function Require([bool]$ok,[string]$message){if(-not $ok){throw $message}}
$parentId='10000000-0000-0000-0000-000000000001';$agentId='10000000-0000-0000-0000-000000000002'
$parentPath=Join-Path $fixture 'root.jsonl';$agentPath=Join-Path $fixture 'agent.jsonl'
foreach($pair in @(@($parentPath,$parentId),@($agentPath,$agentId))){
 $header=@{type='session_meta';payload=@{id=$pair[1]}}|ConvertTo-Json -Compress -Depth 4
 [IO.File]::WriteAllText($pair[0],($header+"`n"),[Text.UTF8Encoding]::new($false))
}
$now=[DateTimeOffset]::UtcNow
$parentIdentity=[AITaskMonitor.CodexObservation.CodexRecentEventObserver]::CaptureHeaderIdentity($parentPath,$parentId)
$agentIdentity=[AITaskMonitor.CodexObservation.CodexRecentEventObserver]::CaptureHeaderIdentity($agentPath,$agentId)
Require ([bool]$parentIdentity -and [bool]$agentIdentity) 'The synthetic source identities are unavailable.'
$parent=[PSCustomObject]@{Id=$parentId;Provider='codex';Active=$true;Status='working';Paused=$false;StartKey='turn:parent';Started=$now;ActivityPath=$parentPath;ActivityIdentity=$parentIdentity}
$agent=[PSCustomObject]@{Id=$agentId;Provider='codex';Active=$true;Status='working';Paused=$false;StartKey='turn:agent';Started=$now;ActivityPath=$agentPath;ActivityIdentity=$agentIdentity}
$card=$parent.PSObject.Copy();$card|Add-Member NoteProperty RelatedAgents @($agent);$card|Add-Member NoteProperty RelatedAgentIds @($agentId)
$paths=@{};$paths[$parentId]=$parentPath;$paths[$agentId]=$agentPath
$definitions=@'
function Prop($object,[string]$name,$fallback=$null){if($null -ne $object -and $null -ne $object.PSObject.Properties[$name]){return $object.$name};return $fallback}
function Session-File($id){return $script:fixturePaths[$id]}
function Thread-State($id){return [PSCustomObject]@{State='unknown'}}
function Source-Snapshot {return [PSCustomObject]@{Tasks=@($script:fixtureCard);DiagnosticTasks=@($script:fixtureParent,$script:fixtureAgent);Unavailable=@();PartialConnection=@();PartialData=@();CodexIncomplete=$false}}
'@
$astTokens=$null;$astErrors=$null;$ast=[Management.Automation.Language.Parser]::ParseFile((Join-Path $app 'CodexProgress.ps1'),[ref]$astTokens,[ref]$astErrors)
Require ($astErrors.Count -eq 0) 'The application could not be parsed.'
$refresh=$ast.Find({param($node) $node -is [Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -ceq 'Refresh-Diagnostics'},$true)
Require ($null -ne $refresh) 'The diagnostic adapter is unavailable.'
$definitions+="`n"+$refresh.Extent.Text
$initial=@{fixturePaths=$paths;fixtureParent=$parent;fixtureAgent=$agent;fixtureCard=$card;PreviewActiveTasks=-1;
 diagnosticModulesAvailable=$true;diagnosticDirectory=(Join-Path $fixture 'diagnostics');diagnosticError='';
 externalProviderModulesAvailable=$false;kimiModulesAvailable=$false;deepSeekModulesAvailable=$false;hermesModulesAvailable=$false;codexCloudModulesAvailable=$false;
 externalProviderController=$null;kimiController=$null;deepSeekController=$null;hermesController=$null;codexCloudController=$null}
$initial.diagnosticRuntime=New-DiagnosticRuntime -Directory $initial.diagnosticDirectory -Since $now.AddSeconds(-1) -Now $now
$mailbox=[AITaskMonitor.Snapshots.SnapshotMailbox]::new();$runspace=[RunspaceFactory]::CreateRunspace();$runspace.Open()
$worker=[PowerShell]::Create();$worker.Runspace=$runspace
[void]$worker.AddCommand((Join-Path $app 'SourceSnapshotWorker.ps1')).AddParameter('Mailbox',$mailbox).AddParameter('Initial',$initial).AddParameter('Definitions',$definitions).AddParameter('ApplicationRoot',$app)
$async=$worker.BeginInvoke()
function Request-Result([long]$generation=-1){
 if($generation -lt 0){[void]$mailbox.RequestRefresh(0)}
 $clock=[Diagnostics.Stopwatch]::StartNew()
 do{
  $result=$mailbox.Consume()
  if($null -ne $result){
   if($generation -ge 0 -and $result.Generation -ne $generation){throw 'The diagnostic command returned a stale snapshot.'}
   return [Management.Automation.PSSerializer]::Deserialize($result.Payload)
  }
  if($async.IsCompleted){throw 'The source worker exited unexpectedly.'}
  Start-Sleep -Milliseconds 20
 }while($clock.ElapsedMilliseconds -lt 15000)
 throw 'The source worker did not return a synthetic snapshot.'
}
function Write-Failures([string]$path,[string]$turn,[int]$from,[int]$to){
 foreach($i in $from..$to){
  $item=@{type='CommandExecution';id=($turn+'-'+$i);status='failed';exit_code=1;command=@('synthetic-command');cwd='/synthetic'}
  $record=@{type='event_msg';timestamp=[DateTimeOffset]::UtcNow.ToString('o');payload=@{type='item_completed';turn_id=$turn;item=$item}}
  [IO.File]::AppendAllText($path,(($record|ConvertTo-Json -Compress -Depth 6)+"`n"),[Text.UTF8Encoding]::new($false))
 }
}
try{
 $first=Request-Result
 Require (-not $first.Error -and -not $first.Views.DiagnosticError) 'The first synthetic snapshot failed.'
 Require ($null -eq $first.Snapshot.PSObject.Properties['DiagnosticTasks']) 'Internal diagnostic source tasks escaped the worker.'
 Write-Failures $parentPath 'parent' 1 4;Write-Failures $agentPath 'agent' 1 4
 $baseline=Request-Result
 Require (-not $baseline.Error -and -not $baseline.Views.DiagnosticError) 'The diagnostic baseline failed.'
 $unknown=[Text.Encoding]::UTF8.GetString([Convert]::FromBase64String('0KHRgtCw0YLRg9GBINC90LUg0L/QvtC00YLQstC10YDQttC00ZHQvQ=='))
 $agent.Active=$false;$agent.Status=$unknown
 Write-Failures $agentPath 'agent' 5 5
 $final=Request-Result
 $parentKey='codex:'+$parentId;$agentKey='codex:'+$agentId
 Require (-not $final.Error -and -not $final.Views.DiagnosticError -and $final.Views.Diagnostics.LoopStates[$agentKey].Warning -and
  -not $final.Views.Diagnostics.LoopStates[$parentKey].Warning -and [bool]$final.Views.Diagnostics.LoopStates[$agentKey].VerifiedSource -and
  [string]$final.Views.Diagnostics.LoopStates[$agentKey].SourceIdentity -ceq $agentIdentity -and
  @($final.Snapshot.Tasks).Count -eq 1 -and @($final.Snapshot.Tasks[0].RelatedAgentIds).Count -eq 1) 'The grouped source did not transfer the agent-only warning.'
 $generation=$mailbox.Enqueue('diagnostic-dismiss',$agentKey,'',0)
 $dismissed=Request-Result $generation
 Require ($dismissed.Views.Diagnostics.LoopStates[$agentKey].Dismissed -and -not $dismissed.Views.Diagnostics.LoopStates[$parentKey].Warning) 'The worker did not dismiss only the selected agent warning.'
 Write-Output 'Source worker loop: separate verified root and agent, unknown status, snapshot transfer and dismissal passed.'
}finally{
 $mailbox.Close();[void]$mailbox.WaitForStop(10000)
 if($async.IsCompleted){try{$worker.EndInvoke($async)|Out-Null}catch{}}
 $worker.Dispose();$runspace.Dispose()
}
