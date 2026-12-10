$ErrorActionPreference='Stop'
$source=Join-Path $PSScriptRoot '..\app\CodexProgress.ps1'
$prefix=[byte[]]::new(3)
$stream=[IO.File]::OpenRead($source)
try{$read=$stream.Read($prefix,0,3)}finally{$stream.Dispose()}
if($read -ne 3 -or $prefix[0] -ne 0xef -or $prefix[1] -ne 0xbb -or $prefix[2] -ne 0xbf){throw 'Windows PowerShell source must retain its UTF-8 BOM.'}
$tokens=$null;$errors=$null;$ast=[Management.Automation.Language.Parser]::ParseFile($source,[ref]$tokens,[ref]$errors)
if($errors.Count){throw 'The monitor source did not parse.'}
$names=@('Prop','Group-CodexTasks','Preserve-CodexTitle','Localized-TaskTitle','Localized-TaskActivity','Related-AgentActivity','Related-AgentStatus','Related-AgentCountAtStep','Related-AgentActionText','Loop-VisualFingerprint','Related-AgentFingerprint','Prioritize-Tasks','Compact-VisibleTasks','Compact-ShowProviderLabels','Compact-HasHiddenAgentTasks','Compact-Height','Task-VisualActive','Get-LoopWarning','Get-TaskOrAgentLoopWarning','Source-WarningGroups','Source-WarningText','Source-EmptyText')
$definitions=foreach($name in $names){
 $node=$ast.Find({param($item) $item -is [Management.Automation.Language.FunctionDefinitionAst] -and $item.Name -eq $name},$true)
 if($null -eq $node){throw "Missing function: $name"};$node.Extent.Text
}
$checks=@'
function Require([bool]$condition,[string]$message){if(-not $condition){throw $message}}
function Tr([string]$text){return $text}
$PreviewActiveTasks=-1;$script:diagnosticRuntime=$null;$script:claudeLoopStates=@{}
function Task([string]$id,[string]$title,[bool]$active=$false,[string]$provider='codex',[string]$source='local'){
 return [PSCustomObject]@{Id=$id;Title=$title;TitleGenerated=$false;Provider=$provider;ProviderName=$provider;Source=$source;Active=$active;Paused=$false;Status=$(if($active){'running'}else{'unknown'});Activity='parent activity';Progress=55;ProgressKind='exact';ProgressBasis='task';PlanConfirmed=$true;Steps=@([PSCustomObject]@{title='step';status='active'});Updated=[DateTime]::UtcNow;Started=[DateTime]::UtcNow;StartKey='turn'}
}
$p='10000000-0000-0000-0000-000000000001';$c1='10000000-0000-0000-0000-000000000002';$c2='10000000-0000-0000-0000-000000000003'
$grand='10000000-0000-0000-0000-000000000004';$done='10000000-0000-0000-0000-000000000005'
$parent=Task $p 'Parent' $true;$first=Task $c1 'First' $true;$second=Task $c2 'Second';$nested=Task $grand 'Nested' $true;$finished=Task $done 'Finished'
$second|Add-Member NoteProperty AgentLastKnownActive $true
$finished|Add-Member NoteProperty AgentClosed $true
$links=@{};$links[$p]=[PSCustomObject]@{IsRoot=$true};$links[$c1]=[PSCustomObject]@{ParentThreadId=$p};$links[$c2]=[PSCustomObject]@{ParentThreadId=$p};$links[$grand]=[PSCustomObject]@{ParentThreadId=$c1};$links[$done]=[PSCustomObject]@{ParentThreadId=$c1}
$titles=@{};$titles[$p]='Parent'
$idleRoot='20000000-0000-0000-0000-000000000001';$idleAgent='20000000-0000-0000-0000-000000000002'
$links[$idleRoot]=[PSCustomObject]@{IsRoot=$true};$links[$idleAgent]=[PSCustomObject]@{ParentThreadId=$idleRoot}
$titles[$idleRoot]='Finished chat'
$terminations=@{};$terminations[$idleRoot]=$true
$idleOnly=@(Group-CodexTasks @((Task $idleAgent 'Old assistant')) $links $titles)
Require ($idleOnly.Count -eq 0) 'An idle open assistant created a parent task without an active parent.'
$activeOrphan=Task $idleAgent 'Working assistant' $true
$workingOnly=@(Group-CodexTasks @($activeOrphan) $links $titles)
Require ($workingOnly.Count -eq 1 -and $workingOnly[0].Id -ceq $idleRoot -and $workingOnly[0].RelatedAgentCount -eq 1) 'A working assistant disappeared while its parent was temporarily unavailable.'
$pausedOrphan=Task $idleAgent 'Paused assistant';$pausedOrphan.Paused=$true
$pausedOnly=@(Group-CodexTasks @($pausedOrphan) $links $titles)
Require ($pausedOnly.Count -eq 1 -and $pausedOnly[0].Id -ceq $idleRoot -and $pausedOnly[0].RelatedAgentCount -eq 0) 'A paused assistant hid its parent or appeared as working.'
$unpausedOrphan=$pausedOrphan.PSObject.Copy();$unpausedOrphan.Paused=$false;$unpausedOrphan.Active=$true
$unpausedOnly=@(Group-CodexTasks @($unpausedOrphan) $links $titles)
Require ($unpausedOnly.Count -eq 1 -and $unpausedOnly[0].Id -ceq $idleRoot -and $unpausedOnly[0].RelatedAgentCount -eq 1) 'An unpaused running assistant did not recover its parent and count.'
$missingRealTitle=@(Group-CodexTasks @($activeOrphan) $links @{})
Require ($missingRealTitle.Count -eq 0) 'An unnamed missing parent was replaced by a generic task card.'
$activeGeneric=Task $idleRoot 'Generic task' $true;$activeGeneric.TitleGenerated=$true
$existingGeneric=@(Group-CodexTasks @($activeGeneric,$activeOrphan) $links @{})
Require ($existingGeneric.Count -eq 1 -and $existingGeneric[0].Id -ceq $idleRoot -and $existingGeneric[0].Active) 'An existing active parent disappeared while its title was unavailable.'
$finishedWithWorkingChild=@(Group-CodexTasks @($activeOrphan) $links $titles $terminations)
Require ($finishedWithWorkingChild.Count -eq 0) 'A working assistant revived a confirmed completed parent.'
$neighbor=@(Group-CodexTasks @($parent,$first,(Task $idleAgent 'Old assistant')) $links $titles $terminations)
Require ($neighbor.Count -eq 1 -and $neighbor[0].Id -ceq $p -and $neighbor[0].RelatedAgentCount -eq 1) 'An open assistant revived a confirmed finished chat or hid its active neighbor.'
$restarted=Task $idleRoot 'Finished chat' $true
$neighbor=@(Group-CodexTasks @($parent,$first,$restarted,(Task $idleAgent 'Old assistant')) $links $titles $terminations)
Require ($neighbor.Count -eq 2 -and @($neighbor|Where-Object {$_.Id -ceq $idleRoot -and $_.Active}).Count -eq 1) 'An old terminal observation hid a new active turn.'
foreach($ordered in @(@($parent,$first,$second,$nested,$finished,$second),@($second,$finished,$nested,$parent,$first,$second))){
 $grouped=@(Group-CodexTasks $ordered $links $titles)
 Require ($grouped.Count -eq 1 -and $grouped[0].Id -ceq $p -and $grouped[0].RelatedAgentCount -eq 3 -and $grouped[0].RelatedAgentsUnconfirmed) 'Nested, completed or duplicate agents were counted incorrectly.'
 Require ($grouped[0].Active -and $grouped[0].Status -ceq 'running' -and $grouped[0].Activity -ceq 'parent activity' -and
  $grouped[0].Progress -eq 55 -and $grouped[0].PlanConfirmed -and @($grouped[0].Steps).Count -eq 1 -and
  @($grouped[0].RelatedAgents).Count -eq 3) 'Grouping changed parent data or discarded its related agent records.'
}
$script:resolvedLanguage='en'
$countLinks=@{};$countLinks[$p]=[PSCustomObject]@{IsRoot=$true};$countInputs=@($parent)
for($index=0;$index -lt 24;$index++){
 $countId='30000000-0000-0000-0000-{0:D12}' -f $index
 $countLinks[$countId]=[PSCustomObject]@{ParentThreadId=$p};$countInputs+=@(Task $countId ('Agent '+$index))
}
foreach($expectedCount in @(0,1,2,24,1,0)){
 for($index=1;$index -lt $countInputs.Count;$index++){$countInputs[$index].Active=($index -le $expectedCount)}
 $countCard=@(Group-CodexTasks $countInputs $countLinks $titles)
 Require ($countCard.Count -eq 1 -and [int](Prop $countCard[0] 'RelatedAgentCount' 0) -eq $expectedCount) 'Changing the number of running agents produced the wrong group count.'
 $suffix=Localized-TaskTitle $countCard[0] -SuffixOnly
 if($expectedCount -eq 0){Require (-not $suffix -and -not (Related-AgentActionText $countCard[0])) 'A zero agent count produced a visible label.'}
 else{Require ($suffix -match ('\('+ $expectedCount+' agents?\)') -and (Related-AgentCountAtStep $countCard[0])) 'A running agent count lost its label or active-step placement.'}
}
$genericParent=$parent.PSObject.Copy();$genericParent.Title='Generic task';$genericParent.TitleGenerated=$true
$resolvedTitle=@(Group-CodexTasks @($genericParent,$first) $links $titles)
Require ($resolvedTitle.Count -eq 1 -and $resolvedTitle[0].Title -ceq 'Parent' -and -not $resolvedTitle[0].TitleGenerated) 'The verified parent title was lost during grouping.'
$unknownTitle=@(Group-CodexTasks @($genericParent,$first) $links @{})
Require ($unknownTitle.Count -eq 1 -and $unknownTitle[0].Title -ceq 'Generic task' -and $unknownTitle[0].TitleGenerated) 'A parent title was invented.'
$known=[PSCustomObject]@{Id=$p;Title='Known parent';TitleGenerated=$false;ActivityPath='C:\fixture\one';ActivityIdentity='identity-one'}
$pending=[PSCustomObject]@{Id=$p;Title='Generic task';TitleGenerated=$true;ActivityPath='C:\fixture\one';ActivityIdentity='identity-one'}
Preserve-CodexTitle $pending $known
Require ($pending.Title -ceq 'Known parent' -and -not $pending.TitleGenerated) 'A previously verified title was lost during a temporary read.'
$differentIdentity=[PSCustomObject]@{Id=$p;Title='Generic task';TitleGenerated=$true;ActivityPath='C:\fixture\one';ActivityIdentity='identity-two'}
Preserve-CodexTitle $differentIdentity $known
Require ($differentIdentity.TitleGenerated -and $differentIdentity.Title -ceq 'Generic task') 'A title crossed a changed source identity.'
$through='10000000-0000-0000-0000-000000000006';$links[$through]=[PSCustomObject]@{ParentThreadId=$done}
$throughCompleted=@(Group-CodexTasks @($parent,$first,$finished,(Task $through 'Descendant' $true)) $links $titles)
Require ($throughCompleted.Count -eq 1 -and $throughCompleted[0].RelatedAgentCount -eq 2) 'A completed intermediate agent hid its observed descendant or was counted itself.'
$idleIntermediate=$first.PSObject.Copy();$idleIntermediate.Active=$false;$idleIntermediate|Add-Member NoteProperty AgentTurnInactive $true
$workingGrandchild=Task $grand 'Working grandchild' $true
$idleChain=@(Group-CodexTasks @($parent,$idleIntermediate,$workingGrandchild) $links $titles)
Require ($idleChain.Count -eq 1 -and $idleChain[0].Id -ceq $p -and $idleChain[0].RelatedAgentCount -eq 1 -and
 @($idleChain[0].RelatedAgentIds).Count -eq 1 -and $idleChain[0].RelatedAgentIds[0] -ceq $grand) 'An idle intermediate was counted or detached its working grandchild.'
