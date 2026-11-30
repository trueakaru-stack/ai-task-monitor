$ErrorActionPreference='Stop'
# This fixture replaces all source readers with in-memory objects. It creates
# no temporary directories, touches no user files or registry, and launches no UI.
$source=Join-Path $PSScriptRoot '..\app\CodexProgress.ps1'
$tokens=$null;$errors=$null
$ast=[Management.Automation.Language.Parser]::ParseFile($source,[ref]$tokens,[ref]$errors)
if($errors.Count){throw 'Application source could not be parsed.'}
$definitions=foreach($name in @('Prop','Codex-Tasks','Group-CodexTasks','Source-Snapshot','Unconfirmed-Tasks','Preserve-CodexTitle')){
 $node=$ast.Find({param($item) $item -is [Management.Automation.Language.FunctionDefinitionAst] -and $item.Name -eq $name},$true)
 if($null -eq $node){throw ('Missing function: '+$name)}
 $node.Extent.Text
}
$checks=@'
$failures=New-Object 'Collections.Generic.List[string]'
function Expect([bool]$ok,[string]$message){if(-not $ok){$failures.Add($message)}}
function Test-Path {param($LiteralPath,$PathType,$ErrorAction) return $true}
function Codex-IndexCandidates {return $script:fixtureSessions}
function Codex-UnindexedCandidates([bool]$HasIndexedHistory){$script:codexDiscoveryFailed=$false;return @()}
function Update-CodexRolloutPaths($snapshot,$sessions){$script:codexRolloutPaths=$snapshot.Paths}
function Manual-Tasks($sessions){return @{}}
function Codex-Plan([string]$id){return @()}
function Codex-Uncertain([string]$id,$state){return $false}
function Codex-Activity([string]$id){return ''}
function Codex-ObservedActivity([string]$id,[string]$key){return ''}
function Codex-LastAgentActivity([string]$id,[string]$key,[string]$path,[string]$identity,$version){return 'Previous synthetic action'}
function Confirm-CodexTerminal([string]$id,$state,[string]$path,[string]$identity){return $false}
function Plan-Progress($steps,[int]$fallback){return $fallback}
function Session-File([string]$id){return $script:fixturePaths[$id]}
function Claude-ConnectionState {return 'disconnected'}
function Thread-State([string]$id,[bool]$unindexed){
 return [PSCustomObject]@{State=$(if($id -ceq $script:fixtureParent -or $id -ceq $script:fixtureFreshChild){'active'}else{'completed'});HasStartMarker=$true;StartKey='turn:fixture';StartedUtc=[DateTime]::UtcNow;UpdatedUtc=[DateTime]::UtcNow}
}
$script:fixtureParent='10000000-0000-0000-0000-000000000001'
$script:fixtureFreshChild=''
$child='10000000-0000-0000-0000-000000000002'
$script:fixturePaths=@{};$script:fixturePaths[$script:fixtureParent]='C:\synthetic\parent';$script:fixturePaths[$child]='C:\synthetic\child'
$script:fixtureIdentities=@{};$script:fixtureIdentities[$script:fixtureParent]='parent-identity';$script:fixtureIdentities[$child]='child-identity'
$script:fixtureSessions=@([PSCustomObject]@{id=$script:fixtureParent;thread_name='Parent';updated_at='r'},[PSCustomObject]@{id=$child;thread_name='Agent';updated_at='r'})
$root=[PSCustomObject]@{IsRoot=$true;IdentityToken='parent-identity'}
$edge=[PSCustomObject]@{ParentThreadId=$script:fixtureParent;AgentNickname='Example';IdentityToken='child-identity';EdgeStatus='open'}
$script:fixtureReferences=@{};$script:fixtureReferences[$script:fixtureParent]=$root;$script:fixtureReferences[$child]=$edge
$script:codexRolloutReader=[PSCustomObject]@{}
$script:codexRolloutReader|Add-Member ScriptMethod Snapshot {param($syntheticHome,$ids,$revisions) return [PSCustomObject]@{Paths=$script:fixturePaths;ParentReferences=$script:fixtureReferences}}
$script:codexRecentEventObserver=[PSCustomObject]@{}
$script:codexRecentEventObserver|Add-Member ScriptMethod Snapshot {param($id,$path) return [PSCustomObject]@{BaselineReady=$true;IdentityToken=$script:fixtureIdentities[$id];HasEvent=$false}}
$script:fixtureRootProof=$true;$script:fixtureRootConflict=$false
$script:codexRootEvidenceReader=[PSCustomObject]@{}
$script:codexRootEvidenceReader|Add-Member ScriptMethod Snapshot {param($id,$path,$identity) return [PSCustomObject]@{Complete=($script:fixtureRootProof -or $script:fixtureRootConflict);RootsAgree=($script:fixtureRootProof -and -not $script:fixtureRootConflict)}}
$codexHome='C:\synthetic';$sessionIndex='C:\synthetic\index';$ClaudeEventFile=''
$script:lastCodexTasks=@();$script:lastClaudeTasks=@();$script:unindexedPaths=@{}
$script:codexObservedStarts=@{};$script:codexTerminalChecks=@{};$script:codexRolloutPaths=@{};$script:observedCodex=@{}
$script:codexCloudModulesAvailable=$false;$script:externalProviderModulesAvailable=$false;$script:resolvedLanguage='en'

