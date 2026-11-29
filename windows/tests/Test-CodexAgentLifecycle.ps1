$ErrorActionPreference='Stop'
$source=Join-Path $PSScriptRoot '..\app\CodexProgress.ps1'
$tokens=$null;$errors=$null
$ast=[Management.Automation.Language.Parser]::ParseFile($source,[ref]$tokens,[ref]$errors)
if($errors.Count){throw 'Application source could not be parsed.'}
$definitions=foreach($name in @('Prop','Codex-Tasks','Group-CodexTasks')){
 $node=$ast.Find({param($item) $item -is [Management.Automation.Language.FunctionDefinitionAst] -and $item.Name -eq $name},$true)
 if($null -eq $node){throw "Missing function: $name"};$node.Extent.Text
}
$checks=@'
function Require([bool]$value,[string]$message){if(-not $value){throw $message}}
function Test-Path {param($LiteralPath,$PathType,$ErrorAction) return $true}
function Codex-IndexCandidates {return $script:fixtureSessions}
function Codex-UnindexedCandidates([bool]$HasIndexedHistory){$script:codexDiscoveryFailed=$false;return @()}
function Update-CodexRolloutPaths($snapshot,$sessions){$script:codexRolloutPaths=$snapshot.Paths}
function Manual-Tasks($sessions){return @{}}
function Codex-Plan([string]$id){return @()}
function Codex-Uncertain([string]$id,$state){return $false}
function Codex-Activity([string]$id){return ''}
function Codex-ObservedActivity([string]$id,[string]$key){return ''}
function Codex-LastAgentActivity([string]$id,[string]$key,[string]$path,[string]$identity,$version){return 'Past synthetic action'}
function Confirm-CodexTerminal([string]$id,$state,[string]$path,[string]$identity){return $id -ceq $script:fixtureParent -and $script:terminalProof}
function Plan-Progress($steps,[int]$fallback){return $fallback}
function Session-File([string]$id){return $script:fixturePaths[$id]}
function Thread-State([string]$id,[bool]$unindexed){
 return [PSCustomObject]@{State=$(if($id -eq $script:fixtureParent){$script:fixtureParentState}else{'completed'});HasStartMarker=$true;StartKey='turn:fixture';StartedUtc=[DateTime]::UtcNow;UpdatedUtc=[DateTime]::UtcNow}
}
$script:fixtureParent='10000000-0000-0000-0000-000000000001'
$script:fixtureParentState='active';$script:terminalProof=$false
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
Require ($open.Count -eq 2 -and $grouped.Count -eq 1 -and $grouped[0].RelatedAgentCount -eq 1 -and $grouped[0].RelatedAgents[0].Activity -ceq '') 'A completed turn removed an open assistant or fabricated its activity.'
Require ($grouped[0].RelatedAgents[0].AgentLastActivity -ceq 'Past synthetic action') 'The last known action was lost for an open assistant.'
Require ($grouped[0].TaskLastActivity -ceq 'Past synthetic action') 'The verified root task lost its last known action.'
$script:lastCodexTasks=$open;$edge.EdgeStatus=''
$missingEdge=@(Codex-Tasks)
$missingGrouped=@(Group-CodexTasks $missingEdge $script:codexGroupLinks $script:codexGroupTitles)
Require ($missingGrouped.Count -eq 1 -and $missingGrouped[0].RelatedAgentCount -eq 1) 'A missing edge status removed a previously known assistant.'
$script:lastCodexTasks=$missingEdge
$edge.EdgeStatus='closed'
$closed=@(Codex-Tasks)
Require ($closed.Count -eq 1 -and $closed[0].Id -ceq $script:fixtureParent -and $script:codexTerminated.ContainsKey($child)) 'Explicit closure did not remove the assistant.'
$script:lastCodexTasks=@();$edge.EdgeStatus=''
Require (@(Codex-Tasks).Count -eq 1) 'A historical assistant with no prior proof or open edge was counted.'
$edge.EdgeStatus='open';$script:lastCodexTasks=$open;$script:fixtureParentState='completed';$script:terminalProof=$true
$finished=@(Codex-Tasks)
$finishedGrouped=@(Group-CodexTasks $finished $script:codexGroupLinks $script:codexGroupTitles $script:codexTerminated)
Require ($finishedGrouped.Count -eq 0 -and $script:codexTerminated.ContainsKey($script:fixtureParent)) 'An open assistant revived a confirmed completed root.'
$script:fixtureParentState='active';$script:terminalProof=$false
$restarted=@(Codex-Tasks);$restartedGrouped=@(Group-CodexTasks $restarted $script:codexGroupLinks $script:codexGroupTitles $script:codexTerminated)
Require ($restartedGrouped.Count -eq 1 -and $restartedGrouped[0].Active) 'A previous terminal hid a restarted root.'
Write-Output 'Synthetic assistant lifecycle: open after turn completion; removed after explicit closure.'
'@
& ([scriptblock]::Create(($definitions -join "`n")+"`n"+$checks))
