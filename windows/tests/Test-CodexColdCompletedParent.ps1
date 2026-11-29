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
  'Confirm-CodexTerminal','Session-File','Codex-Uncertain','Codex-TurnStartIndex','Codex-FigmaCompleted',
  'Codex-SafeLastText','Read-ObservedCodexTail','Codex-ParseLastAgentActivity','Codex-LastAgentActivity',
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
$parent='10000000-0000-0000-0000-000000000001';$child='10000000-0000-0000-0000-000000000002'
$parentPath=Join-Path $dated ('rollout-2026-11-29T10-00-00-'+$parent+'.jsonl')
$childPath=Join-Path $dated ('rollout-2026-11-29T10-00-01-'+$child+'.jsonl')
$parentHeader=@{type='session_meta';payload=@{id=$parent;source='vscode'}}|ConvertTo-Json -Compress -Depth 8
$childHeader=@{type='session_meta';payload=@{id=$child;parent_thread_id=$parent;agent_nickname='Example';agent_path='/root/example';source=@{subagent=@{thread_spawn=@{parent_thread_id=$parent;agent_nickname='Example';agent_path='/root/example'}}}}}|ConvertTo-Json -Compress -Depth 8
[IO.File]::WriteAllText($parentPath,($parentHeader+"`n"),[Text.UTF8Encoding]::new($false))
[IO.File]::WriteAllText($childPath,($childHeader+"`n"),[Text.UTF8Encoding]::new($false))
$old=[DateTime]::UtcNow.AddMinutes(-5)
Write-SyntheticEvent $parentPath 'task_started' 'old-turn' $old
Write-SyntheticEvent $parentPath 'task_complete' 'old-turn' $old.AddSeconds(1)
Write-SyntheticEvent $childPath 'task_started' 'child-turn' $old
$parentIdentity=[AITaskMonitor.CodexObservation.CodexRecentEventObserver]::CaptureHeaderIdentity($parentPath,$parent)
$childIdentity=[AITaskMonitor.CodexObservation.CodexRecentEventObserver]::CaptureHeaderIdentity($childPath,$child)
Require ([bool]$parentIdentity -and [bool]$childIdentity) 'Synthetic file identities could not be established.'
$script:fixturePaths=@{};$script:fixturePaths[$parent]=$parentPath;$script:fixturePaths[$child]=$childPath
$script:fixtureIdentities=@{};$script:fixtureIdentities[$parent]=$parentIdentity;$script:fixtureIdentities[$child]=$childIdentity
$script:fixtureIdentityPending=@{}
$script:fixtureSessions=@([PSCustomObject]@{id=$parent;thread_name='Synthetic parent';updated_at='old'},[PSCustomObject]@{id=$child;thread_name='Synthetic child';updated_at='old'})
$script:fixtureReferences=@{};$script:fixtureReferences[$parent]=[PSCustomObject]@{IsRoot=$true;IdentityToken=$parentIdentity}
$script:fixtureReferences[$child]=[PSCustomObject]@{ParentThreadId=$parent;AgentNickname='Example';IdentityToken=$childIdentity;EdgeStatus='open'}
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
$script:codexRootEvidenceReader=[PSCustomObject]@{}
$script:codexRootEvidenceReader|Add-Member ScriptMethod Snapshot {param($id,$path,$identity) return [PSCustomObject]@{Complete=$true;RootsAgree=$true}}
$script:sessionDiscovery=@{Gate=[object]::new();Files=@{};DatedMisses=@{};RolloutMisses=@{};IndexVersions=@{};RetrySeconds=5;HotUntilTicks=0}
$script:sessionDates=@{};$script:unindexedPaths=@{};$script:lifecycleState=@{};$script:planCache=@{};$script:planConfirmations=@{};$script:observedCodex=@{}
$script:codexRolloutPaths=@{};$script:codexObservedStarts=@{};$script:codexTerminalChecks=@{};$script:codexRolloutSnapshot=$null
$script:lastClaudeTasks=@();$script:lastCodexTasks=@();$script:resolvedLanguage='en';$script:codexCloudModulesAvailable=$false;$script:externalProviderModulesAvailable=$false
$ClaudeEventFile='';$script:monitorStartedUtc=[DateTime]::UtcNow
$lock=[IO.File]::Open((Join-Path $lockDirectory ($child+'.lock')),[IO.FileMode]::CreateNew,[IO.FileAccess]::ReadWrite,[IO.FileShare]::None)
try{
 # The previous parent turn ended before this monitor existed. The open child
 # remains available, but cannot make that completed parent active again.
 $cold=$null;$settled=$false
 for($i=0;$i -lt 25;$i++){
  $cold=Source-Snapshot
  if(@($cold.Unavailable) -contains 'Codex'){throw 'Synthetic Codex source became unavailable.'}
  if(@($cold.Tasks|Where-Object {[string]$_.Id -in @($parent,$child)}).Count -eq 0){$settled=$true;break}
  Start-Sleep -Milliseconds 80
 }
 $coldFailure=if(-not $settled){'A completed parent reappeared from its old open assistant after a cold start.'}else{''}
 if($settled){Require (@($cold.DiagnosticTasks|Where-Object {[string]$_.Id -in @($parent,$child)}).Count -eq 0) 'Diagnostics retained an assistant hidden by a completed parent.'}
 Write-SyntheticEvent $parentPath 'task_started' 'new-turn' ([DateTime]::UtcNow.AddSeconds(1))
 $new=$null;$found=$false
 for($i=0;$i -lt 25;$i++){
  $new=Source-Snapshot
  $cards=@($new.Tasks|Where-Object {[string]$_.Id -ceq $parent -and [string]$_.StartKey -ceq 'turn:new-turn'})
  if($cards.Count -eq 1 -and @($new.Tasks|Where-Object {[string]$_.Id -ceq $child}).Count -eq 0){$found=$true;break}
  Start-Sleep -Milliseconds 80
 }
 # Replace the file while preserving its path, byte length and timestamp.
 # The new file starts another turn, so the old cached start is not evidence.
 $oldFile=Get-Item -LiteralPath $parentPath
 $oldLength=[int]$oldFile.Length;$oldStamp=$oldFile.LastWriteTimeUtc
 $replacementEvent=@{timestamp=[DateTime]::UtcNow.AddSeconds(2).ToString('o');type='event_msg';payload=@{type='task_started';turn_id='replacement-turn'}}|ConvertTo-Json -Compress
 $replacementBytes=[Text.UTF8Encoding]::new($false).GetBytes($parentHeader+"`n"+$replacementEvent+"`n")
 Require ($replacementBytes.Length -le $oldLength) 'The synthetic replacement cannot preserve the file length.'
 $padded=[byte[]]::new($oldLength);[Array]::Copy($replacementBytes,$padded,$replacementBytes.Length)
 for($index=$replacementBytes.Length;$index -lt $padded.Length;$index++){$padded[$index]=10}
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
}finally{$lock.Dispose()}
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