$withoutWorking=@(Group-CodexTasks @($parent,$idleIntermediate) $links $titles)
Require ($withoutWorking.Count -eq 1 -and $withoutWorking[0].Id -ceq $p -and $withoutWorking[0].RelatedAgentCount -eq 0 -and
 @($withoutWorking[0].RelatedAgents).Count -eq 0) 'An idle assistant remained in its active parent count or appeared separately.'
$orphanIdle=@(Group-CodexTasks @($idleIntermediate) $links $titles)
Require ($orphanIdle.Count -eq 0) 'An idle child created a synthetic parent when the parent was absent.'
$orphanActiveDescendant=@(Group-CodexTasks @($idleIntermediate,$workingGrandchild) $links $titles)
Require ($orphanActiveDescendant.Count -eq 1 -and $orphanActiveDescendant[0].Id -ceq $p -and
 $orphanActiveDescendant[0].RelatedAgentCount -eq 1 -and $orphanActiveDescendant[0].RelatedAgentIds[0] -ceq $grand) 'An active descendant lost its missing root through an idle intermediate.'
$retainedWorking=$workingGrandchild.PSObject.Copy();$retainedWorking.Active=$false;$retainedWorking|Add-Member NoteProperty AgentLastKnownActive $true
$partialOrphan=@(Group-CodexTasks @($idleIntermediate,$retainedWorking) $links $titles)
Require ($partialOrphan.Count -eq 1 -and $partialOrphan[0].Id -ceq $p -and $partialOrphan[0].RelatedAgentCount -eq 1) 'A previously working descendant disappeared during a temporary source failure.'
$newerStart=$idleIntermediate.PSObject.Copy();$newerStart.Active=$true
$recoveredAssistant=@(Group-CodexTasks @($parent,$newerStart) $links $titles)
Require ($recoveredAssistant.Count -eq 1 -and $recoveredAssistant[0].RelatedAgentCount -eq 1) 'A newer active assistant was hidden by a stale idle marker.'
$script:taskPriority=@{};$script:taskPriorityCounter=0;$script:monitorStartedUtc=[DateTime]::UtcNow.AddMinutes(-1)
$other=Task '90000000-0000-0000-0000-000000000001' 'Other task' $true
$selected=Prioritize-Tasks @($other,$grouped[0]) @($first,$other) $c1
Require ($selected.SelectedId -ceq $p) 'A selected child did not transfer selection to its parent group.'
$firstFingerprint=Related-AgentFingerprint $grouped[0]
$grouped[0].RelatedAgents[0].Activity='A newer observed action'
Require ((Related-AgentFingerprint $grouped[0]) -cne $firstFingerprint) 'Changing a related agent action did not invalidate the display fingerprint.'
$lastFingerprint=Related-AgentFingerprint $grouped[0]
$grouped[0].RelatedAgents[0]|Add-Member NoteProperty ActivityIsLast $true -Force
Require ((Related-AgentFingerprint $grouped[0]) -cne $lastFingerprint) 'Marking a related action as last did not invalidate the display fingerprint.'
$warningA=[PSCustomObject]@{Warning=$true;WarningId='aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa';Dismissed=$false;Threshold=5;WindowMinutes=10;VerifiedSource=$false}
$warningB=$warningA.PSObject.Copy();$warningB.WarningId='bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb'
Require ((Loop-VisualFingerprint $warningA) -cne (Loop-VisualFingerprint $warningB)) 'A new task warning did not invalidate its display fingerprint.'
$fingerprintAgent=Task 'agent-fingerprint' 'Agent' $true
$fingerprintParent=$parent.PSObject.Copy();$fingerprintParent|Add-Member NoteProperty RelatedAgents @($fingerprintAgent) -Force
$script:diagnosticRuntime=[PSCustomObject]@{LoopStates=@{}}
$script:diagnosticRuntime.LoopStates['codex:agent-fingerprint']=$warningA
$warningAgentFingerprint=Related-AgentFingerprint $fingerprintParent
$script:diagnosticRuntime.LoopStates['codex:agent-fingerprint']=$warningB
Require ((Related-AgentFingerprint $fingerprintParent) -cne $warningAgentFingerprint) 'A new agent warning did not invalidate its display fingerprint.'
$secondFingerprintAgent=Task 'agent-second' 'Second agent' $true
$fingerprintParent.RelatedAgents=@($secondFingerprintAgent,$fingerprintAgent)
$script:diagnosticRuntime.LoopStates['codex:agent-fingerprint']=$warningA
$script:diagnosticRuntime.LoopStates['codex:agent-second']=$warningB
Require ([object]::ReferenceEquals((Get-TaskOrAgentLoopWarning $fingerprintParent),$warningA)) 'A child-only loop did not reach the parent task or used an unstable agent order.'
$fingerprintParent.RelatedAgents=@($fingerprintAgent,$secondFingerprintAgent)
Require ([object]::ReferenceEquals((Get-TaskOrAgentLoopWarning $fingerprintParent),$warningA)) 'Reordering agents changed the selected compact warning.'
$warningA.Warning=$false
Require ([object]::ReferenceEquals((Get-TaskOrAgentLoopWarning $fingerprintParent),$warningB)) 'Resolving one child warning hid the remaining one.'
$rootWarning=$warningA.PSObject.Copy();$rootWarning.Warning=$true;$rootWarning.WarningId='cccccccccccccccccccccccccccccccc'
$script:diagnosticRuntime.LoopStates['codex:'+$fingerprintParent.Id]=$rootWarning
Require ([object]::ReferenceEquals((Get-TaskOrAgentLoopWarning $fingerprintParent),$rootWarning)) 'The task warning did not retain priority over child warnings.'
$script:diagnosticRuntime=$null
$unconfirmed=-join @(1057,1090,1072,1090,1091,1089,32,1085,1077,32,1087,1086,1076,1090,1074,1077,1088,1078,1076,1105,1085|ForEach-Object {[char]$_})
$started=[PSCustomObject]@{Active=$false;Paused=$false;Status=$unconfirmed;StartKey='turn:started'}
$notStarted=[PSCustomObject]@{Active=$false;Paused=$false;Status=$unconfirmed;StartKey=''}
Require ((Task-VisualActive $started) -and -not (Task-VisualActive $notStarted)) 'A started and an unobserved task were not distinguished.'
Require ((Source-WarningText @('Codex') @() @() $true) -ceq '' -and (Source-WarningText @('Codex') @() @('Codex') $false)) 'An ordinary coverage limitation or a real read error was misreported.'
$codexReadFailure=Source-WarningGroups @('Codex') @() @('Codex') $false $true
$codexCoverage=Source-WarningGroups @('Codex') @() @() $true $true
Require (@($codexReadFailure.Data) -ccontains 'Codex' -and @($codexCoverage.Full).Count -eq 0 -and @($codexCoverage.Data).Count -eq 0) 'Compact mode hid an actual Codex read failure or displayed a generic coverage limitation.'
$neutral=[Text.Encoding]::UTF8.GetString([Convert]::FromBase64String('0J3QtdGCINC+0YLQvtCx0YDQsNC20LDQtdC80YvRhSDQt9Cw0LTQsNGH'))
$confirmedEmpty=[Text.Encoding]::UTF8.GetString([Convert]::FromBase64String('0JDQutGC0LjQstC90YvRhSDQt9Cw0LTQsNGHINGB0LXQudGH0LDRgSDQvdC10YI='))
Require ((Source-EmptyText $true) -ceq $neutral -and (Source-EmptyText $false) -ceq $confirmedEmpty) 'A limited-coverage empty list made an unverified empty-state claim.'
$lastPrefix=-join @(1055,1086,1089,1083,1077,1076,1085,1077,1077,58,32|ForEach-Object {[char]$_})
$unknownAction=[PSCustomObject]@{Provider='codex';Status=$unconfirmed;Active=$false;Paused=$false;ActivityObserved=$true;Activity='Observed action'}
$activeAction=[PSCustomObject]@{Provider='codex';Status='running';Active=$true;Paused=$false;ActivityObserved=$false;Activity='Current action'}
Require ((Related-AgentActivity $unknownAction $true) -ceq '' -and
 (Related-AgentActivity $unknownAction $false) -ceq '' -and
 (Related-AgentActivity $activeAction $true) -ceq 'Current action') 'Mixed current and unconfirmed agent actions were labelled incorrectly.'