$initial=Source-Snapshot
if(@($initial.Unavailable) -contains 'Codex'){throw 'Synthetic readers failed to produce the initial snapshot.'}
Expect (@($initial.Tasks).Count -eq 1 -and [string]$initial.Tasks[0].Id -ceq $script:fixtureParent -and [int]$initial.Tasks[0].RelatedAgentCount -eq 1) 'Initial verified parent and assistant did not form one card.'
Expect (@($initial.DiagnosticTasks).Count -eq 2 -and @($initial.DiagnosticTasks|Where-Object {[string]$_.Id -ceq $script:fixtureParent}).Count -eq 1 -and @($initial.DiagnosticTasks|Where-Object {[string]$_.Id -ceq $child}).Count -eq 1) 'Diagnostics did not receive the separate parent and assistant before grouping.'
$script:fixtureRootProof=$false
$temporary=Source-Snapshot
Expect (@($temporary.Tasks).Count -eq 1 -and [string]$temporary.Tasks[0].Id -ceq $script:fixtureParent -and [int]$temporary.Tasks[0].RelatedAgentCount -eq 1) 'A temporary loss of the root proof split a known chat into separate cards.'
$script:fixtureRootProof=$true
$recovered=Source-Snapshot
Expect (@($recovered.Tasks).Count -eq 1 -and [string]$recovered.Tasks[0].Id -ceq $script:fixtureParent -and [int]$recovered.Tasks[0].RelatedAgentCount -eq 1) 'The grouped card or count did not recover when the proof returned.'

# A new assistant cannot inherit an earlier proof for another assistant.
$fresh='10000000-0000-0000-0000-000000000003';$script:fixtureFreshChild=$fresh
$script:fixturePaths[$fresh]='C:\synthetic\fresh';$script:fixtureIdentities[$fresh]='fresh-identity'
$script:fixtureReferences[$fresh]=[PSCustomObject]@{ParentThreadId=$script:fixtureParent;AgentNickname='Fresh';IdentityToken='fresh-identity';EdgeStatus='open'}
$script:fixtureSessions+=@([PSCustomObject]@{id=$fresh;thread_name='Fresh';updated_at='r'})
$script:fixtureRootProof=$false
$unproven=Source-Snapshot
$unprovenParent=@($unproven.Tasks|Where-Object {[string]$_.Id -ceq $script:fixtureParent})
Expect ($unprovenParent.Count -eq 1 -and [int](Prop $unprovenParent[0] 'RelatedAgentCount' 0) -eq 1 -and @($unproven.Tasks|Where-Object {[string]$_.Id -ceq $fresh}).Count -eq 0) 'A new unverified assistant was grouped or exposed as a separate task.'
$script:fixtureSessions=@($script:fixtureSessions|Where-Object {[string]$_.id -cne $fresh})
[void]$script:fixturePaths.Remove($fresh);[void]$script:fixtureIdentities.Remove($fresh);[void]$script:fixtureReferences.Remove($fresh)
$script:fixtureFreshChild='';$script:lastCodexTasks=@();$script:fixtureRootProof=$true
$recovered=Source-Snapshot
Expect (@($recovered.Tasks).Count -eq 1 -and [int]$recovered.Tasks[0].RelatedAgentCount -eq 1) 'A valid group did not recover after an unrelated unverified assistant.'

# A complete contradictory result invalidates the old capability. A later
# incomplete result must not restore it without a new complete agreement.
$script:fixtureRootProof=$false;$script:fixtureRootConflict=$true
$conflict=Source-Snapshot
$conflictParent=@($conflict.Tasks|Where-Object {[string]$_.Id -ceq $script:fixtureParent})
Expect ($conflictParent.Count -eq 1 -and [int](Prop $conflictParent[0] 'RelatedAgentCount' 0) -eq 0 -and @($conflict.Tasks|Where-Object {[string]$_.Id -ceq $child}).Count -eq 0) 'A confirmed conflicting root kept the group or exposed its assistant separately.'
$script:fixtureRootConflict=$false
$afterConflict=Source-Snapshot
$afterConflictParent=@($afterConflict.Tasks|Where-Object {[string]$_.Id -ceq $script:fixtureParent})
Expect ($afterConflictParent.Count -eq 1 -and [int](Prop $afterConflictParent[0] 'RelatedAgentCount' 0) -eq 0 -and @($afterConflict.Tasks|Where-Object {[string]$_.Id -ceq $child}).Count -eq 0) 'An incomplete recheck restored a cached group or exposed the assistant separately.'
$script:fixtureRootProof=$true
$recovered=Source-Snapshot
Expect (@($recovered.Tasks).Count -eq 1 -and [int]$recovered.Tasks[0].RelatedAgentCount -eq 1) 'The group did not recover after a new complete root proof.'

