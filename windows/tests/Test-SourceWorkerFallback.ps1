$ErrorActionPreference='Stop'
$userPathBefore=[Environment]::GetEnvironmentVariable('Path','User')
$machinePathBefore=[Environment]::GetEnvironmentVariable('Path','Machine')
$source=Join-Path $PSScriptRoot '..\app\CodexProgress.ps1'
$errors=$null
$ast=[Management.Automation.Language.Parser]::ParseFile($source,[ref]$null,[ref]$errors)
if($errors.Count){throw 'Application source could not be parsed.'}
$selector=$ast.Find({param($node) $node -is [Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -ceq 'Get-SourceSnapshotForView'},$true)
$view=$ast.Find({param($node) $node -is [Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -ceq 'Update-View'},$true)
if($null -eq $selector -or $null -eq $view){throw 'Source selection or view function is missing.'}
$call=$view.Find({param($node) $node -is [Management.Automation.Language.CommandAst] -and $node.GetCommandName() -ceq 'Get-SourceSnapshotForView'},$true)
if($null -eq $call){throw 'The view does not use the guarded source selection.'}
$checks=@'
function Require([bool]$condition,[string]$message){if(-not $condition){throw $message}}
$script:sourceCalls=0;$script:mailboxCalls=0
function Source-Snapshot {$script:sourceCalls++;Start-Sleep -Milliseconds 500;return 'synthetic-snapshot'}
function Receive-SourceSnapshot {$script:mailboxCalls++;return 'synthetic-mailbox'}
$watch=[Diagnostics.Stopwatch]::StartNew();$failed=$false
try{[void](Get-SourceSnapshotForView $false $false)}catch{$failed=$true}
$watch.Stop()
Require ($failed -and $script:sourceCalls -eq 0 -and $script:mailboxCalls -eq 0 -and $watch.ElapsedMilliseconds -lt 300) 'A failed worker collected sources synchronously or blocked the view.'
Require ((Get-SourceSnapshotForView $true $false) -ceq 'synthetic-mailbox' -and $script:mailboxCalls -eq 1 -and $script:sourceCalls -eq 0) 'The active worker mailbox was not used.'
Require ((Get-SourceSnapshotForView $false $true) -ceq 'synthetic-snapshot' -and $script:sourceCalls -eq 1) 'The explicit synthetic or snapshot fallback was lost.'
Write-Output 'Source worker fallback: missing worker stays responsive; mailbox and explicit snapshot paths passed.'
'@
try{& ([scriptblock]::Create($selector.Extent.Text+[Environment]::NewLine+$checks))}
finally{
 if([Environment]::GetEnvironmentVariable('Path','User') -cne $userPathBefore -or
    [Environment]::GetEnvironmentVariable('Path','Machine') -cne $machinePathBefore){throw 'A persistent PATH changed during the synthetic test.'}
}
