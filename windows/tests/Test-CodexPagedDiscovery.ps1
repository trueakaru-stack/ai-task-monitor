$ErrorActionPreference='Stop'
. (Join-Path $PSScriptRoot 'Enter-SyntheticTestProcess.ps1')
$fixture=Enter-SyntheticTestProcess 'codex-paged-discovery' $PSCommandPath
$source=Join-Path $PSScriptRoot '..\app\CodexProgress.ps1'
Add-Type -Path (Join-Path $PSScriptRoot '..\app\CodexRecentEventObserver.cs') -ErrorAction Stop
$sourceText=[IO.File]::ReadAllText((Resolve-Path -LiteralPath $source))
$readerSource=[regex]::Match($sourceText,"(?s)Add-Type -TypeDefinition @'\r?\n(.*?)\r?\n'@")
if(-not $readerSource.Success){throw 'The rollout reader source was not found.'}
Add-Type -TypeDefinition $readerSource.Groups[1].Value -ErrorAction Stop
Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
using System.Text;
public sealed class SyntheticPagedDatabase : IDisposable {
 [DllImport("winsqlite3.dll",CallingConvention=CallingConvention.Cdecl)] static extern int sqlite3_open_v2(byte[] p,out IntPtr d,int f,IntPtr v);
 [DllImport("winsqlite3.dll",CallingConvention=CallingConvention.Cdecl)] static extern int sqlite3_exec(IntPtr d,byte[] s,IntPtr cb,IntPtr a,IntPtr e);
 [DllImport("winsqlite3.dll",CallingConvention=CallingConvention.Cdecl)] static extern int sqlite3_close_v2(IntPtr d);
 private IntPtr db;
 private static byte[] Utf8(string value){return Encoding.UTF8.GetBytes(value+"\0");}
 public SyntheticPagedDatabase(string path){if(sqlite3_open_v2(Utf8(path),out db,2|4|0x8000,IntPtr.Zero)!=0)throw new Exception("Synthetic database open failed.");}
 public void Execute(string sql){if(sqlite3_exec(db,Utf8(sql),IntPtr.Zero,IntPtr.Zero,IntPtr.Zero)!=0)throw new Exception("Synthetic database command failed.");}
 public void Dispose(){if(db!=IntPtr.Zero){sqlite3_close_v2(db);db=IntPtr.Zero;}}
}
'@
$tokens=$null;$errors=$null;$ast=[Management.Automation.Language.Parser]::ParseFile($source,[ref]$tokens,[ref]$errors)
if($errors.Count){throw 'The application source did not parse.'}
$names=@('Prop','Lock-State','Find-PriorLifecycle','Read-TailText','Thread-State','Codex-Uncertain','Session-File','Codex-Plan','Codex-Activity','Codex-ObservedActivity','Confirm-CodexTerminal','Update-CodexRolloutPaths','Codex-TurnStartIndex','Codex-FigmaCompleted','Codex-SafeLastText','Read-ObservedCodexTail','Codex-ParseLastAgentActivity','Test-CodexBenignTokenSuffix','Codex-LastAgentActivity','Plan-Progress','Codex-IndexCandidates','Codex-SubagentMetadata','Codex-ReadSubagentMetadata','Codex-UnindexedCandidates','Group-CodexTasks','Codex-Tasks','Unconfirmed-Tasks','Preserve-CodexTitle','Source-Snapshot')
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

