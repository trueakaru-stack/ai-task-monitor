$ErrorActionPreference='Stop'
$userPathBefore=[Environment]::GetEnvironmentVariable('Path','User')
$machinePathBefore=[Environment]::GetEnvironmentVariable('Path','Machine')
$source=Join-Path $PSScriptRoot '..\app\CodexProgress.ps1'
Add-Type -Path (Join-Path $PSScriptRoot '..\app\CodexRecentEventObserver.cs') -ErrorAction Stop
$errors=$null
$ast=[Management.Automation.Language.Parser]::ParseFile($source,[ref]$null,[ref]$errors)
if($errors.Count){throw 'Application source could not be parsed.'}
$names=@('Prop','Codex-TurnStartIndex','Codex-FigmaCompleted','Codex-SafeLastText','Read-ObservedCodexTail',
 'Codex-ParseLastAgentActivity','Codex-LastAgentActivity','Confirm-CodexTerminal','Test-CodexBenignTokenSuffix','Test-CodexRetainedActivitySuffix',
 'Get-CodexRetainedLastActivity','Unconfirmed-Tasks','Source-Snapshot','Localized-TaskActivity','Task-VisualActive')
$definitions=foreach($name in $names){
 $node=$ast.Find({param($item) $item -is [Management.Automation.Language.FunctionDefinitionAst] -and $item.Name -eq $name},$true)
 if($null -eq $node){throw ('Missing function: '+$name)};$node.Extent.Text
}
$checks=@'
function Require([bool]$condition,[string]$message){if(-not $condition){throw $message}}
function Tr([string]$value){return $value}
function Session-File([string]$id){return [string]$script:fixturePaths[$id]}
function Codex-Tasks {
 if($script:fixtureThrow){throw 'Synthetic collection failure.'}
 $script:codexSourcePartial=$true;$script:codexCoverageLimited=$false;$script:codexDiscoveryFailed=$false
 $script:codexTerminated=$script:fixtureTerminated;$script:codexUnconfirmedEndings=$script:fixtureEndings
 $script:codexIdentityPending=$script:fixtureIdentityPending;$script:codexGroupLinks=@{};$script:codexGroupTitles=@{}
 return @()
}
function Claude-ConnectionState {return 'connected'}
function Claude-Tasks {return @($script:fixtureClaude)}
function New-Synthetic([string]$id){
 $path=[IO.Path]::GetFullPath((Join-Path $fixture ($id+'.jsonl')))
 if(-not $path.StartsWith($fixturePrefix,[StringComparison]::OrdinalIgnoreCase)){throw 'Unsafe synthetic source.'}
 $files.Add($path)
 $header=@{type='session_meta';payload=@{id=$id}}|ConvertTo-Json -Compress
 $start=@{type='event_msg';payload=@{type='task_started';turn_id='turn-one'}}|ConvertTo-Json -Compress
 $summary=@{type='response_item';payload=@{type='reasoning';summary=@(@{type='summary_text';text='**Synthetic current action**'})}}|ConvertTo-Json -Compress -Depth 6
 [IO.File]::WriteAllText($path,(($header,$start,$summary -join [string][char]10)+[string][char]10),$utf8)
 $identity=[AITaskMonitor.CodexObservation.CodexRecentEventObserver]::CaptureHeaderIdentity($path,$id)
 Require ([bool]$identity) 'Synthetic identity was unavailable.'
 $script:fixturePaths[$id]=$path;$script:codexRolloutPaths[$id]=$path
 $watch=[Diagnostics.Stopwatch]::StartNew();$proof=$null
 do{$proof=$script:codexRecentEventObserver.LongLifecycle($id,$path,$identity);if($proof.Ready){break};Start-Sleep -Milliseconds 20}while($watch.ElapsedMilliseconds -lt 10000)
 Require ([bool]$proof.Ready) 'Synthetic lifecycle proof did not become ready.'
 return [PSCustomObject]@{Id=$id;Provider='codex';Source='local';Title='Synthetic task';Active=$true;Paused=$false;Status='running';Activity='';
  TaskLastActivity='Synthetic current action';AgentLastActivity='';StartKey='turn:turn-one';ActivityPath=$path;ActivityIdentity=$identity;Steps=@();TitleGenerated=$false;Started=[DateTime]::UtcNow;Updated=[DateTime]::UtcNow}
}
function Append-Line($task,[string]$line){[IO.File]::AppendAllText([string]$task.ActivityPath,($line+[string][char]10),$utf8)}
function Snapshot-With($task){
 $script:lastCodexTasks=@($task.PSObject.Copy())
 return Source-Snapshot
}
function Find-Task($snapshot,$task){return ,@($snapshot.Tasks|Where-Object {[string]$_.Id -ceq [string]$task.Id})}
function Reset-Flags {
 $script:fixtureThrow=$false;$script:fixtureTerminated=@{};$script:fixtureEndings=@{};$script:fixtureIdentityPending=@{}
}

