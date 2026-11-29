$ErrorActionPreference='Stop'
$source=Join-Path $PSScriptRoot '..\app\CodexProgress.ps1'
$tokens=$null;$errors=$null
$ast=[Management.Automation.Language.Parser]::ParseFile($source,[ref]$tokens,[ref]$errors)
if($errors.Count){throw 'Application source could not be parsed.'}
$definitions=foreach($name in @('Prop','Codex-TurnStartIndex','Codex-FigmaCompleted','Codex-SafeLastText','Codex-ParseLastAgentActivity','Localized-TaskActivity','Localized-CompactTaskActivity','Related-AgentActivity','Related-AgentFingerprint','Unconfirmed-Tasks')){
 $node=$ast.Find({param($item) $item -is [Management.Automation.Language.FunctionDefinitionAst] -and $item.Name -eq $name},$true)
 if($null -eq $node){throw "Missing function: $name"};$node.Extent.Text
}
$checks=@'
function Require([bool]$value,[string]$message){if(-not $value){throw $message}}
function Tr([string]$value){return 'Last: '}
$start=@{type='event_msg';payload=@{type='task_started';turn_id='turn-one'}}|ConvertTo-Json -Compress -Depth 8
$record=@{type='event_msg';payload=@{type='item_completed';thread_id='agent-one';turn_id='turn-one';item=@{type='Reasoning';summary_text=@('**Examining event-label wording**');raw_content=@('PRIVATE')}}}|ConvertTo-Json -Compress -Depth 8
$wrongThread=@{type='event_msg';payload=@{type='item_completed';thread_id='other-agent';turn_id='turn-one';item=@{type='Reasoning';summary_text=@('OTHER')}}}|ConvertTo-Json -Compress -Depth 8
$wrongTurn=@{type='event_msg';payload=@{type='item_completed';thread_id='agent-one';turn_id='other-turn';item=@{type='Reasoning';summary_text=@('OTHER')}}}|ConvertTo-Json -Compress -Depth 8
$laterStart=@{type='event_msg';payload=@{type='task_started';turn_id='later-turn'}}|ConvertTo-Json -Compress -Depth 8
$comment=@{type='response_item';payload=@{type='message';role='assistant';phase='commentary';content=@(@{type='output_text';text='Checking the visible result'})}}|ConvertTo-Json -Compress -Depth 8
$foreignComment=@{type='response_item';payload=@{type='message';role='assistant';phase='commentary';turn_id='other-turn';content=@(@{type='output_text';text='OTHER_TURN'})}}|ConvertTo-Json -Compress -Depth 8
$terminal=@{type='event_msg';payload=@{type='task_complete';turn_id='turn-one'}}|ConvertTo-Json -Compress -Depth 8
$figma=@{type='event_msg';payload=@{type='item_completed';thread_id='agent-one';turn_id='turn-one';item=@{type='McpToolCall';id='figma-one';server='codex_apps';tool='figma.use_figma';status='completed';arguments=@{description='Checking Figma components';code='PRIVATE_SOURCE_CODE'};result=@{isError=$false;content='PRIVATE_TOOL_OUTPUT'}}}}|ConvertTo-Json -Compress -Depth 12
$sensitive=@{type='event_msg';payload=@{type='item_completed';thread_id='agent-one';turn_id='turn-one';item=@{type='Reasoning';summary_text=@('**api_key=PRIVATE_SECRET**');raw_content=@('PRIVATE_THOUGHT')}}}|ConvertTo-Json -Compress -Depth 8
$unlabelledReasoning=@{type='event_msg';payload=@{type='item_completed';thread_id='agent-one';turn_id='turn-one';item=@{type='Reasoning';summary_text=@('PRIVATE_THOUGHT');raw_content=@('PRIVATE_THOUGHT')}}}|ConvertTo-Json -Compress -Depth 8
Require ((Codex-ParseLastAgentActivity @($start,$record,$wrongThread,$wrongTurn) 'agent-one' 'turn-one') -ceq 'Examining event-label wording') 'The matching synthetic last record was not isolated.'
Require ((Codex-ParseLastAgentActivity @($start,$record,$comment) 'agent-one' 'turn-one') -ceq 'Checking the visible result') 'The visible commentary was not recovered from the matching file and turn.'
Require ((Codex-ParseLastAgentActivity @($start,$record,$foreignComment) 'agent-one' 'turn-one') -ceq 'Examining event-label wording') 'Commentary from another turn was exposed.'
Require ((Codex-ParseLastAgentActivity @($start,$record,$terminal,$comment) 'agent-one' 'turn-one') -ceq 'Examining event-label wording') 'A record after the turn completed was attributed to it.'
Require ((Codex-ParseLastAgentActivity @($start,$comment,$figma) 'agent-one' 'turn-one') -ceq 'Checking Figma components') 'A completed Figma action lost its safe description.'
Require ((Codex-ParseLastAgentActivity @($start,$sensitive,$unlabelledReasoning) 'agent-one' 'turn-one') -ceq '') 'A secret or non-heading reasoning was exposed.'
Require ((Codex-ParseLastAgentActivity @($start,$figma) 'other-agent' 'turn-one') -ceq '') 'A Figma action from another thread was exposed.'
Require ((Codex-ParseLastAgentActivity @($start,$wrongThread,$wrongTurn) 'agent-one' 'turn-one') -ceq '') 'A record from another agent or turn was exposed.'
Require ((Codex-ParseLastAgentActivity @($start,$record,$laterStart) 'agent-one' 'turn-one') -ceq '') 'An old turn was exposed after a later turn began.'
Require ((Codex-ParseLastAgentActivity @($record) 'agent-one' 'turn-one') -ceq '') 'A record without its turn boundary was exposed.'
$root=[PSCustomObject]@{Provider='codex';Active=$false;Paused=$false;Status='unknown';Activity='';TaskLastActivity='Checking Figma components'}
Require ((Localized-TaskActivity $root) -ceq 'Last: Checking Figma components' -and (Localized-CompactTaskActivity $root) -ceq 'Last: Checking Figma components') 'The root task lost its accurately labelled historical action.'
$root.Activity='Confirmed current operation';$root.Active=$true;$root.Status='running'
Require ((Localized-TaskActivity $root) -ceq 'Confirmed current operation') 'A historical action hid a genuinely current operation.'
$retained=@(Unconfirmed-Tasks @($root))
Require ($retained.Count -eq 1 -and -not $retained[0].TaskLastActivity) 'An unverified old-turn record survived a source outage.'
$agent=[PSCustomObject]@{Provider='codex';Active=$false;Paused=$false;Status='unknown';Activity='';AgentLastActivity='Examining event-label wording'}
Require ((Related-AgentActivity $agent $false) -ceq 'Last: Examining event-label wording') 'The last record was not labelled as history.'
Require ((Related-AgentActivity $agent $true) -ceq '') 'The compact view exposed the agent record.'
$group=[PSCustomObject]@{RelatedAgents=@($agent)};$before=Related-AgentFingerprint $group;$agent.AgentLastActivity='Another record'
Require ((Related-AgentFingerprint $group) -cne $before) 'A new last record did not trigger a UI refresh.'
$agent.AgentLastActivity='';$agent|Add-Member NoteProperty ActivityIsLast $true;$agent.Active=$true;$agent.Activity='Past operation'
Require ((Related-AgentActivity $agent $false) -ceq '') 'A past operation was displayed as current.'
Write-Output 'Synthetic assistant activity: thread and turn isolation, historical label, compact privacy and refresh passed.'
'@
& ([scriptblock]::Create(($definitions -join "`n")+"`n"+$checks))
