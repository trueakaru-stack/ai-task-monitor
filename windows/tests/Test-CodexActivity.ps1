$ErrorActionPreference='Stop'
$source=Join-Path $PSScriptRoot '..\app\CodexProgress.ps1'
$tokens=$null;$errors=$null
$ast=[Management.Automation.Language.Parser]::ParseFile($source,[ref]$tokens,[ref]$errors)
if($errors.Count){throw 'Application source could not be parsed.'}
$definitions=foreach($name in @('Codex-Activity','Codex-ObservedActivity')){
 $node=$ast.Find({param($item) $item -is [Management.Automation.Language.FunctionDefinitionAst] -and $item.Name -eq $name},$true)
 if($null -eq $node){throw "Missing function: $name"};$node.Extent.Text
}
$checks=@'
function Session-File([string]$id){throw 'Persisted history is not a live signal.'}
function Read-TailText([string]$path,[long]$max){throw 'Persisted history must not be interpreted as a running operation.'}
function Read-ObservedCodexTail([string]$path,[string]$id){throw 'An earlier observation is not a live operation.'}
if((Codex-Activity 'synthetic-thread') -cne ''){throw 'A persisted call was presented as a running action.'}
if((Codex-ObservedActivity 'synthetic-thread' 'turn:synthetic') -cne ''){throw 'A past event was presented as a running action.'}
Write-Output 'Codex activity: persisted requests and past events are not reported as live operations.'
'@
& ([scriptblock]::Create(($definitions -join "`n")+"`n"+$checks))