$temp=[IO.Path]::GetFullPath([IO.Path]::GetTempPath()).TrimEnd('\')+'\'
$fixture=[IO.Path]::GetFullPath((Join-Path $temp ('aitm-partial-last-'+[guid]::NewGuid().ToString('N'))))
if(-not $fixture.StartsWith($temp,[StringComparison]::OrdinalIgnoreCase) -or [IO.Directory]::Exists($fixture)){throw 'Unsafe synthetic fixture.'}
$fixturePrefix=$fixture.TrimEnd('\')+'\';[void][IO.Directory]::CreateDirectory($fixture)
$utf8=[Text.UTF8Encoding]::new($false);$files=[Collections.Generic.List[string]]::new()
$script:workerAppRoot=$fixture;$script:fixturePaths=@{};$script:codexRolloutPaths=@{}
$script:codexRecentEventObserver=[AITaskMonitor.CodexObservation.CodexRecentEventObserver]::new($fixture)
$script:codexRolloutReader=[PSCustomObject]@{}
$script:codexRolloutReader|Add-Member ScriptMethod RefreshSoon {param($id) $script:fixtureRefreshCount++}
$script:fixtureRefreshCount=0;$script:codexObservedStarts=@{};$script:codexTerminalChecks=@{}
$script:codexRolloutSnapshot=[PSCustomObject]@{CheckedTicks=@{}}
$script:lastCodexTasks=@();$script:lastClaudeTasks=@();$script:codexCloudModulesAvailable=$false;$script:externalProviderModulesAvailable=$false
$ClaudeEventFile='';$script:fixtureClaude=[PSCustomObject]@{Id='synthetic-claude';Provider='claude';Active=$true;Status='working';Activity='Claude unchanged'}
Reset-Flags
try{
 $task=New-Synthetic 'synthetic-positive'
 $snapshot=Snapshot-With $task;$items=Find-Task $snapshot $task
 Require ($items.Count -eq 1 -and -not $items[0].Active -and $items[0].StartKey -ceq 'turn:turn-one') ('The same active turn was not retained: count='+$items.Count+'; active='+($items.Count -gt 0 -and [bool]$items[0].Active)+'; hasStart='+($items.Count -gt 0 -and [bool]$items[0].StartKey)+'.')
 Require ((Localized-TaskActivity $items[0]) -ceq 'Последнее: Synthetic current action') 'The verified last action was not retained as historical.'
 Require ((Task-VisualActive $items[0]) -and @($snapshot.Tasks|Where-Object {$_.Id -eq 'synthetic-claude' -and $_.Active -and $_.Activity -eq 'Claude unchanged'}).Count -eq 1) 'Retention changed active presentation or another provider.'

 # The same verified snapshot can be retained repeatedly without changing the
 # safe text or creating another card.
 $again=Source-Snapshot;$items=Find-Task $again $task
 Require ($items.Count -eq 1 -and (Localized-TaskActivity $items[0]) -ceq 'Последнее: Synthetic current action') 'A second partial snapshot lost the verified action.'

 $blocked=New-Synthetic 'synthetic-ambiguous';$script:fixtureEndings[$blocked.Id]=$true
 $snapshot=Snapshot-With $blocked;$items=Find-Task $snapshot $blocked
 Require ($items.Count -eq 1 -and -not $items[0].TaskLastActivity -and -not (Task-VisualActive $items[0])) 'An ambiguous ending retained a previous action or active indicator.'
 Reset-Flags
 $pending=New-Synthetic 'synthetic-pending';$script:fixtureIdentityPending[$pending.Id]=$true
 $snapshot=Snapshot-With $pending;$items=Find-Task $snapshot $pending
 Require ($items.Count -eq 1 -and -not $items[0].TaskLastActivity -and -not $items[0].StartKey -and -not (Task-VisualActive $items[0])) ('A pending identity retained the old action or active turn; cards='+$items.Count+'; activity='+($items.Count -gt 0 -and [bool]$items[0].TaskLastActivity)+'; turn='+($items.Count -gt 0 -and [bool]$items[0].StartKey)+'.')
 Reset-Flags
 $changed=New-Synthetic 'synthetic-changed';$changed.ActivityIdentity='not-the-source-identity'
 $snapshot=Snapshot-With $changed;$items=Find-Task $snapshot $changed
 Require ($items.Count -eq 1 -and -not $items[0].TaskLastActivity -and -not $items[0].StartKey) 'A different identity retained the old action or active turn.'
 $unselected=New-Synthetic 'synthetic-unselected';[void]$script:codexRolloutPaths.Remove($unselected.Id)
 $snapshot=Snapshot-With $unselected;$items=Find-Task $snapshot $unselected
 Require ($items.Count -eq 1 -and -not $items[0].TaskLastActivity -and -not $items[0].StartKey) 'An unverified selected path retained the old action or active turn.'
 $otherPath=New-Synthetic 'synthetic-otherpath';$script:codexRolloutPaths[$otherPath.Id]=Join-Path $fixture 'other.jsonl'
 $snapshot=Snapshot-With $otherPath;$items=Find-Task $snapshot $otherPath
 Require ($items.Count -eq 1 -and -not $items[0].TaskLastActivity -and -not $items[0].StartKey) 'A changed selected path retained the old action or active turn.'
 $replaced=New-Synthetic 'synthetic-replaced'
 $backup=[IO.Path]::GetFullPath((Join-Path $fixture 'synthetic-replaced-backup.jsonl'))
 if(-not $backup.StartsWith($fixturePrefix,[StringComparison]::OrdinalIgnoreCase)){throw 'Unsafe synthetic replacement.'}
 $files.Add($backup);[IO.File]::Move($replaced.ActivityPath,$backup)
 [IO.File]::WriteAllText($replaced.ActivityPath,[IO.File]::ReadAllText($backup),$utf8)
 $snapshot=Snapshot-With $replaced;$items=Find-Task $snapshot $replaced
 Require ($items.Count -eq 1 -and -not $items[0].TaskLastActivity -and -not $items[0].StartKey) 'A replacement file retained the old action or active turn.'

 $next=New-Synthetic 'synthetic-newturn'
 $next.Steps=@([PSCustomObject]@{title='Old synthetic step';status='active'})
 Append-Line $next '{"type":"event_msg","payload":{"type":"task_started","turn_id":"turn-two"}}'
 $snapshot=Snapshot-With $next;$items=Find-Task $snapshot $next
 Require ($items.Count -eq 1 -and -not $items[0].TaskLastActivity -and -not $items[0].StartKey -and @($items[0].Steps).Count -eq 0 -and -not $script:fixtureTerminated.ContainsKey($next.Id)) 'A new turn disappeared or inherited the old activity or plan.'
 $finished=New-Synthetic 'synthetic-finished'
 Append-Line $finished '{"type":"event_msg","payload":{"type":"task_complete","turn_id":"turn-one"}}'
 $beforeRefresh=$script:fixtureRefreshCount
 $snapshot=Snapshot-With $finished;$items=Find-Task $snapshot $finished
 Require ($items.Count -eq 1 -and -not $items[0].TaskLastActivity -and -not (Task-VisualActive $items[0]) -and -not $script:fixtureTerminated.ContainsKey($finished.Id) -and $script:fixtureRefreshCount -gt $beforeRefresh) 'An ending was accepted without a later index lookup.'
 $script:codexRolloutSnapshot.CheckedTicks[$finished.Id]=[long]$script:codexTerminalChecks[$finished.Id].After+1
 $snapshot=Source-Snapshot
 Require ((Find-Task $snapshot $finished).Count -eq 0 -and $script:fixtureTerminated.ContainsKey($finished.Id)) 'A matching terminal was not confirmed after the index lookup.'
 $interrupted=New-Synthetic 'synthetic-interrupted'
 Append-Line $interrupted '{"type":"event_msg","payload":{"type":"turn_aborted","turn_id":"turn-one"}}'
 $snapshot=Snapshot-With $interrupted;$items=Find-Task $snapshot $interrupted
 Require ($items.Count -eq 1 -and -not $items[0].TaskLastActivity -and -not (Task-VisualActive $items[0]) -and -not $script:fixtureTerminated.ContainsKey($interrupted.Id)) 'An interruption was accepted without a later index lookup.'
 $script:codexRolloutSnapshot.CheckedTicks[$interrupted.Id]=[long]$script:codexTerminalChecks[$interrupted.Id].After+1
 $snapshot=Source-Snapshot
 Require ((Find-Task $snapshot $interrupted).Count -eq 0 -and $script:fixtureTerminated.ContainsKey($interrupted.Id)) 'A matching interruption was not confirmed after the index lookup.'

 # A new turn between a terminal and the later index lookup must keep the
 # chat visible and must never inherit the prior action or terminal marker.
 $later=New-Synthetic 'synthetic-next-after-ending'
 Append-Line $later '{"type":"event_msg","payload":{"type":"task_complete","turn_id":"turn-one"}}'
 $snapshot=Snapshot-With $later
 Require ((Find-Task $snapshot $later).Count -eq 1 -and $script:codexTerminalChecks.ContainsKey($later.Id)) 'The pending terminal did not schedule an index lookup.'
 $script:codexRolloutSnapshot.CheckedTicks[$later.Id]=[long]$script:codexTerminalChecks[$later.Id].After+1
 Append-Line $later '{"type":"event_msg","payload":{"type":"task_started","turn_id":"turn-two"}}'
 $snapshot=Source-Snapshot;$items=Find-Task $snapshot $later
 Require ($items.Count -eq 1 -and -not $items[0].TaskLastActivity -and -not $items[0].StartKey -and -not $script:fixtureTerminated.ContainsKey($later.Id)) 'A new turn was hidden by the previous pending terminal.'

 # Race a start between the terminal proof and the confirmation itself.
 $originalConfirm=(Get-Item Function:\Confirm-CodexTerminal).ScriptBlock
 $script:syntheticOriginalConfirm=$originalConfirm
 $confirmWrapper={
  param([string]$id,$state,[string]$path,[string]$identity,[bool]$allowCompletedSequence=$false)
  if($script:syntheticConfirmRace){[IO.File]::AppendAllText($path,($script:syntheticConfirmRace+[string][char]10),$utf8);$script:syntheticConfirmRace=''}
  return (& $script:syntheticOriginalConfirm $id $state $path $identity $allowCompletedSequence)
 }
 try{
  $during=New-Synthetic 'synthetic-next-during-confirm'
  Append-Line $during '{"type":"event_msg","payload":{"type":"task_complete","turn_id":"turn-one"}}'
  $script:syntheticConfirmRace='{"type":"event_msg","payload":{"type":"task_started","turn_id":"turn-two"}}'
  Set-Item Function:\Confirm-CodexTerminal $confirmWrapper
  $snapshot=Snapshot-With $during;$items=Find-Task $snapshot $during
  Require (-not $script:syntheticConfirmRace -and $items.Count -eq 1 -and -not $items[0].TaskLastActivity -and -not $items[0].StartKey -and -not $script:fixtureTerminated.ContainsKey($during.Id)) 'A new turn racing terminal confirmation was hidden.'
 }finally{Set-Item Function:\Confirm-CodexTerminal $originalConfirm}

 $unsafe=New-Synthetic 'synthetic-unsafe'
 Append-Line $unsafe '{"type":"response_item","payload":{"type":"reasoning","summary":[{"type":"summary_text","text":"PRIVATE_UNHEADED"}]}}'
 $snapshot=Snapshot-With $unsafe;$items=Find-Task $snapshot $unsafe
 Require ($items.Count -eq 1 -and -not $items[0].TaskLastActivity) 'An unsafe newer summary exposed an older action.'
 $newer=New-Synthetic 'synthetic-newer'
 Append-Line $newer '{"type":"response_item","payload":{"type":"reasoning","summary":[{"type":"summary_text","text":"**Synthetic newer action**"}]}}'
 $snapshot=Snapshot-With $newer;$items=Find-Task $snapshot $newer
 Require ($items.Count -eq 1 -and (Localized-TaskActivity $items[0]) -ceq 'Последнее: Synthetic newer action') 'A newer verified action was not displayed as historical.'
 $incomplete=New-Synthetic 'synthetic-incomplete'
 [IO.File]::AppendAllText($incomplete.ActivityPath,'{"type":"event_msg","payload":',$utf8)
 $snapshot=Snapshot-With $incomplete;$items=Find-Task $snapshot $incomplete
 Require ($items.Count -eq 1 -and -not $items[0].TaskLastActivity) 'An incomplete newer record exposed an older action.'
 $failed=New-Synthetic 'synthetic-source-failure';$script:fixtureThrow=$true
 $snapshot=Snapshot-With $failed;$items=Find-Task $snapshot $failed
 Require ($items.Count -eq 1 -and -not $items[0].TaskLastActivity) 'A failed source exposed an unverified old action.'
 Reset-Flags
 $delta=New-Synthetic 'synthetic-suffix'
 $before=$script:codexRecentEventObserver.LongLifecycle($delta.Id,$delta.ActivityPath,$delta.ActivityIdentity)
 Append-Line $delta '{"type":"event_msg","payload":{"type":"token_count"}}'
 $after=$script:codexRecentEventObserver.AdvanceLongSnapshot($delta.Id,$delta.ActivityPath,$delta.ActivityIdentity,$before)
 Require ($after.Ready -and (Test-CodexRetainedActivitySuffix $delta.ActivityPath $delta.Id $delta.ActivityIdentity $before $after)) 'A verified harmless append discarded the previous action.'
 Append-Line $delta '{"type":"response_item","payload":{"type":"reasoning","summary":[{"type":"summary_text","text":"**New activity**"}]}}'
 $candidate=$script:codexRecentEventObserver.AdvanceLongSnapshot($delta.Id,$delta.ActivityPath,$delta.ActivityIdentity,$after)
 Require ($candidate.Ready -and -not (Test-CodexRetainedActivitySuffix $delta.ActivityPath $delta.Id $delta.ActivityIdentity $after $candidate)) 'A newer activity was ignored during retention.'
 # Race the second proof against the action read: completion, a new turn and
 # a new unsafe summary must never reuse the previously returned text.
 $originalLast=(Get-Item Function:\Codex-LastAgentActivity).ScriptBlock
 $script:syntheticOriginalLast=$originalLast
 $raceWrapper={
  param([string]$id,[string]$start,[string]$path,[string]$identity,$version,$proof)
  $value=& $script:syntheticOriginalLast $id $start $path $identity $version $proof
  if($value -and $script:syntheticRaceLine){[IO.File]::AppendAllText($path,($script:syntheticRaceLine+[string][char]10),$utf8);$script:syntheticRaceLine=''}
  return $value
 }
 try{
  $raceEnded=New-Synthetic 'synthetic-race-ended'
  $script:syntheticRaceLine='{"type":"event_msg","payload":{"type":"task_complete","turn_id":"turn-one"}}'
  Set-Item Function:\Codex-LastAgentActivity $raceWrapper
  $snapshot=Snapshot-With $raceEnded;$items=Find-Task $snapshot $raceEnded
  Require (-not $script:syntheticRaceLine -and $items.Count -eq 1 -and -not $items[0].TaskLastActivity -and -not (Task-VisualActive $items[0])) 'A terminal during the action read kept old activity.'
  Set-Item Function:\Codex-LastAgentActivity $originalLast
  $raceTurn=New-Synthetic 'synthetic-race-turn'
  $script:syntheticRaceLine='{"type":"event_msg","payload":{"type":"task_started","turn_id":"turn-two"}}'
  Set-Item Function:\Codex-LastAgentActivity $raceWrapper
  $snapshot=Snapshot-With $raceTurn;$items=Find-Task $snapshot $raceTurn
  Require (-not $script:syntheticRaceLine -and $items.Count -eq 1 -and -not $items[0].TaskLastActivity -and -not $items[0].StartKey) 'A new turn during the action read lost the chat or kept old activity.'
  Set-Item Function:\Codex-LastAgentActivity $originalLast
  $raceUnsafe=New-Synthetic 'synthetic-race-unsafe'
  $script:syntheticRaceLine='{"type":"response_item","payload":{"type":"reasoning","summary":[{"type":"summary_text","text":"PRIVATE_UNHEADED"}]}}'
  Set-Item Function:\Codex-LastAgentActivity $raceWrapper
  $snapshot=Snapshot-With $raceUnsafe;$items=Find-Task $snapshot $raceUnsafe
  Require (-not $script:syntheticRaceLine -and $items.Count -eq 1 -and -not $items[0].TaskLastActivity) 'Unsafe data during the action read kept an old action.'
 }finally{Set-Item Function:\Codex-LastAgentActivity $originalLast}
 $script:workerAppRoot=''
 $snapshot=Snapshot-With $task;$items=Find-Task $snapshot $task
 Require ($items.Count -eq 1 -and -not $items[0].TaskLastActivity) 'The UI fallback tried to retain an action without its source worker.'
 Write-Output 'Synthetic partial Codex snapshots: safe last activity, other source, identity, turn, endings and unsafe data verified.'
}finally{
 $script:codexRecentEventObserver.Dispose()
 foreach($path in $files){if([IO.File]::Exists($path)){[IO.File]::Delete($path)}}
 if([IO.Directory]::Exists($fixture)){[IO.Directory]::Delete($fixture)}
}
'@
try{
 & ([scriptblock]::Create(($definitions -join [Environment]::NewLine)+[Environment]::NewLine+$checks))
}finally{
 if([Environment]::GetEnvironmentVariable('Path','User') -cne $userPathBefore -or
    [Environment]::GetEnvironmentVariable('Path','Machine') -cne $machinePathBefore){throw 'A persistent PATH changed during the synthetic test.'}
}