# A changed root file invalidates prior proof even if the original path later
# reappears while checking is incomplete.
$script:fixtureRootProof=$false
$script:fixturePaths[$script:fixtureParent]='C:\synthetic\other-parent';$script:fixtureIdentities[$script:fixtureParent]='replacement-parent';$root.IdentityToken='replacement-parent'
$otherRoot=Source-Snapshot
$otherRootParent=@($otherRoot.Tasks|Where-Object {[string]$_.Id -ceq $script:fixtureParent})
Expect ($otherRootParent.Count -eq 1 -and [int](Prop $otherRootParent[0] 'RelatedAgentCount' 0) -eq 0) 'A replaced root inherited an older group.'
$script:fixturePaths[$script:fixtureParent]='C:\synthetic\parent';$script:fixtureIdentities[$script:fixtureParent]='parent-identity';$root.IdentityToken='parent-identity'
$restoredRoot=Source-Snapshot
$restoredRootParent=@($restoredRoot.Tasks|Where-Object {[string]$_.Id -ceq $script:fixtureParent})
Expect ($restoredRootParent.Count -eq 1 -and [int](Prop $restoredRootParent[0] 'RelatedAgentCount' 0) -eq 0) 'A replaced root reused invalidated proof after its path returned.'
$script:fixtureRootProof=$true
$recovered=Source-Snapshot
Expect (@($recovered.Tasks).Count -eq 1 -and [int]$recovered.Tasks[0].RelatedAgentCount -eq 1) 'A fresh proof did not restore the original group.'

$edge.EdgeStatus='closed'
$closed=Source-Snapshot
Expect (@($closed.Tasks).Count -eq 1 -and [string]$closed.Tasks[0].Id -ceq $script:fixtureParent -and [int](Prop $closed.Tasks[0] 'RelatedAgentCount' 0) -eq 0) 'Explicit assistant closure did not remove it from the count.'

# A retained grouping must never absorb a different file that reuses an ID.
$edge.EdgeStatus='open';$script:lastCodexTasks=@();$script:fixtureRootProof=$true
$again=Source-Snapshot
Expect (@($again.Tasks).Count -eq 1 -and [int]$again.Tasks[0].RelatedAgentCount -eq 1) 'The replacement fixture did not begin with a verified group.'
$script:fixtureRootProof=$false
$script:fixturePaths[$child]='C:\synthetic\replacement';$script:fixtureIdentities[$child]='replacement-identity';$edge.IdentityToken='replacement-identity'
$replacement=Source-Snapshot
$parentCards=@($replacement.Tasks|Where-Object {[string]$_.Id -ceq $script:fixtureParent})
Expect ($parentCards.Count -eq 1 -and [int](Prop $parentCards[0] 'RelatedAgentCount' 0) -eq 0) 'A replacement file inherited a prior assistant relationship.'

# An already identified assistant remains hidden as an individual card even
# when no group links are available. Other tasks and sources remain visible.
$script:singleRoot=[PSCustomObject]@{Id=$script:fixtureParent;Title='Active chat';Provider='codex';Source='local';Active=$true;Paused=$false;TitleGenerated=$false}
$script:identified=[PSCustomObject]@{Id=$child;Title='Agent';AgentNickname='Example';Provider='codex';Source='local';Active=$true;Paused=$false;TitleGenerated=$false}
$script:other=[PSCustomObject]@{Id='20000000-0000-0000-0000-000000000001';Title='Other chat';Provider='codex';Source='local';Active=$true;Paused=$false;TitleGenerated=$false}
$script:fixtureClaude=[PSCustomObject]@{Id='claude-one';Title='Claude';Provider='claude';Source='Claude Code';Active=$true;Paused=$false;TitleGenerated=$false}
function Codex-Tasks {$script:codexSourcePartial=$false;$script:codexCoverageLimited=$false;$script:codexTerminated=@{};$script:codexGroupLinks=@{};$script:codexGroupTitles=@{};return @($script:singleRoot,$script:identified,$script:other)}
function Claude-ConnectionState {return 'connected'}
function Claude-Tasks {return @($script:fixtureClaude)}
$script:lastCodexTasks=@();$script:lastClaudeTasks=@()
$noLinks=Source-Snapshot
Expect (@($noLinks.Tasks).Count -eq 3 -and @($noLinks.Tasks|Where-Object {[string]$_.Id -ceq $child}).Count -eq 0 -and
 @($noLinks.Tasks|Where-Object {[string]$_.Id -ceq $script:singleRoot.Id}).Count -eq 1 -and
 @($noLinks.Tasks|Where-Object {[string]$_.Id -ceq $script:other.Id}).Count -eq 1 -and
 @($noLinks.Tasks|Where-Object {[string]$_.Id -ceq $script:fixtureClaude.Id}).Count -eq 1) 'A missing link exposed an identified assistant or hid an unrelated task.'
if($failures.Count -gt 0){throw ($failures -join ' | ')}
Write-Output 'Synthetic grouping: proof loss, new assistants, conflicts, replacements, recovery and closure passed.'
'@
& ([scriptblock]::Create(($definitions -join "`n")+"`n"+$checks))
