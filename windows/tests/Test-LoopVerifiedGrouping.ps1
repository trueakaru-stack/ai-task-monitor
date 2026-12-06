$ErrorActionPreference='Stop'
Set-StrictMode -Version 2.0
. (Join-Path $PSScriptRoot 'Enter-SyntheticTestProcess.ps1')
$fixture=Enter-SyntheticTestProcess 'loop-verified' $PSCommandPath
$app=Join-Path $PSScriptRoot '..\app'
foreach($name in @('DiagnosticPolicy.ps1','DiagnosticStore.ps1','LoopDetection.ps1','DiagnosticCollector.ps1','DiagnosticRuntime.ps1')){. (Join-Path $app $name)}
Add-Type -Path (Join-Path $app 'CodexRecentEventObserver.cs') -ErrorAction Stop
function Require([bool]$condition,[string]$message){if(-not $condition){throw $message}}
$now=[DateTimeOffset]::UtcNow
$parentId='10000000-0000-0000-0000-000000000001';$agentId='10000000-0000-0000-0000-000000000002'
$parentPath=Join-Path $fixture 'parent.jsonl';$agentPath=Join-Path $fixture 'agent.jsonl'
[IO.File]::WriteAllText($parentPath,'');[IO.File]::WriteAllText($agentPath,'')
$script:paths=@{};$script:paths[$parentId]=$parentPath;$script:paths[$agentId]=$agentPath
$script:identities=@{};$script:identities[$parentId]='root-file';$script:identities[$agentId]='agent-file'
$resolver={param($id) return $script:paths[$id]}
$identityResolver={param($path,$id) if($script:paths[$id] -cne $path){return ''};return $script:identities[$id]}
$stateResolver={param($id) return [PSCustomObject]@{State='unknown'}}
$runtime=New-DiagnosticRuntime -Directory (Join-Path $fixture 'diagnostics') -Since $now.AddSeconds(-1) -Now $now
function Observation([string]$id,[string]$state,[string]$key,[DateTimeOffset]$started){
 return [PSCustomObject]@{Provider='codex';Id=$id;State=$state;RequireLoopIdentity=$true;ActivityPath=$script:paths[$id];ActivityIdentity=$script:identities[$id];StartKey=$key;Started=$started}
}
function Event([string]$path,[int]$seconds,[string]$type,[string]$turn,[string]$id='',[string]$thread=''){
 $payload=@{type=$type;turn_id=$turn}
 if($thread){$payload.thread_id=$thread}
 if($type -eq 'item_completed'){$payload.item=@{type='CommandExecution';id=$id;status='failed';exit_code=1;command=@('synthetic-command');cwd='/synthetic'}}
 $record=@{timestamp=$now.AddSeconds($seconds).ToString('o');type='event_msg';payload=$payload}
 [IO.File]::AppendAllText($path,(($record|ConvertTo-Json -Compress -Depth 6)+"`n"),[Text.UTF8Encoding]::new($false))
}
function Refresh([object[]]$observations,[int]$seconds){
 Update-DiagnosticRuntime -Runtime $runtime -Tasks $observations -Unavailable @() -Now $now.AddSeconds($seconds) -SessionResolver $resolver -StateResolver $stateResolver -IdentityResolver $identityResolver
}
$parent=Observation $parentId 'active' 'turn:parent-a' $now
$agent=Observation $agentId 'active' 'turn:agent-a' $now
Refresh @($parent,$agent) 0
Event $parentPath 1 'task_started' 'parent-a';Event $agentPath 1 'task_started' 'agent-a'
foreach($i in 2..5){Event $parentPath $i 'item_completed' 'parent-a' "parent-$i";Event $agentPath $i 'item_completed' 'agent-a' "agent-$i"}
Refresh @($parent,$agent) 5
Require ($runtime.LoopStates['codex:'+$parentId].Times.Count -eq 4 -and $runtime.LoopStates['codex:'+$agentId].Times.Count -eq 4) 'Separate root and agent failures were not observed.'
$agent.State='unknown';Event $agentPath 6 'item_completed' 'agent-a' 'agent-6';Refresh @($parent,$agent) 6
Require ($runtime.LoopStates['codex:'+$agentId].Warning -and -not $runtime.LoopStates['codex:'+$parentId].Warning) 'An unknown status lost a proven agent sequence or warned the root.'
$agentLoop=$runtime.LoopStates['codex:'+$agentId]
$agentLoop.Dismissed=$true;Event $agentPath 7 'item_completed' 'agent-a' 'agent-7';Refresh @($parent,$agent) 7
Require ($runtime.LoopStates['codex:'+$agentId].Dismissed) 'The same sequence did not retain its dismissal.'
$agentLoop=$runtime.LoopStates['codex:'+$agentId];$agentLoop.Dismissed=$false
$script:identities[$agentId]='';$agent.ActivityIdentity='';$agent.ActivityPath='';$agent.StartKey=''
Event $agentPath 8 'item_completed' 'agent-a' 'agent-8';Refresh @($parent,$agent) 8
Require (-not $runtime.LoopStates['codex:'+$agentId].CanShow -and $runtime.LoopStates['codex:'+$agentId].Times.Count -eq 6) 'Unavailable identity exposed or erased a proven sequence.'
$script:identities[$agentId]='agent-file';$agent.ActivityIdentity='agent-file';$agent.ActivityPath=$agentPath;$agent.StartKey='turn:agent-a';Refresh @($parent,$agent) 9
Require ($runtime.LoopStates['codex:'+$agentId].Warning -and $runtime.LoopStates['codex:'+$agentId].Times.Count -eq 7) 'The verified source did not recover missed events.'
# The old snapshot can briefly overlap a terminal event and a new turn.
Event $parentPath 10 'task_complete' 'parent-a';Event $parentPath 11 'task_started' 'parent-b'
Event $parentPath 12 'item_completed' 'parent-b' 'parent-new-1';Refresh @($parent,$agent) 12
Require (-not $runtime.LoopStates['codex:'+$parentId].Warning -and $runtime.LoopStates['codex:'+$parentId].TurnEnded) 'A new turn was joined to the old sequence.'
$parent.StartKey='turn:parent-b';$parent.Started=$now.AddSeconds(11);Refresh @($parent,$agent) 13
Require ($runtime.LoopStates['codex:'+$parentId].Times.Count -eq 1 -and -not $runtime.LoopStates['codex:'+$parentId].Warning) 'The first event of the newly confirmed turn was lost.'
foreach($i in 14..16){Event $parentPath $i 'item_completed' 'parent-b' "parent-new-$i"};Refresh @($parent,$agent) 16
Require ($runtime.LoopStates['codex:'+$parentId].Times.Count -eq 4) 'The new turn baseline is incomplete.'
$script:identities[$parentId]='replacement-file';$parent.ActivityIdentity='replacement-file';Refresh @($parent,$agent) 17
Require ($runtime.LoopStates['codex:'+$parentId].Times.Count -eq 0 -and -not $runtime.LoopStates['codex:'+$parentId].Warning) 'A replacement file inherited a prior failure sequence.'
Event $parentPath 18 'item_completed' 'another-turn' 'wrong-turn';Refresh @($parent,$agent) 18
Require ($runtime.LoopStates['codex:'+$parentId].Times.Count -eq 0 -and -not $runtime.LoopStates['codex:'+$parentId].Warning) 'A different turn generated a warning.'
Event $parentPath 18 'item_completed' 'parent-b' 'wrong-thread' $agentId;Refresh @($parent,$agent) 18
Require ($runtime.LoopStates['codex:'+$parentId].Times.Count -eq 0) 'An event from another thread affected the sequence.'
foreach($i in 19..23){Event $parentPath $i 'item_completed' 'parent-b' "replacement-$i"};Refresh @($parent,$agent) 23
Require ($runtime.LoopStates['codex:'+$parentId].Warning) 'Fresh failures in the verified replacement source did not produce a warning.'
$beforeAgentCount=$runtime.LoopStates['codex:'+$agentId].Times.Count
$agentCursorKey=$agentPath+'|'+$runtime.TaskStates['codex:'+$agentId].TaskKey
$beforeOffset=$runtime.Cursors[$agentCursorKey].Offset
Event $agentPath 24 'item_completed' 'agent-a' 'agent-race'
$script:agentIdentityChecks=0
$raceResolver={param($path,$id) if($id -ceq $agentId){$script:agentIdentityChecks++;if($script:agentIdentityChecks -ge 2){return 'replaced-during-read'}};return $script:identities[$id]}
$threw=$false
try{Update-DiagnosticRuntime -Runtime $runtime -Tasks @($parent,$agent) -Unavailable @() -Now $now.AddSeconds(24) -SessionResolver $resolver -StateResolver $stateResolver -IdentityResolver $raceResolver}catch{$threw=$true}
Require ($threw -and $runtime.LoopStates['codex:'+$agentId].Times.Count -eq $beforeAgentCount -and $runtime.Cursors[$agentCursorKey].Offset -eq $beforeOffset) 'A changed source committed an unverified diagnostic batch.'
Refresh @($parent,$agent) 25
Require ($runtime.LoopStates['codex:'+$agentId].Times.Count -eq $beforeAgentCount+1) 'A valid source could not recover after a rejected read.'
$missingTimeId='10000000-0000-0000-0000-000000000004';$missingTimePath=Join-Path $fixture 'missing-time.jsonl'
[IO.File]::WriteAllText($missingTimePath,'');$script:paths[$missingTimeId]=$missingTimePath;$script:identities[$missingTimeId]='missing-time-file'
$missingTime=Observation $missingTimeId 'active' 'turn:known-turn' $now;$missingTime.Started=$null
Refresh @($parent,$agent,$missingTime) 26
foreach($i in 27..31){Event $missingTimePath $i 'item_completed' '' "no-turn-$i"};Refresh @($parent,$agent,$missingTime) 31
Require (-not $runtime.LoopStates['codex:'+$missingTimeId].Warning) 'Events without a proven turn created a warning when the start time was unavailable.'
foreach($i in 32..36){Event $missingTimePath $i 'item_completed' 'known-turn' "known-turn-$i"};Refresh @($parent,$agent,$missingTime) 36
Require ($runtime.LoopStates['codex:'+$missingTimeId].Warning) 'Events carrying the proven turn were ignored when the start time was unavailable.'
$gapId='10000000-0000-0000-0000-000000000005';$gapPath=Join-Path $fixture 'gap.jsonl'
[IO.File]::WriteAllText($gapPath,'');$script:paths[$gapId]=$gapPath;$script:identities[$gapId]='gap-file'
$gap=Observation $gapId 'active' 'turn:gap-a' $now
Refresh @($parent,$agent,$gap) 39
foreach($i in 40..43){Event $gapPath $i 'item_completed' 'gap-a' "gap-$i"};Refresh @($parent,$agent,$gap) 43
Require ($runtime.LoopStates['codex:'+$gapId].Times.Count -eq 4) 'The malformed-record baseline is incomplete.'
[IO.File]::AppendAllText($gapPath,"{invalid-json}`n",[Text.UTF8Encoding]::new($false))
Event $gapPath 44 'item_completed' 'gap-a' 'after-invalid';Refresh @($parent,$agent,$gap) 44
Require (-not $runtime.LoopStates['codex:'+$gapId].Warning -and $runtime.LoopStates['codex:'+$gapId].Times.Count -eq 1) 'A malformed record incorrectly joined failure sequences.'
foreach($i in 45..47){Event $gapPath $i 'item_completed' 'gap-a' "valid-gap-$i"};Refresh @($parent,$agent,$gap) 47
Require ($runtime.LoopStates['codex:'+$gapId].Times.Count -eq 4) 'The invalid-object baseline is incomplete.'
[IO.File]::AppendAllText($gapPath,"null`n",[Text.UTF8Encoding]::new($false))
Event $gapPath 48 'item_completed' 'gap-a' 'after-null';Refresh @($parent,$agent,$gap) 48
Require (-not $runtime.LoopStates['codex:'+$gapId].Warning -and $runtime.LoopStates['codex:'+$gapId].Times.Count -eq 1) 'An invalid JSON object incorrectly joined failure sequences.'
Event $gapPath 49 'task_started' 'gap-a'
foreach($i in 50..53){Event $gapPath $i 'item_completed' 'gap-a' "long-gap-$i"};Refresh @($parent,$agent,$gap) 53
Require ($runtime.LoopStates['codex:'+$gapId].Times.Count -eq 4) 'The oversized-record baseline is incomplete.'
[IO.File]::AppendAllText($gapPath,(('x'*2097153)+"`n"),[Text.UTF8Encoding]::new($false))
Event $gapPath 54 'item_completed' 'gap-a' 'after-oversized'
Refresh @($parent,$agent,$gap) 54;Refresh @($parent,$agent,$gap) 55
Require (-not $runtime.LoopStates['codex:'+$gapId].Warning -and $runtime.LoopStates['codex:'+$gapId].Times.Count -eq 1) 'An oversized record incorrectly joined failure sequences.'
$otherTurnId='10000000-0000-0000-0000-000000000006';$otherTurnPath=Join-Path $fixture 'other-turn.jsonl'
[IO.File]::WriteAllText($otherTurnPath,'');$script:paths[$otherTurnId]=$otherTurnPath;$script:identities[$otherTurnId]='other-turn-file'
$otherTurn=Observation $otherTurnId 'active' 'turn:expected' $now.AddSeconds(60)
Refresh @($parent,$agent,$otherTurn) 60
foreach($i in 61..64){Event $otherTurnPath $i 'item_completed' 'expected' "expected-$i"};Refresh @($parent,$agent,$otherTurn) 64
Event $otherTurnPath 65 'item_completed' 'another' 'intervening-other-turn'
Event $otherTurnPath 66 'item_completed' 'expected' 'expected-after-other';Refresh @($parent,$agent,$otherTurn) 66
Require (-not $runtime.LoopStates['codex:'+$otherTurnId].Warning -and $runtime.LoopStates['codex:'+$otherTurnId].Times.Count -eq 1) 'An intervening event from another turn incorrectly joined the sequence.'
foreach($duplicateKey in @('turn_id','\u0074urn_id')){
 $ambiguousId=[Guid]::NewGuid().ToString();$ambiguousPath=Join-Path $fixture ($ambiguousId+'.jsonl')
 [IO.File]::WriteAllText($ambiguousPath,'');$script:paths[$ambiguousId]=$ambiguousPath;$script:identities[$ambiguousId]='ambiguous-file'
 $ambiguous=Observation $ambiguousId 'active' 'turn:expected' $now
 Refresh @($parent,$agent,$ambiguous) 70
 foreach($i in 71..74){Event $ambiguousPath $i 'item_completed' 'expected' "valid-$i"};Refresh @($parent,$agent,$ambiguous) 74
 $line='{"timestamp":"'+$now.AddSeconds(75).ToString('o')+'","type":"event_msg","payload":{"type":"item_completed","turn_id":"other","'+$duplicateKey+'":"expected","item":{"type":"CommandExecution","id":"duplicate","status":"failed","exit_code":1,"command":["synthetic-command"],"cwd":"/synthetic"}}}'
 [IO.File]::AppendAllText($ambiguousPath,($line+"`n"),[Text.UTF8Encoding]::new($false))
 Event $ambiguousPath 76 'item_completed' 'expected' 'after-duplicate';Refresh @($parent,$agent,$ambiguous) 76
 Require (-not $runtime.LoopStates['codex:'+$ambiguousId].Warning -and $runtime.LoopStates['codex:'+$ambiguousId].Times.Count -eq 1) 'Duplicate turn keys incorrectly formed a loop warning.'
}
$largeId=[Guid]::NewGuid().ToString();$largePath=Join-Path $fixture 'valid-large.jsonl'
[IO.File]::WriteAllText($largePath,'');$script:paths[$largeId]=$largePath;$script:identities[$largeId]='large-file'
$large=Observation $largeId 'active' 'turn:large' $now;Refresh @($parent,$agent,$large) 80
foreach($i in 81..84){Event $largePath $i 'item_completed' 'large' "large-$i"};Refresh @($parent,$agent,$large) 84
$largeLine='{"type":"event_msg","payload":{"type":"synthetic","content":"'+('x'*1100000)+'"}}'
[IO.File]::AppendAllText($largePath,($largeLine+"`n"),[Text.UTF8Encoding]::new($false))
Event $largePath 85 'item_completed' 'large' 'large-fifth';Refresh @($parent,$agent,$large) 85
Require ($runtime.LoopStates['codex:'+$largeId].Warning) 'A valid 1.1 MiB record interrupted an otherwise verified sequence.'
foreach($ambiguousJson in @('{"outer":{"status":1,"status":2}}','{"x":1,"\u0078":2}','{"x":1}{"x":2}')){
 Require (-not [AITaskMonitor.CodexObservation.CodexRecentEventObserver]::IsUnambiguousJsonObject($ambiguousJson)) 'A nested, escaped or trailing JSON ambiguity was accepted.'
}
$badUtf8Id=[Guid]::NewGuid().ToString();$badUtf8Path=Join-Path $fixture 'invalid-utf8.jsonl'
[IO.File]::WriteAllText($badUtf8Path,'');$script:paths[$badUtf8Id]=$badUtf8Path;$script:identities[$badUtf8Id]='invalid-utf8-file'
$badUtf8=Observation $badUtf8Id 'active' 'turn:utf8' $now;Refresh @($parent,$agent,$badUtf8) 90
foreach($i in 91..94){Event $badUtf8Path $i 'item_completed' 'utf8' "utf8-$i"};Refresh @($parent,$agent,$badUtf8) 94
$stream=[IO.File]::Open($badUtf8Path,[IO.FileMode]::Append,[IO.FileAccess]::Write,[IO.FileShare]::ReadWrite)
try{$bytes=[byte[]](0xc3,0x28,0x0a);$stream.Write($bytes,0,$bytes.Length)}finally{$stream.Dispose()}
Refresh @($parent,$agent,$badUtf8) 95
Event $badUtf8Path 96 'item_completed' 'utf8' 'after-invalid-utf8';Refresh @($parent,$agent,$badUtf8) 96
Require (-not $runtime.LoopStates['codex:'+$badUtf8Id].Warning -and $runtime.LoopStates['codex:'+$badUtf8Id].Times.Count -eq 1) 'Invalid UTF-8 incorrectly joined failure sequences.'

