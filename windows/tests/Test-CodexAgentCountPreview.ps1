$ErrorActionPreference='Stop'
# Execute only the real synthetic grouping preview branch. No WPF window,
# source reader, user preferences or live Codex data are accessed.
$source=Join-Path $PSScriptRoot '..\app\CodexProgress.ps1'
$tokens=$null;$errors=$null
$ast=[Management.Automation.Language.Parser]::ParseFile($source,[ref]$tokens,[ref]$errors)
if($errors.Count){throw 'The application source did not parse.'}
$definitions=foreach($name in @('Prop','Group-CodexTasks','Localized-TaskTitle','Related-AgentCountAtStep','Related-AgentActionText')){
 $node=$ast.Find({param($item) $item -is [Management.Automation.Language.FunctionDefinitionAst] -and $item.Name -eq $name},$true)
 if($null -eq $node){throw ('Missing function: '+$name)};$node.Extent.Text
}
$branches=@($ast.FindAll({param($item) $item -is [Management.Automation.Language.IfStatementAst] -and
 $item.Extent.Text.StartsWith('if($PreviewRelatedAgents){',[StringComparison]::Ordinal) -and
 $item.Extent.Text.Contains('Synthetic grouping preview failed.')},$true))
if($branches.Count -ne 1){throw 'The synthetic related-agent branch could not be selected uniquely.'}
$checks=@'
function Require([bool]$value,[string]$message){if(-not $value){throw $message}}
function Preview-Text([string]$russian,[string]$english){return $english}
function Tr([string]$value){return $value}
$PreviewRelatedAgents=$true;$PreviewRelatedAgentsNamedTitle=$true;$PreviewRelatedAgentsShowcase=$false
$PreviewPlanLongSteps=$false;$PreviewPlanNoActiveStep=$false;$PreviewSharedScrollUiTest=$false;$PreviewRelatedAgentsLongActivity=$false;$PreviewRelatedAgentsExpanded=$false
$script:relatedAgentsExpanded=@{};$script:resolvedLanguage='en'
foreach($PreviewRelatedAgentCount in @(0,1,2,3,24,1,0)){
 $allTasks=@([PSCustomObject]@{Id='preview-0';Title='Parent';Activity='Working';ActivityObserved=$false;Active=$true;Paused=$false;Provider='codex';ProviderName='Codex';Source='Synthetic';Status='running';Progress=50;ProgressKind='exact';ProgressBasis='task';Steps=@([PSCustomObject]@{title='Step';status='active'});PlanConfirmed=$true;Updated=[DateTime]::UtcNow;Started=[DateTime]::UtcNow;StartKey='turn'})
 . $args[0]
 Require (@($allTasks).Count -eq 1 -and [int](Prop $allTasks[0] 'RelatedAgentCount' 0) -eq $PreviewRelatedAgentCount) 'The synthetic preview did not preserve its requested count.'
 $suffix=Localized-TaskTitle $allTasks[0] -SuffixOnly
 if($PreviewRelatedAgentCount -eq 0){Require (-not $suffix -and -not (Related-AgentActionText $allTasks[0])) 'A zero-count preview generated an agent label.'}
 else{Require ($suffix -match ('\('+ $PreviewRelatedAgentCount+' agents?\)') -and (Related-AgentCountAtStep $allTasks[0])) 'The preview count did not reach its active step.'}
}
Write-Output 'Synthetic preview: 0, 1, 2, 3, 24, 1 and 0 agents verified without a window.'
'@
& ([scriptblock]::Create(($definitions -join "`n")+"`n"+$checks)) ([scriptblock]::Create($branches[0].Extent.Text))