$unknownAction.ActivityObserved=$false;$unknownAction.Activity=$unconfirmed
Require ((Related-AgentActivity $unknownAction $false) -ceq '') 'An unknown agent was given a current action.'
$activeAgent=Task $c1 'Active agent' $true
$pausedAgent=Task $c2 'Paused agent';$pausedAgent.Paused=$true;$pausedAgent.Status='paused'
$mixedKnown=@(Group-CodexTasks @($parent,$activeAgent,$pausedAgent) $links $titles)
Require ($mixedKnown.Count -eq 1 -and $mixedKnown[0].RelatedAgentCount -eq 1 -and -not $mixedKnown[0].RelatedAgentsUnconfirmed) 'A paused agent was counted or a running agent was marked unconfirmed.'
$mixedMissingParent=@(Group-CodexTasks @($activeAgent,$pausedAgent) $links $titles)
Require ($mixedMissingParent.Count -eq 1 -and $mixedMissingParent[0].RelatedAgentCount -eq 1 -and -not $mixedMissingParent[0].Active -and -not $mixedMissingParent[0].RelatedAgentsUnconfirmed) 'An unknown parent or paused agent changed the working count.'
$unknownNested=$nested.PSObject.Copy();$unknownNested.Active=$false;$unknownNested|Add-Member NoteProperty AgentLastKnownActive $true
$mixedUnknown=@(Group-CodexTasks @($parent,$activeAgent,$pausedAgent,$unknownNested) $links $titles)
Require ($mixedUnknown.Count -eq 1 -and $mixedUnknown[0].RelatedAgentsUnconfirmed) 'An actually unknown agent did not mark the group unconfirmed.'
$script:resolvedLanguage='en'
Require ((Localized-TaskTitle $grouped[0]) -ceq 'Parent (3 agents)' -and (Related-AgentStatus $grouped[0]) -ceq '') 'The English count or agent status is incorrect.'
Require ((Related-AgentActionText $grouped[0]) -ceq '3 agents working') 'The English step action is incorrect.'
Require (Related-AgentCountAtStep $grouped[0]) 'The count was not assigned to the active plan step.'
$betweenSteps=$grouped[0].PSObject.Copy();$betweenSteps.Steps=@([PSCustomObject]@{status='done'},[PSCustomObject]@{status='pending'})
Require (-not (Related-AgentCountAtStep $betweenSteps)) 'The count was assigned to a non-active step.'
$uncertainPlan=$grouped[0].PSObject.Copy();$uncertainPlan.PlanConfirmed=$false
Require (-not (Related-AgentCountAtStep $uncertainPlan)) 'The count was assigned to an unconfirmed step.'
foreach($count in @(0,1,2,4)){
 foreach($hasWarning in @($false,$true)){
  Require ((Compact-Height $count $hasWarning $hasWarning $hasWarning) -eq 197) 'Compact height changed with task count or warnings.'
 }
}
$single=$grouped[0].PSObject.Copy();$single.RelatedAgentCount=1
Require ((Localized-TaskTitle $single) -ceq 'Parent (1 agent)') 'English singular is incorrect.'
Require ((Related-AgentActionText $single) -ceq '1 agent working') 'The English singular step action is incorrect.'
$script:resolvedLanguage='ru'
$agent=-join @(1072,1075,1077,1085,1090|ForEach-Object {[char]$_})
$agentsFew=$agent+([char]1072);$agentsMany=$agent+([char]1086)+([char]1074)
$singularVerb=-join @(1056,1072,1073,1086,1090,1072,1077,1090|ForEach-Object {[char]$_})
$pluralVerb=-join @(1056,1072,1073,1086,1090,1072,1102,1090|ForEach-Object {[char]$_})
foreach($entry in @(@(1,$agent),@(2,$agentsFew),@(5,$agentsMany),@(11,$agentsMany),@(21,$agent),@(22,$agentsFew))){
 $sample=$grouped[0].PSObject.Copy();$sample.RelatedAgentCount=$entry[0];$sample.RelatedAgentsUnconfirmed=$false
 Require ((Localized-TaskTitle $sample) -ceq ('Parent ('+$entry[0]+' '+$entry[1]+')')) 'Russian agent count inflection is incorrect.'
 $verb=if($entry[0] -in @(1,21)){$singularVerb}else{$pluralVerb}
 Require ((Related-AgentActionText $sample) -ceq ($verb+' '+$entry[0]+' '+$entry[1])) 'Russian agent action inflection is incorrect.'
}
$missing=@(Group-CodexTasks @($activeAgent,$nested) $links $titles)
Require ($missing.Count -eq 1 -and $missing[0].Id -ceq $p -and $missing[0].Title -ceq 'Parent' -and
 -not $missing[0].Active -and $missing[0].RelatedAgentCount -eq 2 -and $null -eq $missing[0].Progress) 'A missing parent was attributed an active state or lost its verified title.'
