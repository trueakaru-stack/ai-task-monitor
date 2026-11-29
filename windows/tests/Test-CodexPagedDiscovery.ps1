$ErrorActionPreference='Stop'
. (Join-Path $PSScriptRoot 'Enter-SyntheticTestProcess.ps1')
$fixture=Enter-SyntheticTestProcess 'codex-paged-discovery' $PSCommandPath
$source=Join-Path $PSScriptRoot '..\app\CodexProgress.ps1'
Add-Type -Path (Join-Path $PSScriptRoot '..\app\CodexRecentEventObserver.cs') -ErrorAction Stop
$tokens=$null;$errors=$null;$ast=[Management.Automation.Language.Parser]::ParseFile($source,[ref]$tokens,[ref]$errors)
if($errors.Count){throw 'The application source did not parse.'}
$names=@('Prop','Lock-State','Find-PriorLifecycle','Read-TailText','Thread-State','Codex-Uncertain','Session-File','Codex-Plan','Codex-Activity','Codex-ObservedActivity','Confirm-CodexTerminal','Plan-Progress','Codex-IndexCandidates','Codex-SubagentMetadata','Codex-UnindexedCandidates','Group-CodexTasks','Codex-Tasks','Unconfirmed-Tasks','Preserve-CodexTitle','Source-Snapshot')
$definitions=foreach($name in $names){
 $node=$ast.Find({param($item) $item -is [Management.Automation.Language.FunctionDefinitionAst] -and $item.Name -eq $name},$true)
 if($null -eq $node){throw "Missing function: $name"};$node.Extent.Text
}
$initializers=foreach($name in @('$script:sessionFiles','$script:sessionDates','$script:sessionDiscovery')){
 $nodes=@($ast.FindAll({param($item) $item -is [Management.Automation.Language.AssignmentStatementAst] -and $item.Left.Extent.Text -ceq $name},$true))
 if($nodes.Count -ne 1){throw "Unexpected initializer: $name"};$nodes[0].Extent.Text
}
$checks=@'
function Require([bool]$condition,[string]$message){if(-not $condition){throw $message}}
function Manual-Tasks($sessions){return @{}}
function Claude-ConnectionState{return 'disconnected'}
function Write-Record([string]$path,$value){[IO.File]::AppendAllText($path,(($value|ConvertTo-Json -Compress -Depth 12)+"`n"),[Text.UTF8Encoding]::new($false))}
function Event([string]$path,[string]$type,[string]$turn){Write-Record $path @{timestamp=[DateTime]::UtcNow.ToString('o');type='event_msg';payload=@{type=$type;turn_id=$turn}}}
$codexHome=$args[0];$sessionIndex=Join-Path $codexHome 'session_index.jsonl';$ProgressFile='';$ClaudeEventFile=''
$sessionsDirectory=Join-Path $codexHome 'sessions';$lockDirectory=Join-Path $codexHome 'thread-writer-locks'
$day=Join-Path (Join-Path (Join-Path $sessionsDirectory ([DateTime]::UtcNow.ToString('yyyy'))) ([DateTime]::UtcNow.ToString('MM'))) ([DateTime]::UtcNow.ToString('dd'))
[void][IO.Directory]::CreateDirectory($day);[void][IO.Directory]::CreateDirectory($lockDirectory)
$time=[DateTime]::UtcNow.ToString('yyyy-MM-ddTHH-mm-ss');$ids=@{}
for($index=0;$index -lt 300;$index++){$id=[guid]::NewGuid().ToString();$path=Join-Path $day ('rollout-'+$time+'-'+$id+'.jsonl');$ids[$path]=$id;[IO.File]::WriteAllText($path,"{}`n",[Text.UTF8Encoding]::new($false))}
$order=@([IO.Directory]::EnumerateFiles($day,'rollout-*.jsonl',[IO.SearchOption]::TopDirectoryOnly))
$path=[string]$order[270];$id=[string]$ids[$path]
[IO.File]::WriteAllText($path,'',[Text.UTF8Encoding]::new($false));Write-Record $path @{type='session_meta';payload=@{id=$id;source='exec'}};Event $path 'task_started' 'first-turn'
$script:lifecycleState=@{};$script:observedCodex=@{};$script:planCache=@{};$script:planConfirmations=@{};$script:lastCodexTasks=@();$script:lastClaudeTasks=@()
$script:monitorStartedUtc=[DateTime]::UtcNow.AddSeconds(-10);$script:codexCloudModulesAvailable=$false;$script:externalProviderModulesAvailable=$false;$script:resolvedLanguage='en'
$first=@(Codex-UnindexedCandidates)
Require (@($first|Where-Object id -eq $id).Count -eq 0 -and $script:unindexedScan.CheckedFiles -eq 256) 'The first bounded page was not exercised.'
$script:unindexedScan.Tick=0;$second=@(Codex-UnindexedCandidates)
Require (@($second|Where-Object id -eq $id).Count -eq 1) 'The task on the second page was not discovered.'
$initial=Source-Snapshot
Require (@($initial.Tasks|Where-Object {$_.Id -eq $id -and $_.Active -and $_.StartKey -ceq 'turn:first-turn'}).Count -eq 1) 'The discovered task was not active.'
$script:unindexedScan.Tick=0;$next=Source-Snapshot
Require (@($next.Tasks|Where-Object {$_.Id -eq $id -and $_.Active -and $_.StartKey -ceq 'turn:first-turn'}).Count -eq 1) 'A known unchanged task became inactive on the next page.'
Event $path 'task_complete' 'first-turn';$ended=Source-Snapshot
Require (@($ended.Tasks|Where-Object Id -eq $id).Count -eq 0) 'A matching completion was missed between discovery pages.'
Event $path 'task_started' 'second-turn';$resumed=Source-Snapshot
Require (@($resumed.Tasks|Where-Object {$_.Id -eq $id -and $_.Active -and $_.StartKey -ceq 'turn:second-turn'}).Count -eq 1) 'A later start was missed between discovery pages.'
$stamp=[IO.File]::GetLastWriteTimeUtc($path);$length=([IO.FileInfo]::new($path)).Length
$replacement=Join-Path $day 'synthetic-replacement.jsonl';$parked=Join-Path $day 'synthetic-old.jsonl'
$header=(@{type='session_meta';payload=@{id=$id;source='exec'}}|ConvertTo-Json -Compress)+"`n"
$bytes=[Text.UTF8Encoding]::new($false).GetBytes($header);Require ($bytes.Length -le $length) 'Synthetic replacement is too large.'
$replacementBytes=[byte[]]::new([int]$length);[Array]::Copy($bytes,$replacementBytes,$bytes.Length);for($index=$bytes.Length;$index -lt $replacementBytes.Length;$index++){$replacementBytes[$index]=10}
[IO.File]::WriteAllBytes($replacement,$replacementBytes);[IO.File]::SetLastWriteTimeUtc($replacement,$stamp)
[IO.File]::Move($path,$parked);[IO.File]::Move($replacement,$path)
Require (([IO.FileInfo]::new($path)).Length -eq $length -and [IO.File]::GetLastWriteTimeUtc($path) -eq $stamp) 'Synthetic replacement did not preserve metadata.'
$replaced=Source-Snapshot
Require (@($replaced.Tasks|Where-Object {$_.Id -eq $id -and ($_.Active -or $_.StartKey -ceq 'turn:second-turn')}).Count -eq 0) 'A replacement file inherited a previous active turn.'

