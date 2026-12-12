$ErrorActionPreference='Stop'
$source=Join-Path $PSScriptRoot '..\app\CodexProgress.ps1'
Add-Type -Path (Join-Path $PSScriptRoot '..\app\CodexRecentEventObserver.cs') -ErrorAction Stop
Add-Type -TypeDefinition @'
using System;
using System.IO;
using System.Text;
using System.Collections.Generic;
using System.Threading;
using System.Threading.Tasks;
public sealed class SyntheticLongAppender : IDisposable {
 private readonly string path; private readonly Task task; private volatile bool stopped;
 private readonly object gate = new object(); private readonly Queue<byte[]> pending = new Queue<byte[]>();
 private int writes, failed, queuedWrites;
 public int Writes { get { return Volatile.Read(ref writes); } }
 public bool Failed { get { return Volatile.Read(ref failed) != 0; } }
 public int QueuedWrites { get { return Volatile.Read(ref queuedWrites); } }
 public void Enqueue(string line) { lock(gate) { pending.Enqueue(Encoding.UTF8.GetBytes(line+"\n")); } }
 public SyntheticLongAppender(string path) { this.path=path; task=Task.Factory.StartNew(Work); }
 private void Work() {
  byte[] data=Encoding.UTF8.GetBytes("{\"type\":\"event_msg\",\"payload\":{\"type\":\"token_count\"}}\n");
  try {
   using(var file=new FileStream(path,FileMode.Append,FileAccess.Write,FileShare.ReadWrite|FileShare.Delete)) {
    while(!stopped) {
     byte[] next; bool queued; lock(gate) { queued = pending.Count > 0; next = queued ? pending.Dequeue() : data; }
     file.Write(next,0,next.Length);file.Flush();Interlocked.Increment(ref writes);if(queued) Interlocked.Increment(ref queuedWrites);Thread.Sleep(25);
    }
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
 'Codex-ParseLastAgentActivity','Test-CodexBenignTokenSuffix','Codex-LastAgentActivity','Codex-Activity','Group-CodexTasks','Codex-Tasks',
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
$raceFiles=[Collections.Generic.List[string]]::new()
try{
 $appender=[SyntheticLongAppender]::new($path)
 try{
  $watch=[Diagnostics.Stopwatch]::StartNew();$card=$null;$visibleCount=0;$longStartCount=0;$activeCount=0
  do{
   $snapshot=Source-Snapshot
   Require (@($snapshot.Unavailable) -notcontains 'Codex') 'The synthetic Codex source became unavailable.'
   $matches=@($snapshot.Tasks|Where-Object {[string]$_.Id -ceq $id})
   if($matches.Count -eq 1){$visibleCount++;if([string]$matches[0].StartKey -ceq 'turn:long-turn'){$longStartCount++};if($matches[0].Active){$activeCount++}}
   if($appender.Writes -ge 5 -and $matches.Count -eq 1 -and [string]$matches[0].TaskLastActivity -ceq 'Synthetic pipeline heading'){$card=$matches[0];break}
   Start-Sleep -Milliseconds 80
  }while($watch.ElapsedMilliseconds -lt 30000)
  Require (-not $appender.Failed -and $appender.Writes -ge 5) 'The sustained synthetic append did not run during the search.'
  if($null -ne $card){
   # Exercise the transition after the first successful observation as well
   # as the initial eventual success. The running task must not lose its
   # displayed last action during normal concurrent appends.
   for($sample=0;$sample -lt 8;$sample++){
    Start-Sleep -Milliseconds 100
    $nextSnapshot=Source-Snapshot
    $matches=@($nextSnapshot.Tasks|Where-Object {[string]$_.Id -ceq $id -and [string]$_.StartKey -ceq 'turn:long-turn' -and $_.Active})
    $sameTask=@($nextSnapshot.Tasks|Where-Object {[string]$_.Id -ceq $id})
    Require ($matches.Count -eq 1 -and [string]$matches[0].TaskLastActivity -ceq 'Synthetic pipeline heading') ('The action disappeared during a concurrent refresh; sample='+$sample+'; tasks='+$sameTask.Count+'; active-turn='+$matches.Count+'; activity-present='+($sameTask.Count -eq 1 -and [bool]$sameTask[0].TaskLastActivity)+'; identity-present='+($sameTask.Count -eq 1 -and [bool]$sameTask[0].ActivityIdentity)+'.')
   }
   $ending=@{timestamp=[DateTime]::UtcNow.ToString('o');type='event_msg';payload=@{type='task_complete';turn_id='long-turn'}}|ConvertTo-Json -Compress
   $queuedBefore=$appender.QueuedWrites;$appender.Enqueue($ending)
   $endingWatch=[Diagnostics.Stopwatch]::StartNew();$ended=$false
   do{
    if($appender.QueuedWrites -le $queuedBefore){Start-Sleep -Milliseconds 30;continue}
    $current=Source-Snapshot
    if(@($current.Tasks|Where-Object {[string]$_.Id -ceq $id}).Count -eq 0){$ended=$true;break}
    Start-Sleep -Milliseconds 80
   }while($endingWatch.ElapsedMilliseconds -lt 10000)
   Require ($ended) 'A completed turn remained visible during concurrent appends.'
   for($sample=0;$sample -lt 4;$sample++){
    Start-Sleep -Milliseconds 100
    $current=Source-Snapshot
    Require (@($current.Tasks|Where-Object {[string]$_.Id -ceq $id}).Count -eq 0) 'A completed turn reappeared during later appends.'
   }
   $newStart=@{timestamp=[DateTime]::UtcNow.ToString('o');type='event_msg';payload=@{type='task_started';turn_id='stream-next-turn'}}|ConvertTo-Json -Compress
   $newSummary=@{type='response_item';payload=@{type='reasoning';summary=@(@{type='summary_text';text='**Synthetic next-turn action**'})}}|ConvertTo-Json -Compress -Depth 6
   $queuedBefore=$appender.QueuedWrites;$appender.Enqueue($newStart);$appender.Enqueue($newSummary)
   $newWatch=[Diagnostics.Stopwatch]::StartNew();$newCard=$null
   do{
    if($appender.QueuedWrites -lt ($queuedBefore+2)){Start-Sleep -Milliseconds 30;continue}
    $current=Source-Snapshot
    $matches=@($current.Tasks|Where-Object {[string]$_.Id -ceq $id -and [string]$_.StartKey -ceq 'turn:stream-next-turn' -and $_.Active})
    if($matches.Count -eq 1 -and [string]$matches[0].TaskLastActivity -ceq 'Synthetic next-turn action'){$newCard=$matches[0];break}
    if($matches.Count -eq 1 -and [string]$matches[0].TaskLastActivity -ceq 'Synthetic pipeline heading'){throw 'A new turn displayed the previous turn action.'}
    Start-Sleep -Milliseconds 80
   }while($newWatch.ElapsedMilliseconds -lt 10000)
   $lastTask=@($current.Tasks|Where-Object {[string]$_.Id -ceq $id})
   Require ($null -ne $newCard) ('A new turn and its action were not recovered during concurrent appends; tasks='+$lastTask.Count+'; active-turn='+$matches.Count+'; active='+($lastTask.Count -eq 1 -and [bool]$lastTask[0].Active)+'; action-present='+($lastTask.Count -eq 1 -and [bool]$lastTask[0].TaskLastActivity)+'; queued='+$appender.QueuedWrites+'.')
  }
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

 # Recovering an older long proof must inspect records arriving after the
 # advance and before its lifecycle is used to construct a task card.
 $originalThreadState=(Get-Item Function:\Thread-State).ScriptBlock
 $script:syntheticOriginalThreadState=$originalThreadState
 $originalObserver=$script:codexRecentEventObserver
 $script:syntheticRaceTarget=''
 $threadStateProxy={
  param([string]$requested,[bool]$allowPrior=$false,[bool]$deferPrior=$false)
  if($requested -ceq $script:syntheticRaceTarget){
   $item=Get-Item -LiteralPath $script:fixturePaths[$requested]
   return [PSCustomObject]@{State='unknown';HasStartMarker=$false;AmbiguousTerminal=$false;
    UpdatedUtc=[DateTime]::UtcNow;ObservedLength=[long]$item.Length;ObservedStamp=$item.LastWriteTimeUtc.Ticks;
    StartKey='';StartedUtc=[DateTime]::MinValue;LockState='present'}
  }
  return (& $script:syntheticOriginalThreadState $requested $allowPrior $deferPrior)
 }
 try{
  Set-Item Function:\Thread-State $threadStateProxy
  foreach($kind in @('token','terminal','new-turn')){
   $raceId='synthetic-proof-race-'+$kind;$racePath=Join-Path $sessionsDirectory ($raceId+'.jsonl')
   $raceFiles.Add($racePath);$script:fixturePaths[$raceId]=$racePath
   $raceHeader=@{type='session_meta';payload=@{id=$raceId}}|ConvertTo-Json -Compress
   $raceStart=@{timestamp=[DateTime]::UtcNow.ToString('o');type='event_msg';payload=@{type='task_started';turn_id='race-turn'}}|ConvertTo-Json -Compress
   $raceWriter=[IO.StreamWriter]::new($racePath,$false,$utf8)
   try{$raceWriter.WriteLine($raceHeader);$raceWriter.WriteLine($raceStart);for($i=0;$i -lt 5;$i++){$raceWriter.WriteLine($padding)};$raceWriter.WriteLine($summary)}finally{$raceWriter.Dispose()}
   $raceIdentity=[AITaskMonitor.CodexObservation.CodexRecentEventObserver]::CaptureHeaderIdentity($racePath,$raceId)
   $raceWatch=[Diagnostics.Stopwatch]::StartNew();$raceProof=$null;$raceBaseline=$null
   do{
    $raceBaseline=$originalObserver.Snapshot($raceId,$racePath)
    $raceProof=$originalObserver.LongLifecycle($raceId,$racePath,$raceIdentity)
    if($raceBaseline.BaselineReady -and $raceProof.Ready -and $raceProof.TurnId -ceq 'race-turn'){break}
    Start-Sleep -Milliseconds 20
   }while($raceWatch.ElapsedMilliseconds -lt 15000)
   Require ($raceBaseline.BaselineReady -and $raceProof.Ready -and $raceProof.TurnId -ceq 'race-turn') 'The synthetic race proof did not become available.'
   $token=@{timestamp=[DateTime]::UtcNow.ToString('o');type='event_msg';payload=@{type='token_count'}}|ConvertTo-Json -Compress
   $raceTerminal=@{timestamp=[DateTime]::UtcNow.ToString('o');type='event_msg';payload=@{type='task_complete';turn_id='race-turn'}}|ConvertTo-Json -Compress
   $raceNext=@{timestamp=[DateTime]::UtcNow.ToString('o');type='event_msg';payload=@{type='task_started';turn_id='race-next'}}|ConvertTo-Json -Compress
   [IO.File]::AppendAllText($racePath,($token+"`n"),$utf8)
   $script:syntheticRaceTarget=$raceId;$script:syntheticRaceInjected=$false
   $script:syntheticRaceLine=switch($kind){'token'{$token}'terminal'{$raceTerminal}'new-turn'{$raceNext}}
   $proxy=[PSCustomObject]@{Inner=$originalObserver;Proof=$raceProof}
   $proxy|Add-Member ScriptMethod Snapshot {param($thread,$file) return $this.Inner.Snapshot($thread,$file)}
   $proxy|Add-Member ScriptMethod LongLifecycle {param($thread,$file,$token) if($thread -ceq $script:syntheticRaceTarget){return $this.Proof};return $this.Inner.LongLifecycle($thread,$file,$token)}
   $proxy|Add-Member ScriptMethod AdvanceLongSnapshot {
    param($thread,$file,$token,$proof)
    $advanced=$this.Inner.AdvanceLongSnapshot($thread,$file,$token,$proof)
    if($thread -ceq $script:syntheticRaceTarget -and $advanced.Ready -and -not $script:syntheticRaceInjected){
     [IO.File]::AppendAllText($file,($script:syntheticRaceLine+[string][char]10),$utf8);$script:syntheticRaceInjected=$true
    }
    return $advanced
   }
   $script:codexRecentEventObserver=$proxy
   $script:fixtureSessions+=@([PSCustomObject]@{id=$raceId;thread_name='Synthetic race';updated_at='revision'})
   $cards=@(Codex-Tasks)
   Require $script:syntheticRaceInjected ('The '+$kind+' suffix was not injected after the proof advance.')
   $raceCards=@($cards|Where-Object {[string]$_.Id -ceq $raceId})
   if($kind -ceq 'token'){
    Require ($raceCards.Count -eq 1 -and $raceCards[0].Active -and $raceCards[0].StartKey -ceq 'turn:race-turn') 'A harmless token hid the proven turn.'
   }else{
    Require (@($raceCards|Where-Object {$_.Active -and $_.StartKey -ceq 'turn:race-turn'}).Count -eq 0) ('A '+$kind+' after advance restored the old active turn.')
   }
   $script:fixtureSessions=@($script:fixtureSessions|Where-Object {[string]$_.id -cne $raceId})
   [void]$script:fixturePaths.Remove($raceId);[void]$script:observedCodex.Remove($raceId);[void]$script:codexObservedStarts.Remove($raceId)
   $script:codexRecentEventObserver=$originalObserver
  }
 }finally{
  $script:syntheticRaceTarget='';$script:codexRecentEventObserver=$originalObserver
  Set-Item Function:\Thread-State $originalThreadState
 }

 # Warm-start case: the monitor observed this turn while its start was near
 # the tail. Incremental growth keeps the lifecycle cached after the start
 # moves beyond the eight-MiB synchronous activity window.
 $complete=@{timestamp=[DateTime]::UtcNow.ToString('o');type='event_msg';payload=@{type='task_complete';turn_id='long-turn'}}|ConvertTo-Json -Compress
 $cachedStart=@{timestamp=[DateTime]::UtcNow.ToString('o');type='event_msg';payload=@{type='task_started';turn_id='cached-turn'}}|ConvertTo-Json -Compress
 [IO.File]::AppendAllText($path,($complete+"`n"+$cachedStart+"`n"),$utf8)
 $neighbor='synthetic-neighbor';$neighborPath=Join-Path $sessionsDirectory ($neighbor+'.jsonl')
 $neighborHeader=@{type='session_meta';payload=@{id=$neighbor}}|ConvertTo-Json -Compress
 $neighborStart=@{timestamp=[DateTime]::UtcNow.ToString('o');type='event_msg';payload=@{type='task_started';turn_id='neighbor-turn'}}|ConvertTo-Json -Compress
 [IO.File]::WriteAllText($neighborPath,($neighborHeader+"`n"+$neighborStart+"`n"),$utf8)
 $script:fixturePaths[$neighbor]=$neighborPath
 $script:fixtureSessions+=@([PSCustomObject]@{id=$neighbor;thread_name='Synthetic neighbor';updated_at='revision'})
 $watch.Restart();$seeded=$false
 do{
  $snapshot=Source-Snapshot
  $matches=@($snapshot.Tasks|Where-Object {[string]$_.Id -ceq $id -and [string]$_.StartKey -ceq 'turn:cached-turn' -and $_.Active -and $_.ActivityIdentity})
  if($matches.Count -eq 1){$seeded=$true;break}
  Start-Sleep -Milliseconds 80
 }while($watch.ElapsedMilliseconds -lt 10000)
 Require ($seeded) 'The warm synthetic turn could not be observed before growth.'
 for($batch=0;$batch -lt 9;$batch++){
  [IO.File]::AppendAllText($path,(($padding+"`n")*3),$utf8)
  $watch.Restart();$observed=$false
  do{
   $snapshot=Source-Snapshot
   $matches=@($snapshot.Tasks|Where-Object {[string]$_.Id -ceq $id -and [string]$_.StartKey -ceq 'turn:cached-turn' -and $_.Active})
   if($matches.Count -eq 1){$observed=$true;break}
   Start-Sleep -Milliseconds 80
  }while($watch.ElapsedMilliseconds -lt 5000)
  Require ($observed) ('Incremental growth lost the observed warm turn; batch='+$batch+'; cards='+@($snapshot.Tasks).Count+'.')
 }
 $fresh=@{type='response_item';payload=@{type='reasoning';summary=@(@{type='summary_text';text='**Synthetic fresh heading**'});content=@(@{text='PRIVATE_THOUGHT'})}}|ConvertTo-Json -Compress -Depth 6
 [IO.File]::AppendAllText($path,($fresh+"`n"),$utf8)
 $tail=Read-ObservedCodexTail $path $id 8388608 $true
 Require ((Codex-TurnStartIndex ($tail -split "`r?`n") 'cached-turn' $id) -lt 0) 'The warm turn did not outgrow the synchronous window.'
 $appender=[SyntheticLongAppender]::new($path)
 try{
  $watch.Restart();$warmCard=$null
  do{
   $snapshot=Source-Snapshot
   $matches=@($snapshot.Tasks|Where-Object {[string]$_.Id -ceq $id -and [string]$_.StartKey -ceq 'turn:cached-turn' -and $_.Active})
   Require (@($snapshot.Tasks|Where-Object {[string]$_.Id -ceq $neighbor -and $_.Active}).Count -eq 1) 'The neighboring active task disappeared.'
   if($appender.Writes -ge 5 -and $matches.Count -eq 1 -and [string]$matches[0].TaskLastActivity -ceq 'Synthetic fresh heading'){$warmCard=$matches[0];break}
   Start-Sleep -Milliseconds 80
  }while($watch.ElapsedMilliseconds -lt 25000)
  Require (-not $appender.Failed -and $appender.Writes -ge 5) 'The warm synthetic journal was not updated continuously.'
 }finally{$appender.Dispose()}
 Require ($null -ne $warmCard) 'A cached long turn lost its fresh nearby heading.'
 Require ((Localized-TaskActivity $warmCard) -ceq 'Last: Synthetic fresh heading') 'A historical heading was presented as current.'
 # Only a proof issued by the real observer for the selected source and turn
 # may authorize a heading beyond the ordinary synchronous window.
 $actualObserver=$script:codexRecentEventObserver
 $watch.Restart();$actualProof=$null
 do{
  $actualProof=$actualObserver.LongLifecycle($id,$path,$identity);$verifiedFile=Get-Item -LiteralPath $path
  if($actualProof.Ready -and $actualProof.TurnId -ceq 'cached-turn' -and
     [long]$actualProof.FileLength -eq [long]$verifiedFile.Length -and $actualProof.LastWriteUtcTicks -eq $verifiedFile.LastWriteTimeUtc.Ticks){break}
  Start-Sleep -Milliseconds 80
 }while($watch.ElapsedMilliseconds -lt 30000)
 Require ($actualProof.Ready -and $actualProof.TurnId -ceq 'cached-turn' -and [long]$actualProof.FileLength -eq [long]$verifiedFile.Length) 'A matching observer proof was not established.'
 Require ((Codex-LastAgentActivity $id 'turn:cached-turn' $path $identity $null $actualProof) -ceq 'Synthetic fresh heading') 'A matching long-turn proof did not recover the nearby heading.'
 Require ((Codex-LastAgentActivity $id 'turn:cached-turn' $path 'other-identity' $null $actualProof) -ceq '') 'A proof from another file identity was accepted.'
 Require ((Codex-LastAgentActivity $id 'turn:other-turn' $path $identity $null $actualProof) -ceq '') 'A proof from another turn was accepted.'
 Require ((Codex-LastAgentActivity $id 'turn:cached-turn' $neighborPath $identity $null $actualProof) -ceq '') 'A different selected path was accepted.'
 $fabricated=[PSCustomObject]@{Ready=$true;Lifecycle='task_started';IdentityToken=$identity;TurnId='cached-turn';FileLength=[long]$verifiedFile.Length;LastWriteUtcTicks=$verifiedFile.LastWriteTimeUtc.Ticks;AnchorDigest=$actualProof.AnchorDigest;TailLength=$actualProof.TailLength;TailDigest=$actualProof.TailDigest}
 Require ((Codex-LastAgentActivity $id 'turn:cached-turn' $path $identity $null $fabricated) -ceq '') 'A fabricated proof was accepted.'
 $cachedComplete=@{timestamp=[DateTime]::UtcNow.ToString('o');type='event_msg';payload=@{type='task_complete';turn_id='cached-turn'}}|ConvertTo-Json -Compress
 [IO.File]::AppendAllText($path,($cachedComplete+"`n"),$utf8)
 $watch.Restart();$completed=$false
 do{
  $snapshot=Source-Snapshot
  if(@($snapshot.Tasks|Where-Object {[string]$_.Id -ceq $id}).Count -eq 0 -and
     @($snapshot.Tasks|Where-Object {[string]$_.Id -ceq $neighbor -and $_.Active}).Count -eq 1){$completed=$true;break}
  Start-Sleep -Milliseconds 80
 }while($watch.ElapsedMilliseconds -lt 10000)
 Require ($completed) 'A completed cached turn remained visible or hid its active neighbor.'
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
 foreach($item in @($path,$sessionIndex,$neighborPath)+@($raceFiles)){if($item -and [IO.File]::Exists($item)){[IO.File]::Delete($item)}}
 foreach($directory in @($sessionsDirectory,$lockDirectory,$fixture)){if([IO.Directory]::Exists($directory)){[IO.Directory]::Delete($directory)}}
}
'@
& ([scriptblock]::Create(($definitions -join "`n")+"`n"+$checks))
