$ErrorActionPreference='Stop'
$source=Join-Path $PSScriptRoot '..\app\CodexProgress.ps1'
Add-Type -Path (Join-Path $PSScriptRoot '..\app\CodexRecentEventObserver.cs') -ErrorAction Stop
Add-Type -TypeDefinition @'
using System;
using System.IO;
using System.Text;
using System.Threading;
using System.Threading.Tasks;
public sealed class SyntheticLongAppender : IDisposable {
 private readonly string path; private readonly Task task; private volatile bool stopped;
 private int writes, failed;
 public int Writes { get { return Volatile.Read(ref writes); } }
 public bool Failed { get { return Volatile.Read(ref failed) != 0; } }
 public SyntheticLongAppender(string path) { this.path=path; task=Task.Factory.StartNew(Work); }
 private void Work() {
  byte[] data=Encoding.UTF8.GetBytes("{\"type\":\"event_msg\",\"payload\":{\"type\":\"token_count\"}}\n");
  try {
   using(var file=new FileStream(path,FileMode.Append,FileAccess.Write,FileShare.ReadWrite|FileShare.Delete)) {
    while(!stopped) { file.Write(data,0,data.Length);file.Flush();Interlocked.Increment(ref writes);Thread.Sleep(100); }
   }
  } catch { Interlocked.Exchange(ref failed,1); }
 }
 public void Dispose() { stopped=true; task.Wait(5000); }
}
'@ -ErrorAction Stop
$tokens=$null;$errors=$null
$ast=[Management.Automation.Language.Parser]::ParseFile($source,[ref]$tokens,[ref]$errors)
if($errors.Count){throw 'Application source could not be parsed.'}
$names=@('Prop','Lock-State','Find-PriorLifecycle','Read-TailText','Thread-State','Update-CodexRolloutPaths','Confirm-CodexTerminal','Session-File',
 'Codex-Uncertain','Codex-TurnStartIndex','Codex-FigmaCompleted','Codex-SafeLastText','Read-ObservedCodexTail',
 'Codex-ParseLastAgentActivity','Codex-LastAgentActivity','Codex-Activity','Group-CodexTasks','Codex-Tasks',
 'Unconfirmed-Tasks','Preserve-CodexTitle','Source-Snapshot','Localized-TaskActivity')