# A second same-ID file on one discovery page invalidates prior identity;
# a previously known task must remain neutral rather than follow either file.
$sessionsDirectory=Join-Path $codexHome 'conflicting-sessions'
$day=Join-Path (Join-Path (Join-Path $sessionsDirectory ([DateTime]::UtcNow.ToString('yyyy'))) ([DateTime]::UtcNow.ToString('MM'))) ([DateTime]::UtcNow.ToString('dd'))
[void][IO.Directory]::CreateDirectory($day)
$duplicateId=[guid]::NewGuid().ToString();$duplicatePath=Join-Path $day ('rollout-'+$time+'-'+$duplicateId+'.jsonl')
Write-Record $duplicatePath @{type='session_meta';payload=@{id=$duplicateId;source='exec'}};Event $duplicatePath 'task_started' 'duplicate-first'
$script:unindexedCursor=$null;$script:unindexedScan=$null;$script:unindexedPaths=@{};$script:unindexedWatch=@{};$script:unindexedBlocked=@{};$script:lastCodexTasks=@()
$known=Source-Snapshot
Require (@($known.Tasks|Where-Object {$_.Id -eq $duplicateId -and $_.Active}).Count -eq 1) 'The unique identity was not initially active.'
$duplicateOther=Join-Path $day ('rollout-'+$time+'-'+$duplicateId+'_'+[guid]::NewGuid().ToString()+'.jsonl')
Write-Record $duplicateOther @{type='session_meta';payload=@{id=$duplicateId;source='exec'}};Event $duplicateOther 'task_started' 'duplicate-second'
if($null -ne $script:unindexedCursor.Enumerator){$script:unindexedCursor.Enumerator.Dispose()}
$script:unindexedCursor=$null;$script:unindexedScan=$null
$conflict=Source-Snapshot;$conflictTask=@($conflict.Tasks|Where-Object Id -eq $duplicateId)
Require (@($script:unindexedScan.AmbiguousIDs) -contains $duplicateId -and $conflictTask.Count -eq 1 -and -not $conflictTask[0].Active -and
 [bool](Prop $conflictTask[0] 'TitleIdentityPending' $false) -and -not [string](Prop $conflictTask[0] 'StartKey' '')) 'A same-page identity conflict retained active or prior task details.'
Write-Output 'Synthetic paged discovery: active continuity, completion, new turn, replacement and duplicate identity passed.'
'@
& ([scriptblock]::Create(($initializers -join "`n")+"`n"+($definitions -join "`n")+"`n"+$checks)) $fixture