$guardianTitles=@{};$guardianTitles[$p]='Guardian review'
$guardian=@(Group-CodexTasks @($activeAgent,$nested) $links $guardianTitles)
Require ($guardian.Count -eq 0) 'An internal Guardian title produced a generic task card.'
$otherParent='20000000-0000-0000-0000-000000000001';$otherChild='20000000-0000-0000-0000-000000000002'
$links[$otherParent]=[PSCustomObject]@{IsRoot=$true};$links[$otherChild]=[PSCustomObject]@{ParentThreadId=$otherParent};$titles[$otherParent]='Parent'
$different=@(Group-CodexTasks @($parent,$first,(Task $otherParent 'Parent' $true),(Task $otherChild 'Other' $true)) $links $titles)
Require ($different.Count -eq 2 -and @($different|Where-Object RelatedAgentCount -eq 1).Count -eq 2) 'Unrelated parents were merged by matching title.'
$cloud=Task $p 'Cloud title' $false 'codex' 'Codex Cloud';$claude=Task $p 'Claude title' $false 'claude' 'Claude Code'
$isolated=@(Group-CodexTasks @($parent,$first,$cloud,$claude) $links $titles)
Require ($isolated.Count -eq 3 -and @($isolated|Where-Object Source -eq 'Codex Cloud').Count -eq 1 -and
 @($isolated|Where-Object Provider -eq 'claude').Count -eq 1) 'Another provider or cloud task was absorbed.'
