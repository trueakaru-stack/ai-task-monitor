$ErrorActionPreference='Stop'
$source=Join-Path $PSScriptRoot '..\app\CodexProgress.ps1'
$tokens=$null;$errors=$null
$ast=[Management.Automation.Language.Parser]::ParseFile($source,[ref]$tokens,[ref]$errors)
if($errors.Count){throw 'The monitor source did not parse.'}
$definitions=foreach($name in @('Prop','Try-DismissCodexLoop','Try-DismissClaudeLoop')){
 $node=$ast.Find({param($item) $item -is [Management.Automation.Language.FunctionDefinitionAst] -and $item.Name -ceq $name},$true)
 if($null -eq $node){throw "Missing function: $name"};$node.Extent.Text
}
$checks=@'
function Require([bool]$condition,[string]$message){if(-not $condition){throw $message}}
function Send-SourceCommand([string]$name,[string]$argument='', [string]$value='') {
 $script:sentCommand=[PSCustomObject]@{Name=$name;Argument=$argument;Value=$value}
 return $script:acceptCommand
}
$id='10000000-0000-0000-0000-000000000001';$key='codex:'+$id
$warningId='aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa'
$loop=[PSCustomObject]@{Warning=$true;WarningId=$warningId;Dismissed=$false;VerifiedSource=$true;CanShow=$true;StartKey='turn:first';SourceIdentity='synthetic-identity';SourcePath='C:\synthetic\session.jsonl'}
$script:diagnosticRuntime=[PSCustomObject]@{LoopStates=@{}}
$script:diagnosticRuntime.LoopStates[$key]=$loop
$script:sourceWorkerActive=$true;$script:acceptCommand=$false;$script:sentCommand=$null
Require (-not (Try-DismissCodexLoop $key $warningId) -and -not $loop.Dismissed) 'A rejected worker enqueue falsely dismissed the warning.'
$script:acceptCommand=$true
Require (Try-DismissCodexLoop $key $warningId) 'A verified warning could not be queued for dismissal.'
$proof=$script:sentCommand.Value|ConvertFrom-Json
Require ($loop.Dismissed -and $script:sentCommand.Name -ceq 'diagnostic-dismiss' -and $script:sentCommand.Argument -ceq $key -and
 $proof.WarningId -ceq $warningId -and $proof.StartKey -ceq $loop.StartKey -and $proof.SourceIdentity -ceq $loop.SourceIdentity -and $proof.SourcePath -ceq $loop.SourcePath) 'The queued dismissal lost the specific source, turn or warning identity.'
$loop.Dismissed=$false;$loop.WarningId='bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb';$loop.StartKey='turn:second';$script:sentCommand=$null
Require (-not (Try-DismissCodexLoop $key $warningId) -and -not $loop.Dismissed -and $null -eq $script:sentCommand) 'A stale button dismissed the new warning.'
$loop.VerifiedSource=$false
Require (-not (Try-DismissCodexLoop $key $loop.WarningId) -and -not $loop.Dismissed) 'An unverified source was dismissed through the worker.'
$script:sourceWorkerActive=$false;$loop.VerifiedSource=$true
Require (Try-DismissCodexLoop $key $loop.WarningId) 'A local verified warning could not be dismissed.'
$claudeWarning=[PSCustomObject]@{Warning=$true;WarningId='aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa';Dismissed=$false}
$script:claudeLoopStates=@{'session'=$claudeWarning}
$oldClaudeId=$claudeWarning.WarningId;$claudeWarning.WarningId='bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb'
Require (-not (Try-DismissClaudeLoop 'claude:session' $oldClaudeId) -and -not $claudeWarning.Dismissed) 'An old Claude button dismissed a new warning in the same session.'
Require ((Try-DismissClaudeLoop 'claude:session' $claudeWarning.WarningId) -and $claudeWarning.Dismissed) 'The current Claude warning could not be dismissed.'
Write-Output 'Loop dismissal: queue rejection, source and turn proof, stale Codex and Claude warnings, and local dismissal verified.'
'@
& ([scriptblock]::Create(($definitions -join "`n")+"`n"+$checks))