# Discover a real child before it has any SQLite thread row. Its metadata is
# already conclusive, while the asynchronous database reader has no relation
# yet. A genuine unnamed root must still be visible alongside its parent.
if($null -ne $script:unindexedCursor -and $null -ne $script:unindexedCursor.Enumerator){$script:unindexedCursor.Enumerator.Dispose()}
$codexHome=Join-Path $args[0] 'unindexed-sqlite';$sessionsDirectory=Join-Path $codexHome 'sessions';$lockDirectory=Join-Path $codexHome 'thread-writer-locks'
$sessionIndex=Join-Path $codexHome 'session_index.jsonl'
$day=Join-Path (Join-Path (Join-Path $sessionsDirectory ([DateTime]::UtcNow.ToString('yyyy'))) ([DateTime]::UtcNow.ToString('MM'))) ([DateTime]::UtcNow.ToString('dd'))
[void][IO.Directory]::CreateDirectory($day);[void][IO.Directory]::CreateDirectory($lockDirectory)
$rootId=[guid]::NewGuid().ToString();$childId=[guid]::NewGuid().ToString();$unnamedId=[guid]::NewGuid().ToString()
$rootPath=Join-Path $day ('rollout-'+$time+'-'+$rootId+'.jsonl')
$childPath=Join-Path $day ('rollout-'+$time+'-'+$childId+'.jsonl')
$unnamedPath=Join-Path $day ('rollout-'+$time+'-'+$unnamedId+'.jsonl')
Write-Record $rootPath @{type='session_meta';payload=@{id=$rootId;source='vscode'}};Event $rootPath 'task_started' 'root-turn'
Write-Record $unnamedPath @{type='session_meta';payload=@{id=$unnamedId;source='vscode'}};Event $unnamedPath 'task_started' 'unnamed-turn'
Write-Record $childPath @{type='session_meta';payload=@{id=$childId;parent_thread_id=$rootId;agent_nickname='Synthetic';agent_path='/root/synthetic';source=@{subagent=@{thread_spawn=@{parent_thread_id=$rootId;agent_nickname='Synthetic';agent_path='/root/synthetic'}}}}};Event $childPath 'task_started' 'child-turn'
Write-Record $sessionIndex @{id=$rootId;thread_name='Synthetic parent';updated_at=[DateTime]::UtcNow.ToString('o')}
Write-Record $sessionIndex @{id=$unnamedId;thread_name='';updated_at=[DateTime]::UtcNow.ToString('o')}
$database=[SyntheticPagedDatabase]::new((Join-Path $codexHome 'state_5.sqlite'))
try{
 $database.Execute('PRAGMA journal_mode=WAL; PRAGMA wal_autocheckpoint=0; CREATE TABLE threads(id TEXT PRIMARY KEY,rollout_path TEXT,history_mode TEXT,archived INTEGER); CREATE TABLE thread_spawn_edges(parent_thread_id TEXT NOT NULL,child_thread_id TEXT PRIMARY KEY,status TEXT NOT NULL);')
 $database.Execute("INSERT INTO threads VALUES('$rootId','$($rootPath.Replace("'","''"))','paginated',0); INSERT INTO threads VALUES('$unnamedId','$($unnamedPath.Replace("'","''"))','paginated',0);")
 $withoutChild=[AITaskMonitor.CodexTitles.RolloutReader]::ReadNow($codexHome,[string[]]@($rootId,$childId,$unnamedId))
 Require ($withoutChild.Success -and -not $withoutChild.Paths.ContainsKey($childId) -and -not $withoutChild.ParentReferences.ContainsKey($childId)) 'The unindexed fixture unexpectedly had a child row.'
 $script:unindexedCursor=$null;$script:unindexedScan=$null;$script:unindexedPaths=@{};$script:unindexedWatch=@{};$script:unindexedBlocked=@{}
 $script:lastCodexTasks=@();$script:observedCodex=@{};$script:lifecycleState=@{};$script:planCache=@{};$script:planConfirmations=@{};$script:codexRolloutPaths=@{};$script:codexObservedStarts=@{};$script:codexTerminalChecks=@{};$script:codexVerifiedGroups=@{}
 $script:codexRolloutReader=[AITaskMonitor.CodexTitles.RolloutReader]::new()
 $script:codexRecentEventObserver=[AITaskMonitor.CodexObservation.CodexRecentEventObserver]::new($sessionsDirectory)
 $script:codexRootEvidenceReader=[PSCustomObject]@{}
 $script:codexRootEvidenceReader|Add-Member ScriptMethod Snapshot {param($id,$path,$identity) return [PSCustomObject]@{Complete=$true;RootsAgree=$true;CheckCount=1}}
 try{
  $firstUnindexed=Source-Snapshot
  Require (@($firstUnindexed.Tasks|Where-Object Id -eq $childId).Count -eq 0 -and
   @($firstUnindexed.Tasks|Where-Object Id -eq $unnamedId).Count -eq 1 -and
   @($script:lastCodexTasks|Where-Object {$_.Id -eq $childId -and $_.AgentNickname -ceq 'Synthetic'}).Count -eq 1) 'A newly discovered child appeared separately or an unnamed root disappeared.'
  # Force an empty discovery page: the next poll must use retained watch data,
  # whose session deliberately has no parentThreadId or agentNickname fields.
  $script:unindexedScan=[PSCustomObject]@{Root=$sessionsDirectory;RootMissing=$false;Tick=[Diagnostics.Stopwatch]::GetTimestamp();Failed=$false;Items=@()}
  $nextUnindexed=Source-Snapshot
  Require (@($nextUnindexed.Tasks|Where-Object Id -eq $childId).Count -eq 0 -and
   @($nextUnindexed.Tasks|Where-Object Id -eq $unnamedId).Count -eq 1 -and
   @($script:lastCodexTasks|Where-Object {$_.Id -eq $childId -and $_.AgentNickname -ceq 'Synthetic'}).Count -eq 1) 'A retained unindexed child became a separate card on the next page.'
  $database.Execute("INSERT INTO threads VALUES('$childId','$($childPath.Replace("'","''"))','paginated',0); INSERT INTO thread_spawn_edges VALUES('$rootId','$childId','open');")
  $script:codexRolloutReader.RefreshSoon($childId)
  $joined=$false
  for($pass=0;$pass -lt 80;$pass++){
   $grouped=Source-Snapshot
   $rootCard=@($grouped.Tasks|Where-Object Id -eq $rootId)
   if($rootCard.Count -eq 1 -and [int](Prop $rootCard[0] 'RelatedAgentCount' 0) -eq 1 -and
      @($grouped.Tasks|Where-Object Id -eq $childId).Count -eq 0 -and @($grouped.Tasks|Where-Object Id -eq $unnamedId).Count -eq 1){$joined=$true;break}
   Start-Sleep -Milliseconds 100
  }
  Require $joined 'A child did not join its parent after the real SQLite row became available.'
  Write-Record $sessionIndex @{id=$childId;thread_name='Synthetic child';updated_at=[DateTime]::UtcNow.ToString('o')}
  $indexedJoined=$false
  for($pass=0;$pass -lt 40;$pass++){
   $indexedSnapshot=Source-Snapshot;$rootCard=@($indexedSnapshot.Tasks|Where-Object Id -eq $rootId)
   if($rootCard.Count -eq 1 -and [int](Prop $rootCard[0] 'RelatedAgentCount' 0) -eq 1 -and
      @($indexedSnapshot.Tasks|Where-Object Id -eq $childId).Count -eq 0){$indexedJoined=$true;break}
   Start-Sleep -Milliseconds 100
  }
  Require $indexedJoined 'An indexed child separated from its parent.'
  # Replacing a confirmed child with a real root must not expose an old child
  # while the new identity is pending, and must eventually restore the root.
  $oldIdentity=[AITaskMonitor.CodexObservation.CodexRecentEventObserver]::CaptureHeaderIdentity($childPath,$childId)
  $newPath=Join-Path $day 'synthetic-root-replacement.tmp';$oldPath=Join-Path $day 'synthetic-child-old.tmp'
  Write-Record $newPath @{type='session_meta';payload=@{id=$childId;source='vscode'}};Event $newPath 'task_started' 'new-root-turn'
  [IO.File]::Move($childPath,$oldPath);[IO.File]::Move($newPath,$childPath)
  $newIdentity=[AITaskMonitor.CodexObservation.CodexRecentEventObserver]::CaptureHeaderIdentity($childPath,$childId)
  Require ($newIdentity -and $newIdentity -cne $oldIdentity) 'The synthetic child identity did not change.'
  $database.Execute("DELETE FROM thread_spawn_edges WHERE child_thread_id='$childId';")
  Write-Record $sessionIndex @{id=$childId;thread_name='Synthetic new root';updated_at=[DateTime]::UtcNow.AddSeconds(1).ToString('o')}
  $script:codexRecentEventObserver.Dispose();$hold=[Threading.ManualResetEvent]::new($false)
  $script:codexRecentEventObserver=[AITaskMonitor.CodexObservation.CodexRecentEventObserver]::new($sessionsDirectory,$hold)
  try{
   $script:codexRolloutReader.RefreshSoon($childId)
   $pendingIdentity=Source-Snapshot
   if(@($pendingIdentity.Tasks|Where-Object Id -eq $childId).Count -ne 0 -or @($pendingIdentity.Tasks|Where-Object Id -eq $unnamedId).Count -ne 1){
    Write-Output ('Synthetic pending identity: child='+@($pendingIdentity.Tasks|Where-Object Id -eq $childId).Count+' unnamed='+@($pendingIdentity.Tasks|Where-Object Id -eq $unnamedId).Count+' pending='+$script:codexIdentityPending.ContainsKey($childId)+' terminated='+$script:codexTerminated.ContainsKey($childId))
   }
   Require (@($pendingIdentity.Tasks|Where-Object Id -eq $childId).Count -eq 0 -and
    @($pendingIdentity.Tasks|Where-Object Id -eq $unnamedId).Count -eq 1) 'An identity-pending former child became a separate task or an unrelated root disappeared.'
  }finally{[void]$hold.Set()}
  $restoredRoot=$false
  for($pass=0;$pass -lt 80;$pass++){
   $afterIdentity=Source-Snapshot;$newRoot=@($afterIdentity.Tasks|Where-Object Id -eq $childId)
   if($newRoot.Count -eq 1 -and $newRoot[0].Title -ceq 'Synthetic new root' -and
      @($afterIdentity.Tasks|Where-Object Id -eq $unnamedId).Count -eq 1){$restoredRoot=$true;break}
   Start-Sleep -Milliseconds 100
  }
  $hold.Dispose()
  Require $restoredRoot 'A newly verified root remained hidden or attached to its former parent.'
 }finally{$script:codexRecentEventObserver.Dispose();$script:codexRolloutReader.Dispose()}
}finally{$database.Dispose()}
Write-Output 'Synthetic real SQLite: child before indexing, retained page, unnamed root and later grouping passed.'
'@
& ([scriptblock]::Create(($initializers -join "`n")+"`n"+($definitions -join "`n")+"`n"+$checks)) $fixture
