$ErrorActionPreference='Stop'
$source=Join-Path $PSScriptRoot '..\app\CodexProgress.ps1'
$tokens=$null;$errors=$null
$ast=[Management.Automation.Language.Parser]::ParseFile($source,[ref]$tokens,[ref]$errors)
if($errors.Count){throw 'Application source could not be parsed.'}
$definitions=foreach($name in @('Prop','Codex-Tasks','Group-CodexTasks','Unconfirmed-Tasks')){
 $node=$ast.Find({param($item) $item -is [Management.Automation.Language.FunctionDefinitionAst] -and $item.Name -eq $name},$true)
 if($null -eq $node){throw "Missing function: $name"};$node.Extent.Text
}
$checks=@'
function Require([bool]$value,[string]$message){if(-not $value){throw $message}}
function Test-Path {param($LiteralPath,$PathType,$ErrorAction) return $true}
function Codex-IndexCandidates {return $script:fixtureSessions}
function Codex-UnindexedCandidates([bool]$HasIndexedHistory){$script:codexDiscoveryFailed=$false;return @()}
function Update-CodexRolloutPaths($snapshot,$sessions){$script:codexRolloutPaths=$snapshot.Paths}
function Manual-Tasks($sessions){$manual=@{};if($script:fixtureChildPaused){$manual[$child]=[PSCustomObject]@{paused=$true}};return $manual}
function Codex-Plan([string]$id){return @()}
function Codex-Uncertain([string]$id,$state){return $id -ceq $child -and $script:fixtureChildObserved -and [string]$state.State -ceq 'unknown' -and [bool]$state.HasStartMarker}
function Codex-Activity([string]$id){return ''}
function Codex-ObservedActivity([string]$id,[string]$key){return ''}
function Codex-LastAgentActivity([string]$id,[string]$key,[string]$path,[string]$identity,$version){return 'Past synthetic action'}
function Confirm-CodexTerminal([string]$id,$state,[string]$path,[string]$identity){if($id -ceq $child){return $script:fixtureChildTerminalProof};return $id -ceq $script:fixtureParent -and $script:terminalProof}
function Plan-Progress($steps,[int]$fallback){return $fallback}
function Session-File([string]$id){return $script:fixturePaths[$id]}
function Thread-State([string]$id,[bool]$unindexed){
 $state=if($id -eq $script:fixtureParent){$script:fixtureParentState}else{$script:fixtureChildState}
 $startKey=if($id -eq $script:fixtureParent){'turn:fixture-parent'}else{'turn:'+$script:fixtureChildTurn}
 return [PSCustomObject]@{State=$state;HasStartMarker=($state -notin @('completed','interrupted'));AmbiguousTerminal=$false;LockState='missing';StartKey=$startKey;StartedUtc=[DateTime]::UtcNow.AddHours(-3);UpdatedUtc=[DateTime]::UtcNow.AddHours(-3)}
}
$script:fixtureParent='10000000-0000-0000-0000-000000000001'
$script:fixtureParentState='active';$script:fixtureChildState='unknown';$script:fixtureChildTurn='first';$script:fixtureChildObserved=$true;$script:fixtureChildPaused=$false;$script:fixtureChildTerminalProof=$false;$script:terminalProof=$false
$child='10000000-0000-0000-0000-000000000002'
$script:fixturePaths=@{};$script:fixturePaths[$script:fixtureParent]='C:\synthetic\parent';$script:fixturePaths[$child]='C:\synthetic\child'
$script:fixtureSessions=@([PSCustomObject]@{id=$script:fixtureParent;thread_name='Parent';updated_at='r'},[PSCustomObject]@{id=$child;thread_name='Agent';updated_at='r'})
$root=[PSCustomObject]@{IsRoot=$true;IdentityToken='parent-identity'}
$edge=[PSCustomObject]@{ParentThreadId=$script:fixtureParent;AgentNickname='Example';IdentityToken='child-identity';EdgeStatus='open'}
$script:fixtureReferences=@{};$script:fixtureReferences[$script:fixtureParent]=$root;$script:fixtureReferences[$child]=$edge
$script:codexRolloutReader=[PSCustomObject]@{}
$script:codexRolloutReader|Add-Member ScriptMethod Snapshot {param($syntheticHome,$ids,$revisions) return [PSCustomObject]@{Paths=$script:fixturePaths;ParentReferences=$script:fixtureReferences}}
$script:codexRecentEventObserver=[PSCustomObject]@{}
$script:codexRecentEventObserver|Add-Member ScriptMethod Snapshot {param($id,$path) return [PSCustomObject]@{BaselineReady=$true;IdentityToken=$(if($id -eq $script:fixtureParent){'parent-identity'}else{'child-identity'});HasEvent=$false}}
$script:codexRootEvidenceReader=[PSCustomObject]@{}
$script:codexRootEvidenceReader|Add-Member ScriptMethod Snapshot {param($id,$path,$identity) return [PSCustomObject]@{Complete=$true;RootsAgree=$true}}
$codexHome='C:\synthetic';$sessionIndex='C:\synthetic\index';$script:lastCodexTasks=@();$script:unindexedPaths=@{}
$script:codexObservedStarts=@{};$script:codexTerminalChecks=@{};$script:codexRolloutPaths=@{};$script:observedCodex=@{};$script:resolvedLanguage='en'
$open=@(Codex-Tasks)
$grouped=@(Group-CodexTasks $open $script:codexGroupLinks $script:codexGroupTitles)
Require ($open.Count -eq 2 -and $grouped.Count -eq 1 -and $grouped[0].RelatedAgentCount -eq 1 -and $grouped[0].RelatedAgents[0].Active) 'A previously observed running turn disappeared after a long period without messages or a lock.'
Require ($grouped[0].TaskLastActivity -ceq 'Past synthetic action') 'The verified root task lost its last known action.'
$temporary=@(Unconfirmed-Tasks $open)
$temporaryGroup=@(Group-CodexTasks $temporary $script:codexGroupLinks $script:codexGroupTitles)
Require ($temporaryGroup.Count -eq 1 -and $temporaryGroup[0].RelatedAgentCount -eq 1) 'A temporary source failure removed a previously working assistant.'
$script:lastCodexTasks=$open;$script:fixtureChildState='completed'
$pending=@(Codex-Tasks)
$pendingGroup=@(Group-CodexTasks $pending $script:codexGroupLinks $script:codexGroupTitles)
Require ($pendingGroup.Count -eq 1 -and $pendingGroup[0].RelatedAgentCount -eq 1) 'A terminal without verified current identity and lookup removed a previously working assistant.'
$script:lastCodexTasks=$pending;$script:fixtureChildTerminalProof=$true
$ended=@(Codex-Tasks)
$endedGroup=@(Group-CodexTasks $ended $script:codexGroupLinks $script:codexGroupTitles)
Require ($ended.Count -eq 2 -and $endedGroup.Count -eq 1 -and $endedGroup[0].RelatedAgentCount -eq 0 -and @($endedGroup[0].RelatedAgents).Count -eq 0) 'A completed assistant remained in the working count or became a separate task.'
Require (@($ended|Where-Object {$_.Id -ceq $child -and $_.AgentLastActivity -ceq 'Past synthetic action'}).Count -eq 1) 'Internal tracking lost the last action of the idle assistant.'
$script:lastCodexTasks=$ended;$edge.EdgeStatus=''
$missingEdge=@(Codex-Tasks)
$missingGrouped=@(Group-CodexTasks $missingEdge $script:codexGroupLinks $script:codexGroupTitles)
Require ($missingGrouped.Count -eq 1 -and $missingGrouped[0].RelatedAgentCount -eq 0) 'Missing edge status restored an assistant whose turn ended.'
$script:lastCodexTasks=$missingEdge;$edge.EdgeStatus='open';$script:fixtureChildState='unknown';$script:fixtureChildTurn='second'
$resumed=@(Codex-Tasks)
$resumedGroup=@(Group-CodexTasks $resumed $script:codexGroupLinks $script:codexGroupTitles)
Require ($resumedGroup.Count -eq 1 -and $resumedGroup[0].RelatedAgentCount -eq 1 -and $resumedGroup[0].RelatedAgents[0].Active) 'A new assistant turn was not counted after completion.'
$script:lastCodexTasks=$resumed;$script:fixtureChildState='interrupted'
$interrupted=@(Codex-Tasks)
$interruptedGroup=@(Group-CodexTasks $interrupted $script:codexGroupLinks $script:codexGroupTitles)
Require ($interruptedGroup.Count -eq 1 -and $interruptedGroup[0].RelatedAgentCount -eq 0) 'An interrupted assistant remained in the working count.'
$script:lastCodexTasks=$interrupted;$script:fixtureChildState='unknown';$script:fixtureChildTurn='third'
$resumedAgain=@(Codex-Tasks)
$resumedAgainGroup=@(Group-CodexTasks $resumedAgain $script:codexGroupLinks $script:codexGroupTitles)
Require ($resumedAgainGroup.Count -eq 1 -and $resumedAgainGroup[0].RelatedAgentCount -eq 1) 'A new assistant turn was not counted after interruption.'
$script:lastCodexTasks=$resumedAgain;$script:fixtureChildPaused=$true
$paused=@(Codex-Tasks)
$pausedGroup=@(Group-CodexTasks $paused $script:codexGroupLinks $script:codexGroupTitles)
Require ($pausedGroup.Count -eq 1 -and $pausedGroup[0].RelatedAgentCount -eq 0) 'A paused assistant was counted as working.'
$script:lastCodexTasks=$paused;$script:fixtureChildPaused=$false
$unpaused=@(Codex-Tasks)
$unpausedGroup=@(Group-CodexTasks $unpaused $script:codexGroupLinks $script:codexGroupTitles)
Require ($unpausedGroup.Count -eq 1 -and $unpausedGroup[0].RelatedAgentCount -eq 1) 'An assistant did not return to the count after unpausing.'
$script:lastCodexTasks=$unpaused
$edge.EdgeStatus='closed'
$closed=@(Codex-Tasks)
Require ($closed.Count -eq 1 -and $closed[0].Id -ceq $script:fixtureParent -and $script:codexTerminated.ContainsKey($child)) 'Explicit closure did not remove the assistant.'
$script:lastCodexTasks=@();$edge.EdgeStatus='';$script:fixtureChildState='completed'
Require (@(Codex-Tasks).Count -eq 1) 'A historical assistant with no prior proof or open edge was counted.'
$edge.EdgeStatus='open';$script:lastCodexTasks=$open;$script:fixtureParentState='completed';$script:terminalProof=$true
$finished=@(Codex-Tasks)
$finishedGrouped=@(Group-CodexTasks $finished $script:codexGroupLinks $script:codexGroupTitles $script:codexTerminated)
Require ($finishedGrouped.Count -eq 0 -and $script:codexTerminated.ContainsKey($script:fixtureParent)) 'An open assistant revived a confirmed completed root.'
$script:fixtureParentState='active';$script:terminalProof=$false
$restarted=@(Codex-Tasks);$restartedGrouped=@(Group-CodexTasks $restarted $script:codexGroupLinks $script:codexGroupTitles $script:codexTerminated)
Require ($restartedGrouped.Count -eq 1 -and $restartedGrouped[0].Active) 'A previous terminal hid a restarted root.'
Write-Output 'Synthetic assistant lifecycle: long silence, completion, interruption, restart and source loss verified.'
'@
& ([scriptblock]::Create(($definitions -join "`n")+"`n"+$checks))