$definitions=foreach($name in $names){
 $node=$ast.Find({param($item) $item -is [Management.Automation.Language.FunctionDefinitionAst] -and $item.Name -eq $name},$true)
 if($null -eq $node){throw ('Missing function: '+$name)}
 $node.Extent.Text
}
$checks=@'
function Require([bool]$value,[string]$message){if(-not $value){throw $message}}
function Tr([string]$value){return 'Last: '}
function Codex-IndexCandidates{return @($script:fixtureSessions)}
function Codex-UnindexedCandidates([bool]$HasIndexedHistory){return @()}
function Manual-Tasks($sessions){return @{}}
function Codex-Plan([string]$id){return @()}
function Claude-ConnectionState{return 'disconnected'}
function Plan-Progress($steps,[int]$fallback){return $fallback}
$fixture=[IO.Path]::GetFullPath((Join-Path ([IO.Path]::GetTempPath()) ('aitm-long-pipeline-'+[guid]::NewGuid().ToString('N'))))
$prefix=[IO.Path]::GetFullPath([IO.Path]::GetTempPath()).TrimEnd('\')+'\'
if(-not $fixture.StartsWith($prefix,[StringComparison]::OrdinalIgnoreCase) -or [IO.Directory]::Exists($fixture)){throw 'Unsafe synthetic fixture.'}
$codexHome=$fixture;$sessionsDirectory=Join-Path $fixture 'sessions';$lockDirectory=Join-Path $fixture 'thread-writer-locks'
[void][IO.Directory]::CreateDirectory($sessionsDirectory);[void][IO.Directory]::CreateDirectory($lockDirectory)
$sessionIndex=Join-Path $fixture 'session_index.jsonl';[IO.File]::WriteAllText($sessionIndex,'')
$id='synthetic-pipeline';$path=Join-Path $sessionsDirectory ($id+'.jsonl');$utf8=[Text.UTF8Encoding]::new($false)
$header=@{type='session_meta';payload=@{id=$id}}|ConvertTo-Json -Compress
$start=@{timestamp=[DateTime]::UtcNow.ToString('o');type='event_msg';payload=@{type='task_started';turn_id='long-turn'}}|ConvertTo-Json -Compress
$padding=@{type='response_item';payload=@{type='function_call_output';output=('x'*524288)}}|ConvertTo-Json -Compress -Depth 4
$largePadding=@{type='response_item';payload=@{type='function_call_output';output=('x'*4755352)}}|ConvertTo-Json -Compress -Depth 4
$summary=@{type='response_item';payload=@{type='reasoning';summary=@(@{type='summary_text';text='**Synthetic pipeline heading**'});content=@(@{text='PRIVATE_THOUGHT'})}}|ConvertTo-Json -Compress -Depth 6
$writer=[IO.StreamWriter]::new($path,$false,$utf8)
try{$writer.WriteLine($header);$writer.WriteLine($start);$writer.WriteLine($largePadding);for($i=0;$i -lt 10;$i++){$writer.WriteLine($padding)};$writer.WriteLine($summary)}finally{$writer.Dispose()}
$identity=[AITaskMonitor.CodexObservation.CodexRecentEventObserver]::CaptureHeaderIdentity($path,$id)
Require ([bool]$identity) 'The synthetic pipeline identity was unavailable.'
$script:fixtureSessions=@([PSCustomObject]@{id=$id;thread_name='Synthetic chat';updated_at='revision'})
$script:fixturePaths=@{};$script:fixturePaths[$id]=$path
$script:codexRolloutReader=[PSCustomObject]@{}
$script:codexRolloutReader|Add-Member ScriptMethod Snapshot {param($syntheticHome,$ids,$revisions)
 $checked=@{};foreach($item in $ids){$checked[$item]=[Diagnostics.Stopwatch]::GetTimestamp()}
 return [PSCustomObject]@{Paths=$script:fixturePaths;ParentReferences=@{};CheckedTicks=$checked}
}
$script:codexRolloutReader|Add-Member ScriptMethod RefreshSoon {param($item)}
$script:codexRecentEventObserver=[AITaskMonitor.CodexObservation.CodexRecentEventObserver]::new($sessionsDirectory)
$script:codexRootEvidenceReader=$null
$script:sessionDiscovery=@{Gate=[object]::new();Files=@{};DatedMisses=@{};RolloutMisses=@{};IndexVersions=@{};RetrySeconds=5;HotUntilTicks=0}
$script:sessionDates=@{};$script:unindexedPaths=@{};$script:lifecycleState=@{};$script:planCache=@{};$script:planConfirmations=@{};$script:observedCodex=@{}
$script:codexRolloutPaths=@{};$script:codexObservedStarts=@{};$script:codexTerminalChecks=@{};$script:codexRolloutSnapshot=$null
$script:lastClaudeTasks=@();$script:lastCodexTasks=@();$script:resolvedLanguage='en';$script:codexCloudModulesAvailable=$false;$script:externalProviderModulesAvailable=$false
$ClaudeEventFile='';$script:monitorStartedUtc=[DateTime]::UtcNow.AddMinutes(-1)
try{
 $appender=[SyntheticLongAppender]::new($path)
 try{
  $watch=[Diagnostics.Stopwatch]::StartNew();$card=$null;$visibleCount=0;$longStartCount=0;$activeCount=0
  do{
   $snapshot=Source-Snapshot
   Require (@($snapshot.Unavailable) -notcontains 'Codex') 'The synthetic Codex source became unavailable.'
   $matches=@($snapshot.Tasks|Where-Object {[string]$_.Id -ceq $id})
   if($matches.Count -eq 1){$visibleCount++;if([string]$matches[0].StartKey -ceq 'turn:long-turn'){$longStartCount++};if($matches[0].Active){$activeCount++}}
   if($matches.Count -eq 1 -and [string]$matches[0].TaskLastActivity -ceq 'Synthetic pipeline heading'){$card=$matches[0];break}
   Start-Sleep -Milliseconds 80
  }while($watch.ElapsedMilliseconds -lt 30000)
  Require (-not $appender.Failed -and $appender.Writes -ge 5) 'The sustained synthetic append did not run during the search.'
  $continuousMilliseconds=$watch.ElapsedMilliseconds;$continuousWrites=$appender.Writes
 }finally{$appender.Dispose()}
 if($null -eq $card){
  $probe=$script:codexRecentEventObserver.LongLifecycle($id,$path,$identity)
  $file=Get-Item -LiteralPath $path
  Write-Output ('Synthetic diagnostics: ready='+[bool]$probe.Ready+'; checks='+[long]$probe.CheckCount+'; scanned='+[long]$probe.BytesScanned+'; version-current='+([long]$probe.FileLength -eq [long]$file.Length -and [long]$probe.LastWriteUtcTicks -eq $file.LastWriteTimeUtc.Ticks)+'; cards='+@($snapshot.Tasks).Count+'; visible='+$visibleCount+'; long-start='+$longStartCount+'; active='+$activeCount)
 }
 Require ($null -ne $card -and $card.Active -and $card.StartKey -ceq 'turn:long-turn') 'The cold long turn did not reach the visible task card.'
 Require ((Localized-TaskActivity $card) -ceq 'Last: Synthetic pipeline heading') 'The prior summary was displayed as a current operation.'
 Require (-not (($snapshot|ConvertTo-Json -Compress -Depth 8) -match 'PRIVATE_THOUGHT')) 'Raw reasoning escaped into the task snapshot.'
 $newStart=@{timestamp=[DateTime]::UtcNow.ToString('o');type='event_msg';payload=@{type='task_started';turn_id='next-turn'}}|ConvertTo-Json -Compress
 [IO.File]::AppendAllText($path,($newStart+"`n"),$utf8)
 $watch.Restart();$next=$null
 do{
  $snapshot=Source-Snapshot
  $matches=@($snapshot.Tasks|Where-Object {[string]$_.Id -ceq $id -and [string]$_.StartKey -ceq 'turn:next-turn'})
  if($matches.Count -eq 1){$next=$matches[0];break}
  Start-Sleep -Milliseconds 80
 }while($watch.ElapsedMilliseconds -lt 10000)
 Require ($null -ne $next -and -not $next.TaskLastActivity) 'A new turn reused the long preceding turn heading.'
 Write-Output ('Synthetic long lifecycle pipeline: cold active chat, honest heading and new-turn isolation passed; append writes='+$continuousWrites+'; elapsed-ms='+$continuousMilliseconds+'.')
}finally{
 $script:codexRecentEventObserver.Dispose()
 foreach($item in @($path,$sessionIndex)){if([IO.File]::Exists($item)){[IO.File]::Delete($item)}}
 foreach($directory in @($sessionsDirectory,$lockDirectory,$fixture)){if([IO.Directory]::Exists($directory)){[IO.Directory]::Delete($directory)}}
}
'@
& ([scriptblock]::Create(($definitions -join "`n")+"`n"+$checks))