$cycleA='30000000-0000-0000-0000-000000000001';$cycleB='30000000-0000-0000-0000-000000000002';$desc='30000000-0000-0000-0000-000000000003'
$cycle=@{};$cycle[$cycleA]=[PSCustomObject]@{ParentThreadId=$cycleB};$cycle[$cycleB]=[PSCustomObject]@{ParentThreadId=$cycleA};$cycle[$desc]=[PSCustomObject]@{ParentThreadId=$cycleA}
$cycleResult=@(Group-CodexTasks @((Task $cycleA 'A'),(Task $cycleB 'B'),(Task $desc 'C')) $cycle @{})
Require ($cycleResult.Count -eq 3 -and @($cycleResult|Where-Object {$null -ne $_.PSObject.Properties['RelatedAgentCount']}).Count -eq 0) 'A cycle hid a descendant.'
$conflict=@{};$conflict[$cycleA]=[PSCustomObject]@{Conflict=$true};$conflict[$desc]=[PSCustomObject]@{ParentThreadId=$cycleA}
$conflictResult=@(Group-CodexTasks @((Task $cycleA 'A'),(Task $desc 'C')) $conflict @{})
Require ($conflictResult.Count -eq 2) 'An invalid link hid a descendant.'
$identified=Task $desc 'Parent (agent Example)' $true
$identified|Add-Member NoteProperty AgentNickname 'Example'
$unrelated=Task '80000000-0000-0000-0000-000000000001' 'Unrelated active chat' $true
$conflictedRoot=Task $cycleA 'Parent' $true
$hiddenAssistant=@(Group-CodexTasks @($conflictedRoot,$identified,$unrelated) $conflict @{})
Require ($hiddenAssistant.Count -eq 2 -and @($hiddenAssistant|Where-Object Id -ceq $cycleA).Count -eq 1 -and
 @($hiddenAssistant|Where-Object Id -ceq $unrelated.Id).Count -eq 1 -and @($hiddenAssistant|Where-Object Id -ceq $desc).Count -eq 0) 'An identified assistant appeared as a separate task or an active chat disappeared when the root proof conflicted.'
