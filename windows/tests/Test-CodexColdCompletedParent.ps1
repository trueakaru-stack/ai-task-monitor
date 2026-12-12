$ErrorActionPreference='Stop'
$workspace=[IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..\..')).TrimEnd('\')
$build=[IO.Path]::GetFullPath((Join-Path $workspace 'build'))
$token=[guid]::NewGuid().ToString('N')
$fixture=[IO.Path]::GetFullPath((Join-Path $build ('synthetic-cold-codex-'+$token)))
if(-not [string]::Equals([IO.Directory]::GetParent($fixture).FullName,$build,[StringComparison]::OrdinalIgnoreCase) -or
   [IO.Directory]::Exists($fixture) -or [IO.File]::Exists($fixture)){throw 'Unsafe synthetic fixture path.'}
for($item=[IO.DirectoryInfo]::new($build);$null -ne $item;$item=$item.Parent){
 if($item.Exists -and (($item.Attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0)){throw 'Synthetic fixture parent is redirected.'}
}
$userPath=[Environment]::GetEnvironmentVariable('Path','User')
$machinePath=[Environment]::GetEnvironmentVariable('Path','Machine')
$priorTemp=$env:TEMP;$priorTmp=$env:TMP;$priorModuleCache=$env:PSModuleAnalysisCachePath
[void][IO.Directory]::CreateDirectory($fixture)
$marker=Join-Path $fixture '.synthetic-test-fixture'
[IO.File]::WriteAllText($marker,$token)
$env:TEMP=$fixture;$env:TMP=$fixture;$env:PSModuleAnalysisCachePath=Join-Path $fixture 'module-analysis.cache'
try{
 $app=Join-Path $workspace 'windows\app'
 Add-Type -Path (Join-Path $app 'CodexRecentEventObserver.cs') -ErrorAction Stop
 $tokens=$null;$errors=$null
 $ast=[Management.Automation.Language.Parser]::ParseFile((Join-Path $app 'CodexProgress.ps1'),[ref]$tokens,[ref]$errors)
 if($errors.Count){throw 'Application source could not be parsed.'}
 $names=@('Prop','Lock-State','Find-PriorLifecycle','Read-TailText','Thread-State','Update-CodexRolloutPaths',
  'Confirm-CodexTerminal','Session-File','Codex-Uncertain','Codex-SubagentMetadata','Codex-ReadSubagentMetadata','Codex-TurnStartIndex','Codex-FigmaCompleted',
  'Codex-SafeLastText','Read-ObservedCodexTail','Codex-ParseLastAgentActivity','Test-CodexBenignTokenSuffix','Codex-LastAgentActivity',
  'Codex-Activity','Group-CodexTasks','Codex-Tasks','Unconfirmed-Tasks','Preserve-CodexTitle','Source-Snapshot')
 $definitions=foreach($name in $names){
  $node=$ast.Find({param($item) $item -is [Management.Automation.Language.FunctionDefinitionAst] -and $item.Name -eq $name},$true)
  if($null -eq $node){throw ('Missing function: '+$name)}
  $node.Extent.Text
 }
 $checks=@'
function Require([bool]$ok,[string]$message){if(-not $ok){throw $message}}
function Codex-IndexCandidates{return @($script:fixtureSessions)}
function Codex-UnindexedCandidates([bool]$HasIndexedHistory){$script:codexDiscoveryFailed=$false;return @()}
function Manual-Tasks($sessions){return @{}}
function Codex-Plan([string]$id){return @()}
function Claude-ConnectionState{return 'disconnected'}
function Plan-Progress($steps,[int]$fallback){return $fallback}
function Write-SyntheticEvent([string]$path,[string]$kind,[string]$turn,[DateTime]$time){
 $event=@{timestamp=$time.ToString('o');type='event_msg';payload=@{type=$kind;turn_id=$turn}}|ConvertTo-Json -Compress
 [IO.File]::AppendAllText($path,($event+"`n"),[Text.UTF8Encoding]::new($false))
}
$fixtureHome=$args[0];$codexHome=$fixtureHome;$sessionIndex=Join-Path $fixtureHome 'session_index.jsonl'
$sessionsDirectory=Join-Path $fixtureHome 'sessions';$lockDirectory=Join-Path $fixtureHome 'thread-writer-locks'
$dated=Join-Path $sessionsDirectory '2026\11\29';[void][IO.Directory]::CreateDirectory($dated);[void][IO.Directory]::CreateDirectory($lockDirectory)
[IO.File]::WriteAllText($sessionIndex,'',[Text.UTF8Encoding]::new($false))
$parent='10000000-0000-0000-0000-000000000001';$child='10000000-0000-0000-0000-000000000002';$neighbor='10000000-0000-0000-0000-000000000003'
$parentPath=Join-Path $dated ('rollout-2026-11-29T10-00-00-'+$parent+'.jsonl')
$childPath=Join-Path $dated ('rollout-2026-11-29T10-00-01-'+$child+'.jsonl')
$neighborPath=Join-Path $dated ('rollout-2026-11-29T10-00-02-'+$neighbor+'.jsonl')
$parentHeader=@{type='session_meta';payload=@{id=$parent;source='vscode'}}|ConvertTo-Json -Compress -Depth 8
$childHeader=@{type='session_meta';payload=@{id=$child;parent_thread_id=$parent;agent_nickname='Example';agent_path='/root/example';source=@{subagent=@{thread_spawn=@{parent_thread_id=$parent;agent_nickname='Example';agent_path='/root/example'}}}}}|ConvertTo-Json -Compress -Depth 8
$neighborHeader=@{type='session_meta';payload=@{id=$neighbor;source='vscode'}}|ConvertTo-Json -Compress -Depth 8
[IO.File]::WriteAllText($parentPath,($parentHeader+"`n"),[Text.UTF8Encoding]::new($false))
[IO.File]::WriteAllText($childPath,($childHeader+"`n"),[Text.UTF8Encoding]::new($false))
[IO.File]::WriteAllText($neighborPath,($neighborHeader+"`n"),[Text.UTF8Encoding]::new($false))
$old=[DateTime]::UtcNow.AddMinutes(-5)
Write-SyntheticEvent $parentPath 'task_started' 'old-turn' $old
# Reproduce an indexed parent with no lock whose start is over five MiB from
# its terminal, as in a long completed chat. Each padding record is below the
# reader's per-record bound and contains no private text.
$paddingLine='{"type":"synthetic_padding","payload":"'+('x'*131000)+'"}' + "`n"
[IO.File]::AppendAllText($parentPath,($paddingLine*41),[Text.UTF8Encoding]::new($false))
Write-SyntheticEvent $parentPath 'task_complete' 'old-turn' $old.AddSeconds(1)
[IO.File]::AppendAllText($parentPath,(' ' * 1864)+"`n",[Text.UTF8Encoding]::new($false))
Write-SyntheticEvent $childPath 'task_started' 'child-turn' $old
Write-SyntheticEvent $childPath 'task_complete' 'child-turn' $old.AddSeconds(1)
Write-SyntheticEvent $neighborPath 'task_started' 'neighbor-turn' $old
$parentIdentity=[AITaskMonitor.CodexObservation.CodexRecentEventObserver]::CaptureHeaderIdentity($parentPath,$parent)
$childIdentity=[AITaskMonitor.CodexObservation.CodexRecentEventObserver]::CaptureHeaderIdentity($childPath,$child)
$neighborIdentity=[AITaskMonitor.CodexObservation.CodexRecentEventObserver]::CaptureHeaderIdentity($neighborPath,$neighbor)
Require ([bool]$parentIdentity -and [bool]$childIdentity -and [bool]$neighborIdentity) 'Synthetic file identities could not be established.'
$script:fixturePaths=@{};$script:fixturePaths[$parent]=$parentPath;$script:fixturePaths[$child]=$childPath;$script:fixturePaths[$neighbor]=$neighborPath
$script:fixtureIdentities=@{};$script:fixtureIdentities[$parent]=$parentIdentity;$script:fixtureIdentities[$child]=$childIdentity;$script:fixtureIdentities[$neighbor]=$neighborIdentity
$script:fixtureIdentityPending=@{}
$script:fixtureSessions=@([PSCustomObject]@{id=$parent;thread_name='Synthetic parent';updated_at='old'},[PSCustomObject]@{id=$child;thread_name='Synthetic child';updated_at='old'},[PSCustomObject]@{id=$neighbor;thread_name='Synthetic neighbor';updated_at='old'})
$script:fixtureReferences=@{};$script:fixtureReferences[$parent]=[PSCustomObject]@{IsRoot=$true;IdentityToken=$parentIdentity}
$script:fixtureReferences[$child]=[PSCustomObject]@{ParentThreadId=$parent;AgentNickname='Example';IdentityToken=$childIdentity;EdgeStatus='open'}
$script:fixtureReferences[$neighbor]=[PSCustomObject]@{IsRoot=$true;IdentityToken=$neighborIdentity}
$script:codexRolloutReader=[PSCustomObject]@{}
$script:codexRolloutReader|Add-Member ScriptMethod Snapshot {param($syntheticHome,$ids,$revisions)
 $checked=@{};foreach($id in $ids){$checked[$id]=[Diagnostics.Stopwatch]::GetTimestamp()}
 return [PSCustomObject]@{Paths=$script:fixturePaths;ParentReferences=$script:fixtureReferences;CheckedTicks=$checked}
}
$script:codexRolloutReader|Add-Member ScriptMethod RefreshSoon {param($id)}
$script:codexRecentEventObserver=[PSCustomObject]@{}
$script:codexRecentEventObserver|Add-Member ScriptMethod Snapshot {param($id,$path)
 $ready=-not $script:fixtureIdentityPending.ContainsKey($id)
 return [PSCustomObject]@{BaselineReady=$ready;IdentityToken=$(if($ready){$script:fixtureIdentities[$id]}else{''});HasEvent=$false}
}
$script:fixturePrefixObserver=[AITaskMonitor.CodexObservation.CodexRecentEventObserver]::new($sessionsDirectory)
$script:codexRecentEventObserver|Add-Member ScriptMethod LifecyclePrefix {param($id,$path,$identity,$prefixLength,$expectedLength,$expectedTicks,$allowGrowth)
 return $script:fixturePrefixObserver.LifecyclePrefix($id,$path,$identity,$prefixLength,$expectedLength,$expectedTicks,$allowGrowth)
}
$script:fixtureLongProofEnabled=$false;$script:fixtureDeepParent='';$script:fixtureLongProofRequests=0;$script:fixtureRealLongRequests=0
$script:codexRecentEventObserver|Add-Member ScriptMethod LongLifecycle {param($id,$path,$identity)
 if($script:fixtureLongProofEnabled -and $id -ceq $script:fixtureDeepParent){$script:fixtureLongProofRequests++}
 else{$script:fixtureRealLongRequests++}
 return $script:fixturePrefixObserver.LongLifecycle($id,$path,$identity)
}
$script:codexRecentEventObserver|Add-Member ScriptMethod AdvanceLongSnapshot {param($id,$path,$identity,$proof)
 return $script:fixturePrefixObserver.AdvanceLongSnapshot($id,$path,$identity,$proof)
}
$script:codexRootEvidenceReader=[PSCustomObject]@{}
$script:codexRootEvidenceReader|Add-Member ScriptMethod Snapshot {param($id,$path,$identity) return [PSCustomObject]@{Complete=$true;RootsAgree=$true}}
$script:sessionDiscovery=@{Gate=[object]::new();Files=@{};DatedMisses=@{};RolloutMisses=@{};IndexVersions=@{};RetrySeconds=5;HotUntilTicks=0}
$script:sessionDates=@{};$script:unindexedPaths=@{};$script:lifecycleState=@{};$script:planCache=@{};$script:planConfirmations=@{};$script:observedCodex=@{}
$script:codexRolloutPaths=@{};$script:codexObservedStarts=@{};$script:codexTerminalChecks=@{};$script:codexRolloutSnapshot=$null
$script:lastClaudeTasks=@();$script:lastCodexTasks=@();$script:resolvedLanguage='en';$script:codexCloudModulesAvailable=$false;$script:externalProviderModulesAvailable=$false
$ClaudeEventFile='';$script:monitorStartedUtc=[DateTime]::UtcNow
$lock=[IO.File]::Open((Join-Path $lockDirectory ($child+'.lock')),[IO.FileMode]::CreateNew,[IO.FileAccess]::ReadWrite,[IO.FileShare]::None)
$neighborLock=[IO.File]::Open((Join-Path $lockDirectory ($neighbor+'.lock')),[IO.FileMode]::CreateNew,[IO.FileAccess]::ReadWrite,[IO.FileShare]::None)
try{
 # The previous parent turn ended before this monitor existed. The open child
 # remains available, but cannot make that completed parent active again.
 $cold=$null;$settled=$false
 for($i=0;$i -lt 25;$i++){
  $cold=Source-Snapshot
  if(@($cold.Unavailable) -contains 'Codex'){throw 'Synthetic Codex source became unavailable.'}
  if(@($cold.Tasks|Where-Object {[string]$_.Id -in @($parent,$child)}).Count -eq 0 -and
     @($cold.Tasks|Where-Object {[string]$_.Id -ceq $neighbor -and $_.Active}).Count -eq 1 -and
     $script:codexTerminated.ContainsKey($parent)){$settled=$true;break}
  Start-Sleep -Milliseconds 80
 }
 $coldFailure=if(-not $settled){'A completed parent reappeared from its old open assistant after a cold start.'}else{''}
 if($settled){Require (@($cold.DiagnosticTasks|Where-Object {[string]$_.Id -in @($parent,$child)}).Count -eq 0) 'Diagnostics retained an assistant hidden by a completed parent.'}

 # An even longer referenced root needs the existing background observer once
 # its start is beyond the synchronous eight-MiB history window.
 $deepParent='10000000-0000-0000-0000-000000000004';$deepChild='10000000-0000-0000-0000-000000000005'
 $deepPath=Join-Path $dated ('rollout-2026-11-29T10-00-04-'+$deepParent+'.jsonl')
 $deepChildPath=Join-Path $dated ('rollout-2026-11-29T10-00-05-'+$deepChild+'.jsonl')
 $deepHeader=@{type='session_meta';payload=@{id=$deepParent;source='vscode'}}|ConvertTo-Json -Compress -Depth 8
 $deepChildHeader=@{type='session_meta';payload=@{id=$deepChild;parent_thread_id=$deepParent;agent_nickname='Deep';agent_path='/root/deep';source=@{subagent=@{thread_spawn=@{parent_thread_id=$deepParent;agent_nickname='Deep';agent_path='/root/deep'}}}}}|ConvertTo-Json -Compress -Depth 8
 [IO.File]::WriteAllText($deepPath,($deepHeader+"`n"),[Text.UTF8Encoding]::new($false))
 [IO.File]::WriteAllText($deepChildPath,($deepChildHeader+"`n"),[Text.UTF8Encoding]::new($false))
 Write-SyntheticEvent $deepPath 'task_started' 'deep-turn' $old
 [IO.File]::AppendAllText($deepPath,($paddingLine*70),[Text.UTF8Encoding]::new($false))
 Write-SyntheticEvent $deepPath 'task_complete' 'deep-turn' $old.AddSeconds(1)
 Write-SyntheticEvent $deepChildPath 'task_started' 'deep-child-turn' $old
 Write-SyntheticEvent $deepChildPath 'task_complete' 'deep-child-turn' $old.AddSeconds(1)
 [IO.File]::SetLastWriteTimeUtc($deepPath,$old.AddSeconds(1))
 [IO.File]::SetLastWriteTimeUtc($deepChildPath,$old.AddSeconds(1))
 $deepIdentity=[AITaskMonitor.CodexObservation.CodexRecentEventObserver]::CaptureHeaderIdentity($deepPath,$deepParent)
 $deepChildIdentity=[AITaskMonitor.CodexObservation.CodexRecentEventObserver]::CaptureHeaderIdentity($deepChildPath,$deepChild)
 Require ([bool]$deepIdentity -and [bool]$deepChildIdentity -and ([IO.FileInfo]::new($deepPath).Length -gt 8388608)) 'The synthetic long parent was not prepared.'
 $script:fixturePaths[$deepParent]=$deepPath;$script:fixturePaths[$deepChild]=$deepChildPath
 $script:fixtureIdentities[$deepParent]=$deepIdentity;$script:fixtureIdentities[$deepChild]=$deepChildIdentity
 $script:fixtureReferences[$deepParent]=[PSCustomObject]@{IsRoot=$true;IdentityToken=$deepIdentity}
 $script:fixtureReferences[$deepChild]=[PSCustomObject]@{ParentThreadId=$deepParent;AgentNickname='Deep';IdentityToken=$deepChildIdentity;EdgeStatus='open'}
 $script:fixtureSessions+=@([PSCustomObject]@{id=$deepParent;thread_name='Synthetic deep parent';updated_at='old'},[PSCustomObject]@{id=$deepChild;thread_name='Synthetic deep child';updated_at='old'})
 $script:fixtureDeepParent=$deepParent;$script:fixtureLongProofEnabled=$true;$deepSettled=$false
 $deepWatch=[Diagnostics.Stopwatch]::StartNew()
 do{
  $deep=Source-Snapshot
  if(@($deep.Tasks|Where-Object {[string]$_.Id -in @($deepParent,$deepChild)}).Count -eq 0 -and
     @($deep.Tasks|Where-Object {[string]$_.Id -ceq $neighbor -and $_.Active}).Count -eq 1 -and
     $script:codexTerminated.ContainsKey($deepParent) -and $script:fixtureLongProofRequests -gt 0){$deepSettled=$true;break}
  Start-Sleep -Milliseconds 80
 }while($deepWatch.ElapsedMilliseconds -lt 30000)
 if($deepSettled){
  $deepProof=$script:fixturePrefixObserver.LongLifecycle($deepParent,$deepPath,$deepIdentity)
  Require ([bool]$deepProof.Ready -and [string]$deepProof.IdentityToken -ceq $deepIdentity -and
   [string]$deepProof.Lifecycle -ceq 'task_complete' -and [string]$deepProof.TurnId -ceq 'deep-turn' -and
   [bool]$script:fixturePrefixObserver.AdvanceLongSnapshot($deepParent,$deepPath,$deepIdentity,$deepProof).Ready) 'The completed parent lacked an observer-issued lifecycle proof.'
 }
 if(-not $deepSettled){if($coldFailure){$coldFailure+=' | '};$coldFailure+='A deeply completed parent was not resolved through background lifecycle evidence.'}
 $script:fixtureLongProofEnabled=$false
 $script:fixtureSessions=@($script:fixtureSessions|Where-Object {[string]$_.id -notin @($deepParent,$deepChild)})
 foreach($deepId in @($deepParent,$deepChild)){[void]$script:fixturePaths.Remove($deepId);[void]$script:fixtureIdentities.Remove($deepId);[void]$script:fixtureReferences.Remove($deepId)}

 Write-SyntheticEvent $parentPath 'task_started' 'new-turn' ([DateTime]::UtcNow.AddSeconds(1))
 $new=$null;$found=$false
 for($i=0;$i -lt 25;$i++){
  $new=Source-Snapshot
  $cards=@($new.Tasks|Where-Object {[string]$_.Id -ceq $parent -and [string]$_.StartKey -ceq 'turn:new-turn'})
  if($cards.Count -eq 1 -and @($new.Tasks|Where-Object {[string]$_.Id -ceq $child}).Count -eq 0){$found=$true;break}
  Start-Sleep -Milliseconds 80
 }
 Require $found 'The new parent turn was unavailable for the assistant lifecycle checks.'
 function Wait-SyntheticAgentCount([int]$expected,[string]$failure){
  for($pass=0;$pass -lt 25;$pass++){
   $snapshot=Source-Snapshot
   Require (@($snapshot.Unavailable) -notcontains 'Codex') 'The synthetic source failed during an assistant lifecycle check.'
   $cards=@($snapshot.Tasks|Where-Object {[string]$_.Id -ceq $parent})
   if($cards.Count -eq 1 -and [int](Prop $cards[0] 'RelatedAgentCount' 0) -eq $expected -and
      @($snapshot.Tasks|Where-Object {[string]$_.Id -ceq $child}).Count -eq 0){return $snapshot}
   Start-Sleep -Milliseconds 80
  }
  throw $failure
 }
 function Wait-SyntheticPrefixBaseline([string]$id){
  for($pass=0;$pass -lt 50;$pass++){
   [void](Source-Snapshot)
   if($script:codexObservedStarts.ContainsKey($id) -and [string](Prop $script:codexObservedStarts[$id] 'PrefixDigest' '')){return}
   Start-Sleep -Milliseconds 80
  }
  throw 'A synthetic active assistant did not establish its background prefix baseline.'
 }
 [void](Wait-SyntheticAgentCount 0 'An old completed assistant remained in a new parent turn.')
 # Mirror the reported case: 24 still-open assistant links whose latest
 # turns ended (21 completed, 3 interrupted), then one restarted assistant.
 $bulkIds=New-Object 'Collections.Generic.List[string]'
 for($bulkIndex=0;$bulkIndex -lt 24;$bulkIndex++){
  $bulkId='30000000-0000-0000-0000-{0:D12}' -f $bulkIndex;$bulkIds.Add($bulkId)
  $bulkPath=Join-Path $dated ('rollout-2026-11-29T11-00-00-'+$bulkId+'.jsonl')
  $bulkName='Synthetic'+$bulkIndex
  $bulkHeader=@{type='session_meta';payload=@{id=$bulkId;parent_thread_id=$parent;agent_nickname=$bulkName;agent_path=('/root/'+$bulkName);source=@{subagent=@{thread_spawn=@{parent_thread_id=$parent;agent_nickname=$bulkName;agent_path=('/root/'+$bulkName)}}}}}|ConvertTo-Json -Compress -Depth 8
  [IO.File]::WriteAllText($bulkPath,($bulkHeader+"`n"),[Text.UTF8Encoding]::new($false))
  Write-SyntheticEvent $bulkPath 'task_started' 'bulk-old' $old
  Write-SyntheticEvent $bulkPath $(if($bulkIndex -lt 21){'task_complete'}else{'turn_aborted'}) 'bulk-old' $old.AddSeconds(1)
  [IO.File]::SetLastWriteTimeUtc($bulkPath,$old.AddSeconds(1))
  $bulkIdentity=[AITaskMonitor.CodexObservation.CodexRecentEventObserver]::CaptureHeaderIdentity($bulkPath,$bulkId)
  Require ([bool]$bulkIdentity) 'A synthetic bulk identity could not be captured.'
  $script:fixturePaths[$bulkId]=$bulkPath;$script:fixtureIdentities[$bulkId]=$bulkIdentity
  $script:fixtureReferences[$bulkId]=[PSCustomObject]@{ParentThreadId=$parent;AgentNickname=$bulkName;IdentityToken=$bulkIdentity;EdgeStatus='open'}
  $script:fixtureSessions+=@([PSCustomObject]@{id=$bulkId;thread_name=$bulkName;updated_at='old'})
 }
 $bulkWatch=[Diagnostics.Stopwatch]::StartNew();$bulkSettled=$false
 for($pass=0;$pass -lt 50;$pass++){
  $bulk=Source-Snapshot
  $finishedBulk=@($script:lastCodexTasks|Where-Object {$bulkIds.Contains([string]$_.Id) -and [bool](Prop $_ 'AgentTurnInactive' $false)})
  $bulkParent=@($bulk.Tasks|Where-Object {[string]$_.Id -ceq $parent})
  if($finishedBulk.Count -eq 24 -and $bulkParent.Count -eq 1 -and [int](Prop $bulkParent[0] 'RelatedAgentCount' 0) -eq 0){$bulkSettled=$true;break}
  Start-Sleep -Milliseconds 80
 }
 Require $bulkSettled 'The 24 ended assistants did not settle to a zero working count.'
 Write-SyntheticEvent $script:fixturePaths[$bulkIds[0]] 'task_started' 'bulk-restart' ([DateTime]::UtcNow.AddSeconds(1))
 [void](Wait-SyntheticAgentCount 1 'One restarted assistant was not counted after 24 ended turns.')
 $bulkWatch.Stop();Write-Output ('Synthetic 24-agent lifecycle settled in '+$bulkWatch.ElapsedMilliseconds+' ms.')
 $script:fixtureSessions=@($script:fixtureSessions|Where-Object {-not $bulkIds.Contains([string]$_.id)})
 $script:lastCodexTasks=@($script:lastCodexTasks|Where-Object {-not $bulkIds.Contains([string]$_.Id)})
 foreach($bulkId in $bulkIds){[void]$script:fixturePaths.Remove($bulkId);[void]$script:fixtureIdentities.Remove($bulkId);[void]$script:fixtureReferences.Remove($bulkId)}
 [void](Wait-SyntheticAgentCount 0 'Removing synthetic bulk inputs affected the original group.')
 # A completed indexed child with an open edge and no writer lock may have
 # its matching start beyond the normal two-MiB tail. Exercise the real
 # background long-lifecycle reader rather than a fabricated snapshot.
 $longId='30000000-0000-0000-0000-000000000099'
 $longPath=Join-Path $dated ('rollout-2026-11-29T11-00-00-'+$longId+'.jsonl')
 $longHeader=@{type='session_meta';payload=@{id=$longId;parent_thread_id=$parent;agent_nickname='Long';agent_path='/root/long';source=@{subagent=@{thread_spawn=@{parent_thread_id=$parent;agent_nickname='Long';agent_path='/root/long'}}}}}|ConvertTo-Json -Compress -Depth 8
 [IO.File]::WriteAllText($longPath,($longHeader+"`n"),[Text.UTF8Encoding]::new($false))
 Write-SyntheticEvent $longPath 'task_started' 'long-old' $old
 [IO.File]::AppendAllText($longPath,($paddingLine*24),[Text.UTF8Encoding]::new($false))
 Write-SyntheticEvent $longPath 'task_complete' 'long-old' $old.AddSeconds(1)
 [IO.File]::SetLastWriteTimeUtc($longPath,$old.AddSeconds(1))
 $longIdentity=[AITaskMonitor.CodexObservation.CodexRecentEventObserver]::CaptureHeaderIdentity($longPath,$longId)
 Require ([bool]$longIdentity -and (Get-Item -LiteralPath $longPath).Length -gt 2097152) 'The long synthetic child was not constructed.'
 $script:fixturePaths[$longId]=$longPath;$script:fixtureIdentities[$longId]=$longIdentity
 $script:fixtureReferences[$longId]=[PSCustomObject]@{ParentThreadId=$parent;AgentNickname='Long';IdentityToken=$longIdentity;EdgeStatus='open'}
 $script:fixtureSessions+=@([PSCustomObject]@{id=$longId;thread_name='Long';updated_at='old'})
 $longRequestsBefore=$script:fixtureRealLongRequests;$longSettled=$false
 for($pass=0;$pass -lt 100;$pass++){
  $longSnapshot=Source-Snapshot
  $longEnded=@($script:lastCodexTasks|Where-Object {$_.Id -ceq $longId -and [bool](Prop $_ 'AgentTurnInactive' $false)})
  if($longEnded.Count -eq 1 -and $script:fixtureRealLongRequests -gt $longRequestsBefore){$longSettled=$true;break}
  Start-Sleep -Milliseconds 80
 }
 Require $longSettled 'The real long-lifecycle reader did not confirm a completed indexed child without a lock.'
 $script:fixtureSessions=@($script:fixtureSessions|Where-Object {$_.id -cne $longId});$script:lastCodexTasks=@($script:lastCodexTasks|Where-Object {$_.Id -cne $longId})
 [void]$script:fixturePaths.Remove($longId);[void]$script:fixtureIdentities.Remove($longId);[void]$script:fixtureReferences.Remove($longId)
 Write-SyntheticEvent $childPath 'task_started' 'assistant-a' ([DateTime]::UtcNow.AddSeconds(1))
 [void](Wait-SyntheticAgentCount 1 'A newly started assistant was not counted.')
 $foreign=@{timestamp=[DateTime]::UtcNow.AddSeconds(1).ToString('o');type='event_msg';payload=@{type='task_complete';thread_id='foreign-thread';turn_id='assistant-a'}}|ConvertTo-Json -Compress
 [IO.File]::AppendAllText($childPath,($foreign+"`n"),[Text.UTF8Encoding]::new($false))
 [void](Wait-SyntheticAgentCount 1 'A foreign terminal hid the previously working assistant.')
 Write-SyntheticEvent $childPath 'task_started' 'assistant-a2' ([DateTime]::UtcNow.AddSeconds(1))
 [void](Wait-SyntheticAgentCount 1 'A fresh start did not recover after a foreign boundary.')
 # An ending for an earlier turn cannot end the currently observed turn.
 Write-SyntheticEvent $childPath 'task_complete' 'child-turn' ([DateTime]::UtcNow.AddSeconds(2))
 [void](Wait-SyntheticAgentCount 1 'A stale terminal hid the newer assistant turn.')
 # An ending without a turn ID is ambiguous; the last verified active count
 # is retained until a later trustworthy boundary is available.
 Write-SyntheticEvent $childPath 'task_complete' '' ([DateTime]::UtcNow.AddSeconds(3))
 [void](Wait-SyntheticAgentCount 1 'An ambiguous terminal hid the previously working assistant.')
 Write-SyntheticEvent $childPath 'task_started' 'assistant-b' ([DateTime]::UtcNow.AddSeconds(4))
 [void](Wait-SyntheticAgentCount 1 'A fresh start did not recover after an ambiguous terminal.')
 Wait-SyntheticPrefixBaseline $child
 Write-SyntheticEvent $childPath 'task_complete' 'assistant-b' ([DateTime]::UtcNow.AddSeconds(5))
 $pendingTerminal=Source-Snapshot
 $pendingCards=@($pendingTerminal.Tasks|Where-Object {[string]$_.Id -ceq $parent})
 Require ($pendingCards.Count -eq 1 -and [int](Prop $pendingCards[0] 'RelatedAgentCount' 0) -eq 1) 'An ending changed the count before the later source lookup.'
 Write-SyntheticEvent $childPath 'task_started' 'assistant-b2' ([DateTime]::UtcNow.AddSeconds(5))
 [void](Wait-SyntheticAgentCount 1 'A terminal that raced with a newer start hid the assistant.')
 Wait-SyntheticPrefixBaseline $child
 Write-SyntheticEvent $childPath 'task_complete' 'assistant-b2' ([DateTime]::UtcNow.AddSeconds(5))
 [void](Wait-SyntheticAgentCount 0 'A matching verified terminal did not remove the assistant.')
 [IO.File]::AppendAllText($childPath,($paddingLine*16),[Text.UTF8Encoding]::new($false))
 Write-SyntheticEvent $childPath 'task_started' 'assistant-c' ([DateTime]::UtcNow.AddSeconds(6))
 [void](Wait-SyntheticAgentCount 1 'A completed assistant was not counted when restarted.')
 Wait-SyntheticPrefixBaseline $child
 # Both the old turn's end and an entire newer turn occur between two polls.
 # Delay the verification worker to append once before its first block, then
 # append between polls while the retried worker is advancing.
 $script:fixturePrefixObserver.Dispose();$terminalGate=[Threading.ManualResetEvent]::new($false)
 $script:fixturePrefixObserver=[AITaskMonitor.CodexObservation.CodexRecentEventObserver]::new($sessionsDirectory,$terminalGate)
 try{
  Write-SyntheticEvent $childPath 'task_complete' 'assistant-c' ([DateTime]::UtcNow.AddSeconds(7))
  Write-SyntheticEvent $childPath 'task_started' 'assistant-d' ([DateTime]::UtcNow.AddSeconds(8))
  Write-SyntheticEvent $childPath 'task_complete' 'assistant-d' ([DateTime]::UtcNow.AddSeconds(9))
  [void](Wait-SyntheticAgentCount 1 'A skipped terminal was accepted before its prefix was verified.')
  $terminalStart=$script:codexObservedStarts[$child]
  $firstTerminalLength=[long]$terminalStart.TerminalVersionLength;$firstTerminalStamp=[long]$terminalStart.TerminalVersionStamp
  Write-SyntheticEvent $childPath 'token_count' '' ([DateTime]::UtcNow.AddSeconds(10))
  [void](Source-Snapshot);[void]$terminalGate.Set();$invalidTerminal=$false
  for($pass=0;$pass -lt 80;$pass++){
   $proof=$script:fixturePrefixObserver.LifecyclePrefix($child,$childPath,$childIdentity,[long]$terminalStart.PrefixLength,$firstTerminalLength,$firstTerminalStamp,$true)
   if($proof.Invalid){$invalidTerminal=$true;break};Start-Sleep -Milliseconds 25
  }
  Require $invalidTerminal 'Growth before the first terminal-proof block was incorrectly accepted.'
  [void](Source-Snapshot);$terminalStart=$script:codexObservedStarts[$child]
  Require ([long]$terminalStart.TerminalVersionLength -gt $firstTerminalLength) 'The invalid terminal proof was not retried.'
  $terminalProgress=$false
  for($pass=0;$pass -lt 80;$pass++){
   $proof=$script:fixturePrefixObserver.LifecyclePrefix($child,$childPath,$childIdentity,[long]$terminalStart.PrefixLength,
    [long]$terminalStart.TerminalVersionLength,[long]$terminalStart.TerminalVersionStamp,$true)
   if($proof.BytesScanned -gt 0 -or $proof.Ready){$terminalProgress=$true;break};Start-Sleep -Milliseconds 10
  }
  Require $terminalProgress 'The retried terminal proof did not advance.'
  for($pass=0;$pass -lt 8;$pass++){
   Write-SyntheticEvent $childPath 'token_count' '' ([DateTime]::UtcNow.AddSeconds(11+$pass))
   [void](Source-Snapshot);Start-Sleep -Milliseconds 20
  }
  [void](Wait-SyntheticAgentCount 0 'Two completed turns between polls left an assistant in the count.')
 }finally{[void]$terminalGate.Set();$script:fixturePrefixObserver.Dispose();$terminalGate.Dispose();$script:fixturePrefixObserver=[AITaskMonitor.CodexObservation.CodexRecentEventObserver]::new($sessionsDirectory)}
 Write-SyntheticEvent $childPath 'task_started' 'assistant-e' ([DateTime]::UtcNow.AddSeconds(10))
 [void](Wait-SyntheticAgentCount 1 'A new turn after two completed turns was not counted.')
 Wait-SyntheticPrefixBaseline $child
 Write-SyntheticEvent $childPath 'turn_aborted' 'assistant-e' ([DateTime]::UtcNow.AddSeconds(11))
 [void](Wait-SyntheticAgentCount 0 'A matching verified interruption did not remove the assistant.')
 $paddingOffset=([IO.FileInfo]::new($childPath)).Length+500
 [IO.File]::AppendAllText($childPath,('{"type":"synthetic_padding","value":"'+('x'*2048)+'"}'+"`n"),[Text.UTF8Encoding]::new($false))
 Write-SyntheticEvent $childPath 'task_started' 'assistant-f' ([DateTime]::UtcNow.AddSeconds(12))
 [void](Wait-SyntheticAgentCount 1 'An assistant did not return after interruption.')
 Wait-SyntheticPrefixBaseline $child
 # Rewrite only the middle of the already observed file, retaining its file
 # identity, header, length, timestamp and end anchor. The old prefix cannot
 # prove a later terminal even when both complete turns are now in the tail.
 $beforeRewrite=[IO.File]::ReadAllBytes($childPath);$beforeStamp=[IO.File]::GetLastWriteTimeUtc($childPath)
 $beforeIdentity=[AITaskMonitor.CodexObservation.CodexRecentEventObserver]::CaptureHeaderIdentity($childPath,$child)
 $middle=[IO.File]::Open($childPath,[IO.FileMode]::Open,[IO.FileAccess]::ReadWrite,([IO.FileShare]::ReadWrite -bor [IO.FileShare]::Delete))
 try{$middle.Position=$paddingOffset;$middle.WriteByte([byte][char]'y');$middle.Flush()}finally{$middle.Dispose()}
 [IO.File]::SetLastWriteTimeUtc($childPath,$beforeStamp);$afterRewrite=[IO.File]::ReadAllBytes($childPath)
 Require ($beforeRewrite.Length -eq $afterRewrite.Length -and [IO.File]::GetLastWriteTimeUtc($childPath).Ticks -eq $beforeStamp.Ticks -and
  [AITaskMonitor.CodexObservation.CodexRecentEventObserver]::CaptureHeaderIdentity($childPath,$child) -ceq $beforeIdentity -and
  [Convert]::ToBase64String($beforeRewrite,$beforeRewrite.Length-256,256) -ceq [Convert]::ToBase64String($afterRewrite,$afterRewrite.Length-256,256) -and
  $beforeRewrite[$paddingOffset] -ne $afterRewrite[$paddingOffset]) 'The synthetic middle rewrite did not preserve its required identity and anchors.'
 Write-SyntheticEvent $childPath 'task_complete' 'assistant-f' ([DateTime]::UtcNow.AddSeconds(13))
 Write-SyntheticEvent $childPath 'task_started' 'assistant-g' ([DateTime]::UtcNow.AddSeconds(14))
 Write-SyntheticEvent $childPath 'task_complete' 'assistant-g' ([DateTime]::UtcNow.AddSeconds(15))
 for($pass=0;$pass -lt 20;$pass++){
  $rewritten=Source-Snapshot;$rewrittenParent=@($rewritten.Tasks|Where-Object {$_.Id -ceq $parent})
  Require ($rewrittenParent.Count -eq 1 -and [int](Prop $rewrittenParent[0] 'RelatedAgentCount' 0) -eq 1) 'A rewritten old prefix proved a later terminal.'
  Start-Sleep -Milliseconds 50
 }
 Require ((Thread-State $child).StartKey -ceq 'turn:assistant-g' -and
  $script:codexObservedStarts[$child].StartKey -ceq 'turn:assistant-f') 'The rewritten history was not tested against the observed old start.'
 Write-SyntheticEvent $childPath 'task_started' 'assistant-h' ([DateTime]::UtcNow.AddSeconds(16))
 [void](Wait-SyntheticAgentCount 1 'A fresh start after rewritten history was not counted.')
 Write-SyntheticEvent $childPath 'task_complete' 'assistant-h' ([DateTime]::UtcNow.AddSeconds(17))
 [void](Wait-SyntheticAgentCount 0 'A matching same-turn terminal after rewritten history was not accepted.')
 # The bounded prefix worker must recover if the file grows before its first
 # block, and keep advancing during later appends instead of restarting on
 # every poll. All records below are synthetic fixture data.
 [IO.File]::AppendAllText($childPath,($paddingLine*24),[Text.UTF8Encoding]::new($false))
 $script:fixturePrefixObserver.Dispose();$prefixGate=[Threading.ManualResetEvent]::new($false)
 $script:fixturePrefixObserver=[AITaskMonitor.CodexObservation.CodexRecentEventObserver]::new($sessionsDirectory,$prefixGate)
 try{
  Write-SyntheticEvent $childPath 'task_started' 'assistant-i' ([DateTime]::UtcNow.AddSeconds(18))
  [void](Wait-SyntheticAgentCount 1 'A fresh start after a verified terminal was not counted.')
  $initialPrefix=$script:codexObservedStarts[$child]
  Write-SyntheticEvent $childPath 'token_count' '' ([DateTime]::UtcNow.AddSeconds(19))
  [void](Source-Snapshot)
  [void]$prefixGate.Set();$invalidFirst=$false
  for($pass=0;$pass -lt 80;$pass++){
   $proof=$script:fixturePrefixObserver.LifecyclePrefix($child,$childPath,$childIdentity,[long]$initialPrefix.PrefixLength,
    [long]$initialPrefix.PrefixVersionLength,[long]$initialPrefix.PrefixVersionStamp,$true)
   if($proof.Invalid){$invalidFirst=$true;break};Start-Sleep -Milliseconds 25
  }
  Require $invalidFirst 'Growth before the first proof block was incorrectly accepted.'
  [void](Source-Snapshot)
  $rebased=$script:codexObservedStarts[$child];$progressed=$false
  Require ([long]$rebased.PrefixVersionLength -gt [long]$initialPrefix.PrefixVersionLength) 'An explicitly observed live start did not retry the invalid baseline.'
  for($pass=0;$pass -lt 80;$pass++){
   $proof=$script:fixturePrefixObserver.LifecyclePrefix($child,$childPath,$childIdentity,[long]$rebased.PrefixLength,
    [long]$rebased.PrefixVersionLength,[long]$rebased.PrefixVersionStamp,$true)
   if($proof.BytesScanned -gt 0 -or $proof.Ready){$progressed=$true;break};Start-Sleep -Milliseconds 10
  }
  Require $progressed 'The retried prefix worker did not advance.'
  for($pass=0;$pass -lt 8;$pass++){
   Write-SyntheticEvent $childPath 'token_count' '' ([DateTime]::UtcNow.AddSeconds(20+$pass))
   [void](Source-Snapshot);Start-Sleep -Milliseconds 20
  }
  Wait-SyntheticPrefixBaseline $child
  Require ([long]$script:codexObservedStarts[$child].PrefixVersionLength -eq [long]$rebased.PrefixVersionLength) 'Repeated appends reset an advancing prefix proof.'
 }finally{[void]$prefixGate.Set();$script:fixturePrefixObserver.Dispose();$prefixGate.Dispose();$script:fixturePrefixObserver=[AITaskMonitor.CodexObservation.CodexRecentEventObserver]::new($sessionsDirectory)}
 Write-SyntheticEvent $childPath 'task_complete' 'assistant-i' ([DateTime]::UtcNow.AddSeconds(30))
 [void](Wait-SyntheticAgentCount 0 'A same-turn terminal after a growing baseline was not accepted.')
 # While an initial proof is blocked, erase the actual start in-place and
 # append without replacing the header or file identity. A seeded cached start
 # must not authorize a new baseline for the rewritten file.
 [IO.File]::AppendAllText($childPath,($paddingLine*17),[Text.UTF8Encoding]::new($false))
 $script:fixturePrefixObserver.Dispose();$seedGate=[Threading.ManualResetEvent]::new($false)
 $script:fixturePrefixObserver=[AITaskMonitor.CodexObservation.CodexRecentEventObserver]::new($sessionsDirectory,$seedGate)
 try{
  Write-SyntheticEvent $childPath 'task_started' 'assistant-j' ([DateTime]::UtcNow.AddSeconds(31))
  [void](Wait-SyntheticAgentCount 1 'The seeded-start fixture did not become active.')
  $seedStart=$script:codexObservedStarts[$child];$seedBytes=[IO.File]::ReadAllBytes($childPath)
  $seedText=[Text.Encoding]::UTF8.GetString($seedBytes);$location=$seedText.LastIndexOf('task_started',[StringComparison]::Ordinal)
  $lineStart=if($location -ge 0){$seedText.LastIndexOf("`n",$location)}else{-1}
  $lineEnd=if($location -ge 0){$seedText.IndexOf("`n",$location)}else{-1}
  Require ($location -ge 0 -and $lineEnd -gt $location -and $seedText.Substring($lineStart+1,$lineEnd-$lineStart-1).Contains('assistant-j')) 'The synthetic start was not located.'
  $byteOffset=[Text.Encoding]::UTF8.GetByteCount($seedText.Substring(0,$location));$seedStamp=[IO.File]::GetLastWriteTimeUtc($childPath)
  $seedFile=[IO.File]::Open($childPath,[IO.FileMode]::Open,[IO.FileAccess]::ReadWrite,([IO.FileShare]::ReadWrite -bor [IO.FileShare]::Delete))
  try{$seedFile.Position=$byteOffset;$change=[Text.Encoding]::UTF8.GetBytes('token_count_');$seedFile.Write($change,0,$change.Length);$seedFile.Flush()}finally{$seedFile.Dispose()}
  [IO.File]::SetLastWriteTimeUtc($childPath,$seedStamp)
  Require ([AITaskMonitor.CodexObservation.CodexRecentEventObserver]::CaptureHeaderIdentity($childPath,$child) -ceq $childIdentity) 'The seeded rewrite changed file identity.'
  Write-SyntheticEvent $childPath 'token_count' '' ([DateTime]::UtcNow.AddSeconds(32))
  [void]$seedGate.Set();$invalidSeed=$false
  for($pass=0;$pass -lt 80;$pass++){
   $proof=$script:fixturePrefixObserver.LifecyclePrefix($child,$childPath,$childIdentity,[long]$seedStart.PrefixLength,
    [long]$seedStart.PrefixVersionLength,[long]$seedStart.PrefixVersionStamp,$true)
   if($proof.Invalid){$invalidSeed=$true;break};Start-Sleep -Milliseconds 25
  }
  Require $invalidSeed 'A rewrite before the first proof block was accepted.'
  [void](Source-Snapshot);$seedState=Thread-State $child
  Require (-not [bool]$seedState.StartObservedInTail -and $seedState.StartKey -ceq 'turn:assistant-j' -and
   -not [string]$script:codexObservedStarts[$child].PrefixDigest -and
   [long]$script:codexObservedStarts[$child].PrefixVersionLength -eq [long]$seedStart.PrefixVersionLength) 'A stale seeded start authorized a new prefix baseline.'
  Write-SyntheticEvent $childPath 'task_complete' 'assistant-j' ([DateTime]::UtcNow.AddSeconds(33))
  Write-SyntheticEvent $childPath 'task_started' 'assistant-k' ([DateTime]::UtcNow.AddSeconds(34))
  Write-SyntheticEvent $childPath 'task_complete' 'assistant-k' ([DateTime]::UtcNow.AddSeconds(35))
  for($pass=0;$pass -lt 10;$pass++){
   $seedSnapshot=Source-Snapshot;$seedParent=@($seedSnapshot.Tasks|Where-Object {$_.Id -ceq $parent})
   Require ($seedParent.Count -eq 1 -and [int](Prop $seedParent[0] 'RelatedAgentCount' 0) -eq 1) 'A stale seeded start confirmed a later terminal.'
   Start-Sleep -Milliseconds 50
  }
 }finally{[void]$seedGate.Set();$script:fixturePrefixObserver.Dispose();$seedGate.Dispose();$script:fixturePrefixObserver=[AITaskMonitor.CodexObservation.CodexRecentEventObserver]::new($sessionsDirectory)}
 Write-SyntheticEvent $childPath 'task_started' 'assistant-l' ([DateTime]::UtcNow.AddSeconds(36))
 [void](Wait-SyntheticAgentCount 1 'A freshly observed start after an invalid baseline was not counted.')
 # Replace the assistant rollout with a different file at the same path,
 # length and timestamp; old activity must not transfer across identities.
 $oldChild=Get-Item -LiteralPath $childPath
 $childLength=[int]$oldChild.Length;$childStamp=$oldChild.LastWriteTimeUtc
 $replacementChildEvent=@{timestamp=[DateTime]::UtcNow.AddSeconds(13).ToString('o');type='event_msg';payload=@{type='task_started';turn_id='replacement-child-turn'}}|ConvertTo-Json -Compress
 $replacementChildHeader=[Text.UTF8Encoding]::new($false).GetBytes($childHeader+"`n")
 $replacementChildTail=[Text.UTF8Encoding]::new($false).GetBytes("`n"+$replacementChildEvent+"`n")
 Require (($replacementChildHeader.Length+$replacementChildTail.Length) -le $childLength) 'The synthetic child replacement cannot preserve its length.'
 $replacementChildBytes=[Text.Encoding]::UTF8.GetBytes((' '*$childLength));[Array]::Copy($replacementChildHeader,$replacementChildBytes,$replacementChildHeader.Length)
 [Array]::Copy($replacementChildTail,0,$replacementChildBytes,$childLength-$replacementChildTail.Length,$replacementChildTail.Length)
 $replacementChildPath=Join-Path $dated 'synthetic-child-replacement.tmp';$savedChildPath=Join-Path $dated 'synthetic-child-original.tmp'
 Require ([string]::Equals([IO.Directory]::GetParent([IO.Path]::GetFullPath($replacementChildPath)).FullName,$dated,[StringComparison]::OrdinalIgnoreCase) -and
          [string]::Equals([IO.Directory]::GetParent([IO.Path]::GetFullPath($savedChildPath)).FullName,$dated,[StringComparison]::OrdinalIgnoreCase) -and
          -not [IO.File]::Exists($replacementChildPath) -and -not [IO.File]::Exists($savedChildPath)) 'Unsafe synthetic child replacement paths.'
 [IO.File]::WriteAllBytes($replacementChildPath,$replacementChildBytes);[IO.File]::SetLastWriteTimeUtc($replacementChildPath,$childStamp)
 [IO.File]::Move($childPath,$savedChildPath);[IO.File]::Move($replacementChildPath,$childPath)
 $newChild=Get-Item -LiteralPath $childPath
 $newChildIdentity=[AITaskMonitor.CodexObservation.CodexRecentEventObserver]::CaptureHeaderIdentity($childPath,$child)
 Require ([long]$newChild.Length -eq $childLength -and $newChild.LastWriteTimeUtc.Ticks -eq $childStamp.Ticks -and
          $newChildIdentity -and $newChildIdentity -cne $childIdentity) 'The synthetic child replacement did not change only the identity.'
 $script:fixtureIdentityPending[$child]=$true
 $pendingChild=Source-Snapshot
 Require (@($pendingChild.Tasks|Where-Object {[string]$_.Id -ceq $parent}).Count -eq 1 -and
          @($pendingChild.Tasks|Where-Object {[string]$_.Id -ceq $child}).Count -eq 0) 'An identity-pending assistant became a separate task.'
 [void]$script:fixtureIdentityPending.Remove($child)
 $script:fixtureIdentities[$child]=$newChildIdentity;$script:fixtureReferences[$child].IdentityToken=$newChildIdentity
 [void](Wait-SyntheticAgentCount 1 'A verified replacement assistant did not recover its new active turn.')
 # Replace the file while preserving its path, byte length and timestamp.
 # The new file starts another turn, so the old cached start is not evidence.
 $oldFile=Get-Item -LiteralPath $parentPath
 $oldLength=[int]$oldFile.Length;$oldStamp=$oldFile.LastWriteTimeUtc
 $replacementEvent=@{timestamp=[DateTime]::UtcNow.AddSeconds(2).ToString('o');type='event_msg';payload=@{type='task_started';turn_id='replacement-turn'}}|ConvertTo-Json -Compress
 $replacementHeader=[Text.UTF8Encoding]::new($false).GetBytes($parentHeader+"`n")
 $replacementBytes=[Text.UTF8Encoding]::new($false).GetBytes("`n"+$replacementEvent+"`n")
 Require (($replacementHeader.Length+$replacementBytes.Length) -le $oldLength) 'The synthetic replacement cannot preserve the file length.'
 $padded=[byte[]]::new($oldLength);[Array]::Copy($replacementHeader,$padded,$replacementHeader.Length)
 $spaceBlock=[Text.Encoding]::ASCII.GetBytes((' '*65536));$end=$oldLength-$replacementBytes.Length
 for($index=$replacementHeader.Length;$index -lt $end;){$count=[Math]::Min($spaceBlock.Length,$end-$index);[Array]::Copy($spaceBlock,0,$padded,$index,$count);$index+=$count}
 [Array]::Copy($replacementBytes,0,$padded,$end,$replacementBytes.Length)
 $replacementPath=Join-Path $dated 'synthetic-replacement.tmp';$savedPath=Join-Path $dated 'synthetic-original.tmp'
 Require (-not [IO.File]::Exists($replacementPath) -and -not [IO.File]::Exists($savedPath)) 'A synthetic replacement path already exists.'
 [IO.File]::WriteAllBytes($replacementPath,$padded);[IO.File]::SetLastWriteTimeUtc($replacementPath,$oldStamp)
 [IO.File]::Move($parentPath,$savedPath);[IO.File]::Move($replacementPath,$parentPath)
 $replacementFile=Get-Item -LiteralPath $parentPath
 $replacementIdentity=[AITaskMonitor.CodexObservation.CodexRecentEventObserver]::CaptureHeaderIdentity($parentPath,$parent)
 Require ([long]$replacementFile.Length -eq $oldLength -and $replacementFile.LastWriteTimeUtc.Ticks -eq $oldStamp.Ticks -and
          $replacementIdentity -and $replacementIdentity -cne $parentIdentity) 'The synthetic replacement did not retain size and timestamp with a new identity.'
 Require ($script:codexObservedStarts.ContainsKey($parent) -and [string]$script:codexObservedStarts[$parent].Identity -ceq $parentIdentity) 'The preceding turn was not cached with its source identity.'
 $priorRoot=@($script:lastCodexTasks|Where-Object {[string]$_.Id -ceq $parent})
 Require ($priorRoot.Count -eq 1) 'The preceding card was not available for the identity-pending check.'
 $priorRoot[0].Activity='Synthetic previous action'
 $priorRoot[0].Steps=@([PSCustomObject]@{title='Synthetic previous step';status='in_progress'})
 # The observer can briefly have no identity after replacement. A retained
 # card must not attribute the prior turn, its title or its activity to it.
 $script:fixtureIdentityPending[$parent]=$true
 $pending=Source-Snapshot
 Require (@($pending.Unavailable) -notcontains 'Codex') 'Codex became unavailable during the identity-pending check.'
 $pendingRoot=@($pending.Tasks|Where-Object {[string]$_.Id -ceq $parent})
 Require ($pendingRoot.Count -eq 1) 'The identity-pending card was not retained as a single neutral card.'
 foreach($card in $pendingRoot){
  Require ([string]$card.StartKey -ceq '') 'The identity-pending card kept the previous start key.'
  Require ([string]$card.Title -cne 'Synthetic parent') 'The identity-pending card kept the previous title.'
  Require ([string]$card.Activity -cne 'Synthetic previous action') 'The identity-pending card kept the previous action.'
  Require (@($card.Steps).Count -eq 0) 'The identity-pending card kept the previous plan.'
 }
 [void]$script:fixtureIdentityPending.Remove($parent)
 $script:fixtureIdentities[$parent]=$replacementIdentity;$script:fixtureReferences[$parent].IdentityToken=$replacementIdentity
 $replacementFound=$false
 for($i=0;$i -lt 25;$i++){
  $replacement=Source-Snapshot
  $cards=@($replacement.Tasks|Where-Object {[string]$_.Id -ceq $parent -and [string]$_.StartKey -ceq 'turn:replacement-turn'})
  if($cards.Count -eq 1 -and [string]$cards[0].Title -ceq 'Synthetic parent' -and
     [string]$cards[0].Activity -cne 'Synthetic previous action' -and @($cards[0].Steps).Count -eq 0){$replacementFound=$true;break}
  Start-Sleep -Milliseconds 80
 }
 if(-not $found){
  if($coldFailure){$coldFailure+=' | '}
  $coldFailure+='A new turn of the same parent did not become visible as one chat.'
 }
 if(-not $replacementFound){
  if($coldFailure){$coldFailure+=' | '}
  $coldFailure+='The replaced file did not restore the current turn and verified title without stale details.'
 }
 if($coldFailure){throw $coldFailure}
 Write-Output 'Synthetic cold start: completed parent stayed hidden; new and replaced-file turns became visible.'
}finally{$script:fixturePrefixObserver.Dispose();$neighborLock.Dispose();$lock.Dispose()}
'@
 & ([scriptblock]::Create(($definitions -join "`n")+"`n"+$checks)) $fixture
}finally{
 $env:TEMP=$priorTemp;$env:TMP=$priorTmp;$env:PSModuleAnalysisCachePath=$priorModuleCache
 if($userPath -cne [Environment]::GetEnvironmentVariable('Path','User') -or $machinePath -cne [Environment]::GetEnvironmentVariable('Path','Machine')){throw 'Persistent PATH changed during the synthetic check.'}
 if([IO.Directory]::Exists($fixture)){
  $resolved=(Resolve-Path -LiteralPath $fixture).Path
  if(-not [string]::Equals($resolved,$fixture,[StringComparison]::OrdinalIgnoreCase) -or
     -not [string]::Equals([IO.Directory]::GetParent($resolved).FullName,$build,[StringComparison]::OrdinalIgnoreCase) -or
     -not [IO.File]::Exists($marker) -or
     (([IO.File]::GetAttributes($marker) -band [IO.FileAttributes]::ReparsePoint) -ne 0) -or
     [IO.File]::ReadAllText($marker) -cne $token){throw 'Synthetic cleanup identity could not be confirmed.'}
  for($item=[IO.DirectoryInfo]::new($build);$null -ne $item;$item=$item.Parent){
   if(-not $item.Exists -or (($item.Attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0)){throw 'Synthetic cleanup parent is redirected.'}
  }
  $pending=New-Object 'Collections.Generic.Stack[string]';$pending.Push($resolved)
  while($pending.Count){
   $directory=$pending.Pop()
   if(([IO.File]::GetAttributes($directory) -band [IO.FileAttributes]::ReparsePoint) -ne 0){throw 'Synthetic cleanup encountered a redirected directory.'}
   foreach($entry in [IO.Directory]::EnumerateFileSystemEntries($directory)){
    $attributes=[IO.File]::GetAttributes($entry)
    if(($attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0){throw 'Synthetic cleanup encountered a redirected item.'}
    if(($attributes -band [IO.FileAttributes]::Directory) -ne 0){$pending.Push($entry)}
   }
  }
  Remove-Item -LiteralPath $resolved -Recurse -Force -ErrorAction Stop
 }
}
