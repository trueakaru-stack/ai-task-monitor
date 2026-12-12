$ErrorActionPreference='Stop'
$workspace=[IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..\..')).TrimEnd('\')
$build=[IO.Path]::GetFullPath((Join-Path $workspace 'build'))
$fixture=[IO.Path]::GetFullPath((Join-Path $build ('synthetic-codex-edge-'+[guid]::NewGuid().ToString('N'))))
if(-not $fixture.StartsWith($build+'\',[StringComparison]::OrdinalIgnoreCase) -or [IO.Directory]::Exists($fixture)){throw 'Unsafe synthetic fixture.'}
for($item=[IO.DirectoryInfo]::new($build);$null -ne $item;$item=$item.Parent){
 if($item.Exists -and (($item.Attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0)){throw 'Synthetic fixture parent is redirected.'}
}
[void][IO.Directory]::CreateDirectory($fixture)
$sessionDir=Join-Path $fixture 'sessions\2026\11\29'
[void][IO.Directory]::CreateDirectory($sessionDir)
$source=[IO.File]::ReadAllText((Join-Path $workspace 'windows\app\CodexProgress.ps1'))
$embedded=[regex]::Match($source,"(?s)Add-Type -TypeDefinition @'\r?\n(.*?)\r?\n'@")
if(-not $embedded.Success){throw 'Reader source missing.'}
Add-Type -TypeDefinition $embedded.Groups[1].Value -ErrorAction Stop
Add-Type -Path (Join-Path $workspace 'windows\app\CodexRecentEventObserver.cs') -ErrorAction Stop
Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
using System.Text;
public sealed class SyntheticEdgeDatabase : IDisposable {
 [DllImport("winsqlite3.dll",CallingConvention=CallingConvention.Cdecl)] static extern int sqlite3_open_v2(byte[] p,out IntPtr d,int f,IntPtr v);
 [DllImport("winsqlite3.dll",CallingConvention=CallingConvention.Cdecl)] static extern int sqlite3_exec(IntPtr d,byte[] s,IntPtr cb,IntPtr a,IntPtr e);
 [DllImport("winsqlite3.dll",CallingConvention=CallingConvention.Cdecl)] static extern int sqlite3_close_v2(IntPtr d);
 private IntPtr db;
 private static byte[] Utf8(string value){return Encoding.UTF8.GetBytes(value+"\0");}
 public SyntheticEdgeDatabase(string path){if(sqlite3_open_v2(Utf8(path),out db,2|4|0x8000,IntPtr.Zero)!=0)throw new Exception("Synthetic database open failed.");}
 public void Execute(string sql){if(sqlite3_exec(db,Utf8(sql),IntPtr.Zero,IntPtr.Zero,IntPtr.Zero)!=0)throw new Exception("Synthetic database command failed.");}
 public void Dispose(){if(db!=IntPtr.Zero){sqlite3_close_v2(db);db=IntPtr.Zero;}}
}
'@
function Require([bool]$value,[string]$message){if(-not $value){throw $message}}
function Hash([string]$path){
 $file=[IO.File]::Open($path,[IO.FileMode]::Open,[IO.FileAccess]::Read,([IO.FileShare]::ReadWrite -bor [IO.FileShare]::Delete))
 $algorithm=[Security.Cryptography.SHA256]::Create()
 try{return [Convert]::ToBase64String($algorithm.ComputeHash($file))}finally{$algorithm.Dispose();$file.Dispose()}
}
$parent='10000000-0000-0000-0000-000000000001'
$child='10000000-0000-0000-0000-000000000002'
$other='10000000-0000-0000-0000-000000000003'
$path=Join-Path $sessionDir ('rollout-2026-11-29T12-00-00-'+$child+'.jsonl')
$parentPath=Join-Path $sessionDir ('rollout-2026-11-29T12-00-00-'+$parent+'.jsonl')
$parentMeta=@{type='session_meta';payload=@{id=$parent;source='vscode'}}|ConvertTo-Json -Depth 4 -Compress
[IO.File]::WriteAllText($parentPath,($parentMeta+"`n"),[Text.UTF8Encoding]::new($false))
$meta=@{type='session_meta';payload=@{id=$child;parent_thread_id=$parent;agent_nickname='Example';agent_path='/root/example';source=@{subagent=@{thread_spawn=@{parent_thread_id=$parent;agent_nickname='Example';agent_path='/root/example'}}}}}|ConvertTo-Json -Depth 8 -Compress
[IO.File]::WriteAllText($path,($meta+"`n"),[Text.UTF8Encoding]::new($false))
$dbPath=Join-Path $fixture 'state_5.sqlite'
$db=[SyntheticEdgeDatabase]::new($dbPath)
try{
 $db.Execute("PRAGMA journal_mode=WAL; PRAGMA wal_autocheckpoint=0; CREATE TABLE threads(id TEXT PRIMARY KEY,rollout_path TEXT,history_mode TEXT,archived INTEGER); CREATE TABLE thread_spawn_edges(parent_thread_id TEXT NOT NULL,child_thread_id TEXT PRIMARY KEY,status TEXT NOT NULL);")
 $safePath=$path.Replace("'","''")
 $safeParentPath=$parentPath.Replace("'","''")
 $db.Execute("INSERT INTO threads VALUES('$parent','$safeParentPath','paginated',0); INSERT INTO threads VALUES('$child','$safePath','paginated',0); INSERT INTO thread_spawn_edges VALUES('$parent','$child','open');")
 # A moved Codex home may leave SQLite pointing at the old drive. Only the
 # exact filename in its dated local directory, with the same verified header,
 # can be used as a read-only replacement.
 $stalePath=Join-Path $fixture ('old-home\sessions\2026\11\29\'+[IO.Path]::GetFileName($path))
 $safeStale=$stalePath.Replace("'","''")
 $db.Execute("UPDATE threads SET rollout_path='$safeStale' WHERE id='$child';")
 $originalBytes=[IO.File]::ReadAllBytes($path)
 $beforeRelocationDb=Hash $dbPath;$beforeRelocationWal=Hash ($dbPath+'-wal')
 $relocated=[AITaskMonitor.CodexTitles.RolloutReader]::ReadNow($fixture,[string[]]@($child))
 Require ($relocated.Success -and $relocated.Paths.ContainsKey($child) -and
  [string]::Equals([string]$relocated.Paths[$child],$path,[StringComparison]::OrdinalIgnoreCase) -and
  $relocated.ParentReferences.ContainsKey($child) -and $relocated.ParentReferences[$child].ParentThreadId -ceq $parent -and
  $relocated.ParentReferences[$child].IdentityToken -ceq [AITaskMonitor.CodexObservation.CodexRecentEventObserver]::CaptureHeaderIdentity($path,$child)) 'A relocated verified child lost its path, identity or parent.'
 Require ((Hash $dbPath) -ceq $beforeRelocationDb -and (Hash ($dbPath+'-wal')) -ceq $beforeRelocationWal) 'Relocation modified the synthetic database.'
 $wrongHeader=@{type='session_meta';payload=@{id=$other;source='vscode'}}|ConvertTo-Json -Compress
 [IO.File]::WriteAllText($path,($wrongHeader+"`n"),[Text.UTF8Encoding]::new($false))
 $wrong=[AITaskMonitor.CodexTitles.RolloutReader]::ReadNow($fixture,[string[]]@($child))
 Require ($wrong.Success -and -not $wrong.Paths.ContainsKey($child)) 'A relocated file with another session identity was trusted.'
 [IO.File]::WriteAllBytes($path,$originalBytes)
 $db.Execute("INSERT INTO threads VALUES('$other','$safeStale','paginated',0);")
 $wrongName=[AITaskMonitor.CodexTitles.RolloutReader]::ReadNow($fixture,[string[]]@($other))
 Require ($wrongName.Success -and -not $wrongName.Paths.ContainsKey($other)) 'A stale path naming a different thread was relocated.'
 $db.Execute("DELETE FROM threads WHERE id='$other'; UPDATE threads SET rollout_path='$safePath' WHERE id='$child';")
 $beforeDb=Hash $dbPath;$beforeWal=Hash ($dbPath+'-wal')
 $open=[AITaskMonitor.CodexTitles.RolloutReader]::ReadNow($fixture,[string[]]@($child))
 Require $open.Success 'The synthetic database could not be read.'
 Require ($open.ParentReferences.ContainsKey($child)) 'The synthetic child was not found.'
 Require ($open.ParentReferences[$child].EdgeStatus -ceq 'open') 'An open edge was not recognized.'
 Require ((Hash $dbPath) -ceq $beforeDb -and (Hash ($dbPath+'-wal')) -ceq $beforeWal) 'The reader changed synthetic database data.'
 $root=[AITaskMonitor.CodexTitles.RolloutReader]::ReadNow($fixture,[string[]]@($parent))
 Require ($root.Success -and $root.ParentReferences[$parent].IsRoot -and -not $root.ParentReferences[$parent].Conflict) 'A valid root without optional thread_source was rejected.'
 $db.Execute("UPDATE thread_spawn_edges SET status='closed' WHERE child_thread_id='$child';")
 $closed=[AITaskMonitor.CodexTitles.RolloutReader]::ReadNow($fixture,[string[]]@($child))
 Require ($closed.Success -and $closed.ParentReferences[$child].EdgeStatus -ceq 'closed') 'A closed edge was not read.'
 $db.Execute("UPDATE thread_spawn_edges SET parent_thread_id='$other' WHERE child_thread_id='$child';")
 $conflict=[AITaskMonitor.CodexTitles.RolloutReader]::ReadNow($fixture,[string[]]@($child))
 Require ($conflict.Success -and $conflict.ParentReferences[$child].Conflict) 'A different parent was trusted.'
 $db.Execute("DELETE FROM thread_spawn_edges WHERE child_thread_id='$child';")
 $missing=[AITaskMonitor.CodexTitles.RolloutReader]::ReadNow($fixture,[string[]]@($child))
 Require ($missing.Success -and -not $missing.ParentReferences[$child].EdgeStatus -and -not $missing.ParentReferences[$child].Conflict) 'A missing edge was treated as closed.'
 $db.Execute('DROP TABLE thread_spawn_edges;')
 $withoutTable=[AITaskMonitor.CodexTitles.RolloutReader]::ReadNow($fixture,[string[]]@($child))
 Require ($withoutTable.Success -and -not $withoutTable.ParentReferences[$child].EdgeStatus -and -not $withoutTable.ParentReferences[$child].Conflict) 'A missing edge table was treated as an explicit close.'
 $db.Execute('CREATE TABLE thread_spawn_edges(parent_thread_id TEXT);')
 $beforeMalformedDb=Hash $dbPath;$beforeMalformedWal=Hash ($dbPath+'-wal')
 $unreadable=[AITaskMonitor.CodexTitles.RolloutReader]::ReadNow($fixture,[string[]]@($child))
 Require ($unreadable.Success -and -not $unreadable.ParentReferences[$child].EdgeStatus -and -not $unreadable.ParentReferences[$child].Conflict) 'A failed edge query was treated as an explicit close.'
 Require ((Hash $dbPath) -ceq $beforeMalformedDb -and (Hash ($dbPath+'-wal')) -ceq $beforeMalformedWal) 'The failed edge query modified the synthetic database.'
 $start=@{type='event_msg';payload=@{type='task_started';turn_id='fixture-turn'}}|ConvertTo-Json -Compress -Depth 8
 $action=@{type='event_msg';payload=@{type='item_completed';thread_id=$child;turn_id='fixture-turn';item=@{type='Reasoning';summary_text=@('**Synthetic completed work**')}}}|ConvertTo-Json -Compress -Depth 8
 [IO.File]::AppendAllText($path,($start+"`n"+$action+"`n"),[Text.UTF8Encoding]::new($false))
 $tokens=$null;$errors=$null;$ast=[Management.Automation.Language.Parser]::ParseFile((Join-Path $workspace 'windows\app\CodexProgress.ps1'),[ref]$tokens,[ref]$errors)
 if($errors.Count){throw 'The application source did not parse.'}
 $definitions=foreach($name in @('Prop','Codex-TurnStartIndex','Codex-FigmaCompleted','Codex-SafeLastText','Read-ObservedCodexTail','Codex-ParseLastAgentActivity','Test-CodexBenignTokenSuffix','Codex-LastAgentActivity','Confirm-CodexTerminal')){
  $node=$ast.Find({param($item) $item -is [Management.Automation.Language.FunctionDefinitionAst] -and $item.Name -eq $name},$true)
  if($null -eq $node){throw "Missing function: $name"};$node.Extent.Text
 }
 $historyCheck=@'
function Session-File([string]$id){if($id -ceq $child){return $path};return ''}
$identity=[AITaskMonitor.CodexObservation.CodexRecentEventObserver]::CaptureHeaderIdentity($path,$child)
Require ([bool]$identity) 'The fixture identity could not be captured.'
Require ((Codex-LastAgentActivity $child 'turn:fixture-turn' $path $identity $null) -ceq 'Synthetic completed work') 'The verified fixture did not provide its historical action.'
Require ((Codex-LastAgentActivity $child 'turn:fixture-turn' $path 'wrong-identity' $null) -ceq '') 'A replaced identity was trusted.'
Require ((Codex-LastAgentActivity $child 'turn:fixture-turn' $parentPath $identity $null) -ceq '') 'A different path was trusted.'
'@
 $beforeLog=Hash $path
 & ([scriptblock]::Create(($definitions -join "`n")+"`n"+$historyCheck))
 Require ((Hash $path) -ceq $beforeLog) 'Historical activity reading modified the synthetic journal.'
 $terminalCheck=@'
$terminalPath=Join-Path $sessionDir ('terminal-'+$child+'.jsonl')
$terminal=@{type='event_msg';payload=@{type='task_complete';turn_id='fixture-turn'}}|ConvertTo-Json -Compress
[IO.File]::WriteAllText($terminalPath,($meta+"`n"+$start+"`n"+$terminal+"`n"),[Text.UTF8Encoding]::new($false))
$identity=[AITaskMonitor.CodexObservation.CodexRecentEventObserver]::CaptureHeaderIdentity($terminalPath,$child)
Require ([bool]$identity) 'Could not capture the synthetic terminal identity.'
$script:codexRolloutReader=[PSCustomObject]@{}
$script:codexRolloutReader|Add-Member ScriptMethod RefreshSoon {param($id)}
$script:codexRolloutPaths=@{};$script:codexRolloutPaths[$child]=$terminalPath
$script:codexObservedStarts=@{};$script:codexObservedStarts[$child]=[PSCustomObject]@{Path=$terminalPath;StartKey='turn:fixture-turn';Identity=$identity}
$script:codexTerminalChecks=@{};$script:codexRolloutSnapshot=[PSCustomObject]@{CheckedTicks=@{}}
$file=Get-Item -LiteralPath $terminalPath
$terminalState=[PSCustomObject]@{State='completed';StartKey='turn:fixture-turn';ObservedLength=[long]$file.Length;ObservedStamp=[long]$file.LastWriteTimeUtc.Ticks}
Require (-not (Confirm-CodexTerminal $child $terminalState $terminalPath $identity)) 'A terminal was accepted before the later database check.'
$script:codexRolloutSnapshot.CheckedTicks[$child]=[Diagnostics.Stopwatch]::GetTimestamp()+[Diagnostics.Stopwatch]::Frequency
Require (Confirm-CodexTerminal $child $terminalState $terminalPath $identity) 'A verified terminal for the observed turn was not accepted.'
$foreign=$terminalState.PSObject.Copy();$foreign.StartKey='turn:other'
Require (-not (Confirm-CodexTerminal $child $foreign $terminalPath $identity)) 'A terminal for another turn was accepted.'
Require (-not (Confirm-CodexTerminal $child $terminalState $terminalPath 'wrong-identity')) 'A different source identity was accepted.'
$laterStart=@{type='event_msg';payload=@{type='task_started';turn_id='new-turn'}}|ConvertTo-Json -Compress
[IO.File]::AppendAllText($terminalPath,($laterStart+"`n"),[Text.UTF8Encoding]::new($false))
Require (-not (Confirm-CodexTerminal $child $terminalState $terminalPath $identity)) 'A newly appended turn was hidden by an older terminal snapshot.'
$replacement=Join-Path $sessionDir ('terminal-original-'+$child+'.jsonl')
[IO.File]::Move($terminalPath,$replacement)
[IO.File]::WriteAllText($terminalPath,($meta+"`n"+$start+"`n"+$terminal+"`n"),[Text.UTF8Encoding]::new($false))
$newFile=Get-Item -LiteralPath $terminalPath
$replacedState=[PSCustomObject]@{State='completed';StartKey='turn:fixture-turn';ObservedLength=[long]$newFile.Length;ObservedStamp=[long]$newFile.LastWriteTimeUtc.Ticks}
Require (-not (Confirm-CodexTerminal $child $replacedState $terminalPath $identity)) 'A same-path replacement reused an old source identity.'
'@
 & ([scriptblock]::Create(($definitions -join "`n")+"`n"+$terminalCheck))
 Write-Output 'Synthetic SQLite edges, missing table, failed query, verified terminals and database preservation passed.'
}finally{$db.Dispose()}