$finishedRoot=@{};$finishedRoot[$cycleA]=$true
Require (@(Group-CodexTasks @($identified) $conflict @{} $finishedRoot).Count -eq 0) 'An identified assistant remained as a separate task after a parent ending.'
$noRoot=@(Group-CodexTasks @($identified,$unrelated) @{} @{})
Require ($noRoot.Count -eq 1 -and $noRoot[0].Id -ceq $unrelated.Id) 'An identified assistant was exposed alone when the root relationship was unavailable.'
$incomplete=@{};$incomplete[$grand]=[PSCustomObject]@{ParentThreadId=$c1}
$incompleteTitles=@{};$incompleteTitles[$c1]='Missing intermediate'
$unresolved=@(Group-CodexTasks @($nested) $incomplete $incompleteTitles)
Require ($unresolved.Count -eq 1 -and $unresolved[0].Id -ceq $grand -and $null -eq $unresolved[0].PSObject.Properties['RelatedAgentCount']) 'An incomplete chain replaced the descendant with an unverified ancestor.'
$visibleIncomplete=@(Group-CodexTasks @($first,$nested) $incomplete $incompleteTitles)
Require ($visibleIncomplete.Count -eq 2 -and @($visibleIncomplete|Where-Object Id -eq $c1).Count -eq 1 -and @($visibleIncomplete|Where-Object Id -eq $grand).Count -eq 1 -and
 @($visibleIncomplete|Where-Object {$null -ne $_.PSObject.Properties['RelatedAgentCount']}).Count -eq 0) 'A visible intermediate with missing metadata absorbed its descendant.'