# Evaluate the actual app predicates against the observed agent state.
$tokens=$null;$errors=$null;$ast=[Management.Automation.Language.Parser]::ParseFile((Join-Path $app 'CodexProgress.ps1'),[ref]$tokens,[ref]$errors)
Require ($errors.Count -eq 0) 'Could not parse the application.'
foreach($name in @('Prop','Task-VisualActive','Get-LoopWarning','Loop-VisualFingerprint','Related-AgentFingerprint')){
 $nodes=@($ast.FindAll({param($node) $node -is [Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -ceq $name},$true))
 Require ($nodes.Count -eq 1) ('Missing app function: '+$name)
 . ([scriptblock]::Create($nodes[0].Extent.Text))
}
$PreviewActiveTasks=-1;$PreviewLoopWarning=$false;$script:diagnosticRuntime=$runtime
$status=[Text.Encoding]::UTF8.GetString([Convert]::FromBase64String('0KHRgtCw0YLRg9GBINC90LUg0L/QvtC00YLQstC10YDQttC00ZHQvQ=='))
$agentCard=[PSCustomObject]@{Id=$agentId;Provider='codex';Active=$false;Paused=$false;Status=$status;StartKey='turn:agent-a';ActivityPath=$agentPath;ActivityIdentity='agent-file'}
Require ($null -ne (Get-LoopWarning $agentCard)) 'A proven agent warning disappeared while its status was unknown.'
$group=[PSCustomObject]@{RelatedAgents=@($agentCard)};$withWarning=Related-AgentFingerprint $group
$runtime.LoopStates['codex:'+$agentId].Dismissed=$true;$withoutWarning=Related-AgentFingerprint $group
Require ($withWarning -cne $withoutWarning -and $null -eq (Get-LoopWarning $agentCard)) 'Agent warning changes did not invalidate the rendered card.'
$runtime.LoopStates['codex:'+$agentId].Dismissed=$false;$agentCard.ActivityIdentity='different-file'
Require ($null -eq (Get-LoopWarning $agentCard)) 'A warning escaped its verified source identity.'
$agentCard.ActivityIdentity='agent-file';$agentCard.Paused=$true
Require ($null -eq (Get-LoopWarning $agentCard)) 'A paused agent exposed a live loop warning.'
$agentCard.Paused=$false;$runtime.LoopStates['codex:'+$agentId].CanShow=$false
Require ($null -eq (Get-LoopWarning $agentCard)) 'An identity-pending warning became visible.'

# Exercise the real file identity reader, including replacement with the same
# path, bytes, length and write timestamp. The new file must get a fresh baseline.
$realId='10000000-0000-0000-0000-000000000003';$realPath=Join-Path $fixture 'real-identity.jsonl'
$header=@{type='session_meta';payload=@{id=$realId}}|ConvertTo-Json -Compress -Depth 4
[IO.File]::WriteAllText($realPath,($header+"`n"),[Text.UTF8Encoding]::new($false))
$realIdentity=[AITaskMonitor.CodexObservation.CodexRecentEventObserver]::CaptureHeaderIdentity($realPath,$realId)
Require ([bool]$realIdentity) 'The real synthetic source identity was not captured.'
$realTask=[PSCustomObject]@{Provider='codex';Id=$realId;State='active';RequireLoopIdentity=$true;ActivityPath=$realPath;ActivityIdentity=$realIdentity;StartKey='turn:real-a';Started=$now}
$realRuntime=New-DiagnosticRuntime -Directory (Join-Path $fixture 'real-diagnostics') -Since $now.AddSeconds(-1) -Now $now
$realResolver={param($id) return $realPath}.GetNewClosure()
$realProof={param($path,$id) return [AITaskMonitor.CodexObservation.CodexRecentEventObserver]::CaptureHeaderIdentity($path,$id)}
Update-DiagnosticRuntime -Runtime $realRuntime -Tasks @($realTask) -Unavailable @() -Now $now -SessionResolver $realResolver -StateResolver $stateResolver -IdentityResolver $realProof
Event $realPath 1 'task_started' 'real-a'
foreach($i in 2..5){Event $realPath $i 'item_completed' 'real-a' "real-$i"}
Update-DiagnosticRuntime -Runtime $realRuntime -Tasks @($realTask) -Unavailable @() -Now $now.AddSeconds(5) -SessionResolver $realResolver -StateResolver $stateResolver -IdentityResolver $realProof
Require ($realRuntime.LoopStates['codex:'+$realId].Times.Count -eq 4) 'The real source did not record its initial failures.'
$original=Get-Item -LiteralPath $realPath;$stamp=$original.LastWriteTimeUtc;$length=$original.Length
$replacement=Join-Path $fixture 'replacement.jsonl';[IO.File]::Copy($realPath,$replacement)
[IO.File]::SetLastWriteTimeUtc($replacement,$stamp)
[IO.File]::Move($realPath,(Join-Path $fixture 'previous.jsonl'));[IO.File]::Move($replacement,$realPath)
$after=Get-Item -LiteralPath $realPath
$replacementIdentity=[AITaskMonitor.CodexObservation.CodexRecentEventObserver]::CaptureHeaderIdentity($realPath,$realId)
Require ($replacementIdentity -and $replacementIdentity -cne $realIdentity -and $after.Length -eq $length -and $after.LastWriteTimeUtc -eq $stamp) 'The real replacement fixture was not equivalent except for file identity.'
$realTask.ActivityIdentity=$replacementIdentity
Update-DiagnosticRuntime -Runtime $realRuntime -Tasks @($realTask) -Unavailable @() -Now $now.AddSeconds(6) -SessionResolver $realResolver -StateResolver $stateResolver -IdentityResolver $realProof
Require ($realRuntime.LoopStates['codex:'+$realId].Times.Count -eq 0) 'Real file replacement retained previous failures.'
foreach($i in 7..11){Event $realPath $i 'item_completed' 'real-a' "real-new-$i"}
Update-DiagnosticRuntime -Runtime $realRuntime -Tasks @($realTask) -Unavailable @() -Now $now.AddSeconds(11) -SessionResolver $realResolver -StateResolver $stateResolver -IdentityResolver $realProof
Require ($realRuntime.LoopStates['codex:'+$realId].Warning) 'Fresh failures after real file replacement were not detected.'
Update-DiagnosticRuntime -Runtime $realRuntime -Tasks @() -Unavailable @() -Now $now.AddSeconds(12) -SessionResolver $realResolver -StateResolver $stateResolver -IdentityResolver $realProof
Require (-not $realRuntime.LoopStates.ContainsKey('codex:'+$realId)) 'A removed task retained a visible detector.'
$nextReplacement=Join-Path $fixture 'replacement-after-absence.jsonl';[IO.File]::Copy($realPath,$nextReplacement)
foreach($i in 13..17){Event $nextReplacement $i 'item_completed' 'real-a' "unattributed-$i"}
[IO.File]::Move($realPath,(Join-Path $fixture 'before-absence-replacement.jsonl'));[IO.File]::Move($nextReplacement,$realPath)
$realTask.ActivityIdentity=[AITaskMonitor.CodexObservation.CodexRecentEventObserver]::CaptureHeaderIdentity($realPath,$realId)
Update-DiagnosticRuntime -Runtime $realRuntime -Tasks @($realTask) -Unavailable @() -Now $now.AddSeconds(18) -SessionResolver $realResolver -StateResolver $stateResolver -IdentityResolver $realProof
Require (-not $realRuntime.LoopStates['codex:'+$realId].Warning -and $realRuntime.LoopStates['codex:'+$realId].Times.Count -eq 0) 'A replacement after task absence reused unverified historical failures.'
Update-DiagnosticRuntime -Runtime $realRuntime -Tasks @() -Unavailable @() -Now $now.AddSeconds(19) -SessionResolver $realResolver -StateResolver $stateResolver -IdentityResolver $realProof
[void]$realRuntime.LoopSources.Remove('codex:'+$realId)
$movedPath=Join-Path $fixture 'different-location.jsonl';[IO.File]::Copy($realPath,$movedPath)
foreach($i in 20..24){Event $movedPath $i 'item_completed' 'real-a' "unproven-path-$i"}
$realTask.ActivityPath=$movedPath;$realTask.ActivityIdentity=[AITaskMonitor.CodexObservation.CodexRecentEventObserver]::CaptureHeaderIdentity($movedPath,$realId)
$realResolver={param($id) return $movedPath}.GetNewClosure()
Update-DiagnosticRuntime -Runtime $realRuntime -Tasks @($realTask) -Unavailable @() -Now $now.AddSeconds(25) -SessionResolver $realResolver -StateResolver $stateResolver -IdentityResolver $realProof
Require (-not $realRuntime.LoopStates['codex:'+$realId].Warning -and $realRuntime.LoopStates['codex:'+$realId].Times.Count -eq 0) 'A new path inherited a cursor after source-proof eviction.'
foreach($i in 26..30){Event $movedPath $i 'item_completed' 'real-a' "fresh-path-$i"}
Update-DiagnosticRuntime -Runtime $realRuntime -Tasks @($realTask) -Unavailable @() -Now $now.AddSeconds(30) -SessionResolver $realResolver -StateResolver $stateResolver -IdentityResolver $realProof
Require ($realRuntime.LoopStates['codex:'+$realId].Warning) 'New events after a source-proof eviction were not observed.'
Write-Output 'Loop verification: independent agents, uncertain status, recovery, turn boundary, source replacement and rendering invalidation passed.'
