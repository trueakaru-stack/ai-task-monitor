$ErrorActionPreference='Stop'
. (Join-Path $PSScriptRoot 'Enter-SyntheticTestProcess.ps1')
$fixture=Enter-SyntheticTestProcess 'codex-start-plan' $PSCommandPath
$source=Join-Path $PSScriptRoot '..\app\CodexProgress.ps1'
Add-Type -Path (Join-Path $PSScriptRoot '..\app\CodexRecentEventObserver.cs') -ErrorAction Stop
$tokens=$null;$errors=$null;$ast=[Management.Automation.Language.Parser]::ParseFile($source,[ref]$tokens,[ref]$errors)
if($errors.Count){throw 'The application source did not parse.'}
$names=@('Prop','Lock-State','Find-PriorLifecycle','Read-TailText','Thread-State','Codex-Uncertain','Update-CodexRolloutPaths','Test-CodexBenignTokenSuffix','Confirm-CodexTerminal','Session-File','Codex-Plan','Codex-Activity','Codex-ObservedActivity','Plan-Progress','Related-AgentCountAtStep','Group-CodexTasks','Codex-Tasks','Unconfirmed-Tasks','Preserve-CodexTitle','Source-Snapshot')
$definitions=foreach($name in $names){
 $node=$ast.Find({param($item) $item -is [Management.Automation.Language.FunctionDefinitionAst] -and $item.Name -eq $name},$true)
 if($null -eq $node){throw "Missing function: $name"};$node.Extent.Text
}
$checks=@'
function Require([bool]$condition,[string]$message){if(-not $condition){throw $message}}
function Codex-IndexCandidates{return @($script:fixtureSessions)}
function Codex-UnindexedCandidates([bool]$HasIndexedHistory){$script:codexDiscoveryFailed=$false;return @()}
function Manual-Tasks($sessions){return @{}}
function Codex-LastAgentActivity([string]$id,[string]$key,[string]$path,[string]$identity,$version){return ''}
function Claude-ConnectionState{return 'disconnected'}
function Write-Record([string]$path,$value){[IO.File]::AppendAllText($path,(($value|ConvertTo-Json -Compress -Depth 12)+"`n"),[Text.UTF8Encoding]::new($false))}
function Event([string]$path,[string]$type,[string]$turn){Write-Record $path @{timestamp=[DateTime]::UtcNow.ToString('o');type='event_msg';payload=@{type=$type;turn_id=$turn}}}
function Plan([string]$path,$steps){$inputText=@{plan=$steps}|ConvertTo-Json -Compress -Depth 8;Write-Record $path @{type='response_item';payload=@{type='function_call';name='update_plan';arguments=$inputText}}}
$fixture=$args[0];$codexHome=$fixture;$sessionIndex=Join-Path $fixture 'session_index.jsonl';$ClaudeEventFile=''
[IO.File]::WriteAllText($sessionIndex,'')
$sessionsDirectory=Join-Path $fixture 'sessions';$lockDirectory=Join-Path $fixture 'thread-writer-locks'
[void][IO.Directory]::CreateDirectory($sessionsDirectory);[void][IO.Directory]::CreateDirectory($lockDirectory)
$parent='10000000-0000-0000-0000-000000000001';$child='10000000-0000-0000-0000-000000000002'
$parentPath=Join-Path $sessionsDirectory ($parent+'.jsonl');$childPath=Join-Path $sessionsDirectory ($child+'.jsonl')
foreach($id in @($parent,$child)){$path=if($id -ceq $parent){$parentPath}else{$childPath};Write-Record $path @{type='session_meta';payload=@{id=$id;source='synthetic'}};[IO.File]::WriteAllText((Join-Path $lockDirectory ($id+'.lock')),'')}
$identities=@{};foreach($id in @($parent,$child)){$path=if($id -ceq $parent){$parentPath}else{$childPath};$identities[$id]=[AITaskMonitor.CodexObservation.CodexRecentEventObserver]::CaptureHeaderIdentity($path,$id);Require ([bool]$identities[$id]) 'Could not validate a synthetic source identity.'}
Event $parentPath 'task_started' 'root-turn-1'
Plan $parentPath @(@{step='Prepare';status='completed'},@{step='Review';status='in_progress'})
Event $childPath 'task_started' 'assistant-turn-1'
$script:fixtureSessions=@([PSCustomObject]@{id=$parent;thread_name='Parent chat';updated_at='r1'},[PSCustomObject]@{id=$child;thread_name='Assistant';updated_at='r1'})
$paths=@{};$paths[$parent]=$parentPath;$paths[$child]=$childPath
$references=@{};$references[$parent]=[PSCustomObject]@{IsRoot=$true;IdentityToken=$identities[$parent]}
$edge=[PSCustomObject]@{ParentThreadId=$parent;AgentNickname='Example';IdentityToken=$identities[$child];EdgeStatus='open'};$references[$child]=$edge
$ticks=@{};$ticks[$parent]=[Diagnostics.Stopwatch]::GetTimestamp();$ticks[$child]=[Diagnostics.Stopwatch]::GetTimestamp()
$script:fixtureSnapshot=[PSCustomObject]@{Paths=$paths;CheckedTicks=$ticks;ParentReferences=$references}
$script:codexRolloutReader=[PSCustomObject]@{}
$script:codexRolloutReader|Add-Member ScriptMethod Snapshot {param($fixtureHome,$ids,$revisions) return $script:fixtureSnapshot}
$script:codexRolloutReader|Add-Member ScriptMethod RefreshSoon {param($id)}
$script:codexRecentEventObserver=[PSCustomObject]@{Identities=$identities}
$script:codexRecentEventObserver|Add-Member ScriptMethod Snapshot {param($id,$path) return [PSCustomObject]@{BaselineReady=$true;IdentityToken=$this.Identities[$id];HasEvent=$false}}
$script:codexRootEvidenceReader=[PSCustomObject]@{}
$script:codexRootEvidenceReader|Add-Member ScriptMethod Snapshot {param($id,$path,$identity) return [PSCustomObject]@{Complete=$true;RootsAgree=$true}}
$script:sessionDiscovery=@{Gate=[object]::new();Files=@{};DatedMisses=@{};RolloutMisses=@{};IndexVersions=@{};RetrySeconds=5;HotUntilTicks=0}
$script:sessionDates=@{};$script:unindexedPaths=@{};$script:lifecycleState=@{};$script:planCache=@{};$script:planConfirmations=@{};$script:observedCodex=@{}
$script:codexRolloutPaths=@{};$script:codexObservedStarts=@{};$script:codexTerminalChecks=@{};$script:codexRolloutSnapshot=$null
$script:monitorStartedUtc=[DateTime]::UtcNow.AddSeconds(-10);$script:lastCodexTasks=@();$script:lastClaudeTasks=@();$script:resolvedLanguage='ru'
$script:codexCloudModulesAvailable=$false;$script:externalProviderModulesAvailable=$false
$view=Source-Snapshot
Require (@($view.Tasks).Count -eq 1 -and $view.Tasks[0].Id -ceq $parent -and $view.Tasks[0].Active -and $view.Tasks[0].PlanConfirmed -and $view.Tasks[0].RelatedAgentCount -eq 1 -and (Related-AgentCountAtStep $view.Tasks[0]) -and $view.Tasks[0].Progress -eq 50) 'A start, current complete plan and open agent did not produce one active planned card.'
Require (-not $view.Tasks[0].Activity -and -not $view.Tasks[0].ActivityObserved) 'Past or unknown operations were presented as current.'
Event $parentPath 'task_complete' 'different-old-turn'
$view=Source-Snapshot
Require (@($view.Tasks).Count -eq 1 -and $view.Tasks[0].Active -and $view.Tasks[0].StartKey -ceq 'turn:root-turn-1') 'Another turn completion stopped the current task.'
Event $childPath 'task_complete' 'assistant-turn-1'
$view=Source-Snapshot
Require (@($view.Tasks).Count -eq 1 -and $view.Tasks[0].RelatedAgentCount -eq 1 -and (Related-AgentCountAtStep $view.Tasks[0])) 'An unverified assistant ending changed the count.'
$ticks[$child]=[Diagnostics.Stopwatch]::GetTimestamp()
$view=Source-Snapshot
Require (@($view.Tasks).Count -eq 1 -and $view.Tasks[0].Active -and [int](Prop $view.Tasks[0] 'RelatedAgentCount' 0) -eq 0) 'A verified assistant ending did not remove its working count.'
Event $parentPath 'task_complete' 'root-turn-1'
$null=Source-Snapshot
$ticks[$parent]=[Diagnostics.Stopwatch]::GetTimestamp()
$view=Source-Snapshot
Require (@($view.Tasks).Count -eq 0) 'A completed parent was revived by its open assistant.'
Event $parentPath 'task_started' 'root-turn-2'
Plan $parentPath @(@{step='New work';status='in_progress'})
$view=Source-Snapshot
Require (@($view.Tasks).Count -eq 1 -and $view.Tasks[0].Active -and $view.Tasks[0].StartKey -ceq 'turn:root-turn-2' -and $view.Tasks[0].PlanConfirmed) 'A new root turn was hidden by the preceding completion.'
Require ([int](Prop $view.Tasks[0] 'RelatedAgentCount' 0) -eq 0 -and -not (Related-AgentCountAtStep $view.Tasks[0])) 'The completed assistant reappeared in a new root turn.'
Event $childPath 'task_started' 'assistant-turn-2'
$view=Source-Snapshot
Require (@($view.Tasks).Count -eq 1 -and $view.Tasks[0].Active -and $view.Tasks[0].RelatedAgentCount -eq 1 -and (Related-AgentCountAtStep $view.Tasks[0])) 'The restarted assistant did not return to the active step.'
Event $childPath 'task_complete' 'assistant-turn-2'
$null=Source-Snapshot
$ticks[$child]=[Diagnostics.Stopwatch]::GetTimestamp()
$view=Source-Snapshot
Require (@($view.Tasks).Count -eq 1 -and $view.Tasks[0].Active -and [int](Prop $view.Tasks[0] 'RelatedAgentCount' 0) -eq 0) 'The second verified assistant ending did not remove its working count.'
$edge.EdgeStatus='closed';$view=Source-Snapshot
Require (@($view.Tasks).Count -eq 1 -and $view.Tasks[0].Active -and [int](Prop $view.Tasks[0] 'RelatedAgentCount' 0) -eq 0) 'Explicit assistant closure did not update the count.'
Event $parentPath 'task_started' 'root-turn-3'
Plan $parentPath @(@{step='Known';status='in_progress'},@{step='Invalid';status='unexpected'})
$view=Source-Snapshot
Require (@($view.Tasks).Count -eq 1 -and $view.Tasks[0].Active -and -not $view.Tasks[0].PlanConfirmed -and $null -eq $view.Tasks[0].Progress) 'A partial malformed plan was presented as complete.'
Event $parentPath 'task_complete' 'root-turn-3'
$edge.EdgeStatus='open';$script:lastCodexTasks=@();$script:codexObservedStarts=@{};$script:codexTerminalChecks=@{};$script:observedCodex=@{};$script:lifecycleState=@{};$script:planCache=@{};$script:codexVerifiedGroups=@{}
$ticks[$parent]=[Diagnostics.Stopwatch]::GetTimestamp()
$null=Source-Snapshot
$ticks[$parent]=[Diagnostics.Stopwatch]::GetTimestamp()
$ticks[$child]=[Diagnostics.Stopwatch]::GetTimestamp()
$cold=Source-Snapshot
Require (@($cold.Tasks).Count -eq 0) 'A cold-start completed parent was revived by its open assistant.'
Event $parentPath 'task_started' 'root-turn-4'
Plan $parentPath @(@{step='Latest work';status='in_progress'})
$coldRestart=Source-Snapshot
Require (@($coldRestart.Tasks).Count -eq 1 -and $coldRestart.Tasks[0].Active -and $coldRestart.Tasks[0].StartKey -ceq 'turn:root-turn-4') 'A new root turn after a cold-start completion was hidden.'
Require ([int](Prop $coldRestart.Tasks[0] 'RelatedAgentCount' 0) -eq 0) 'An already completed assistant was counted after cold-start recovery.'
Event $parentPath 'task_complete' 'root-turn-3'
$wrongEnd=Source-Snapshot
Require (@($wrongEnd.Tasks).Count -eq 1 -and $wrongEnd.Tasks[0].Active -and $wrongEnd.Tasks[0].StartKey -ceq 'turn:root-turn-4') 'An old completion hid the new active turn after cold start.'
Event $childPath 'task_started' 'assistant-turn-3'
$restartedAssistant=Source-Snapshot
Require (@($restartedAssistant.Tasks).Count -eq 1 -and $restartedAssistant.Tasks[0].Active -and
 [int](Prop $restartedAssistant.Tasks[0] 'RelatedAgentCount' 0) -eq 1 -and (Related-AgentCountAtStep $restartedAssistant.Tasks[0])) 'A restarted assistant was not counted after cold-start recovery.'
$edge.EdgeStatus='closed';$closed=Source-Snapshot
Require (@($closed.Tasks).Count -eq 1 -and $closed.Tasks[0].Active -and [int](Prop $closed.Tasks[0] 'RelatedAgentCount' 0) -eq 0) 'Explicit assistant closure failed after cold-start recovery.'
Write-Output 'Synthetic source pipeline: start, plan, assistant, finish, restart, cold-start completion, explicit close and incomplete plan passed.'
'@
& ([scriptblock]::Create(($definitions -join "`n")+"`n"+$checks)) $fixture