$knownAssistant=Task $grand 'Parent (agent Curie)' $true
$knownAssistant|Add-Member NoteProperty AgentNickname 'Curie'
$unknownKind=Task $c1 'Unclassified task' $true
$visibleCompact=@(Compact-VisibleTasks @($parent,$knownAssistant,$unknownKind))
Require ($visibleCompact.Count -eq 2 -and @($visibleCompact|Where-Object Id -ceq $grand).Count -eq 0 -and
 @($visibleCompact|Where-Object Id -ceq $p).Count -eq 1 -and @($visibleCompact|Where-Object Id -ceq $c1).Count -eq 1) 'Compact view did not hide only the verified agent.'
$claudeTask=Task 'claude-1' 'Claude task' $true 'claude'
$onlyClaude=@(Compact-VisibleTasks @($claudeTask,$knownAssistant))
Require (-not (Compact-ShowProviderLabels $onlyClaude) -and (Compact-ShowProviderLabels @(Compact-VisibleTasks @($claudeTask,$parent,$knownAssistant)))) 'Hidden agents incorrectly affected compact source labels.'
Require ((Compact-HasHiddenAgentTasks @($knownAssistant)) -and -not (Compact-HasHiddenAgentTasks @($unknownKind))) 'A hidden assistant could be mistaken for proof that no task exists.'
$stressTasks=New-Object 'Collections.Generic.List[object]';$stressLinks=@{};$stressTitles=@{}
for($i=0;$i -lt 128;$i++){
 $root='40000000-0000-0000-0000-{0:D12}' -f $i;$stressTasks.Add((Task $root 'Parent' $true));$stressTitles[$root]='Parent'
 $stressLinks[$root]=[PSCustomObject]@{IsRoot=$true}
 for($j=0;$j -lt 3;$j++){$id='50000000-0000-0000-0000-{0:D12}' -f ($i*3+$j);$stressTasks.Add((Task $id 'Child' $true));$stressLinks[$id]=[PSCustomObject]@{ParentThreadId=$root}}
}
$times=New-Object 'Collections.Generic.List[long]'
foreach($pass in 1..5){
 $clock=[Diagnostics.Stopwatch]::StartNew();$stress=@(Group-CodexTasks $stressTasks.ToArray() $stressLinks $stressTitles);$clock.Stop();$times.Add($clock.ElapsedMilliseconds)
 Require ($stress.Count -eq 128 -and $clock.ElapsedMilliseconds -lt 3000) 'Grouping many tasks exceeded the synthetic responsiveness limit.'
}
$max=($times|Measure-Object -Maximum).Maximum
$chainTasks=New-Object 'Collections.Generic.List[object]';$chainLinks=@{};$chainTitles=@{};$prior=''
for($i=0;$i -lt 257;$i++){
 $id='70000000-0000-0000-0000-{0:D12}' -f $i
 $chainTasks.Add((Task $id 'Chain' $true))
 if($prior){$chainLinks[$id]=[PSCustomObject]@{ParentThreadId=$prior}}else{$chainTitles[$id]='Chain';$chainLinks[$id]=[PSCustomObject]@{IsRoot=$true}}
 $prior=$id
}
$clock.Restart();$chain=@(Group-CodexTasks $chainTasks.ToArray() $chainLinks $chainTitles);$clock.Stop()
Require ($chain.Count -eq 1 -and $chain[0].RelatedAgentCount -eq 256 -and $clock.ElapsedMilliseconds -lt 1000) 'A deep chain was slow or grouped incorrectly.'
Write-Output ('Codex grouping: verified chains, missing parents, cycles, other sources, translations; 512-task max '+$max+' ms, 257-deep chain '+$clock.ElapsedMilliseconds+' ms.')
'@
& ([scriptblock]::Create(($definitions -join "`n")+"`n"+$checks))
