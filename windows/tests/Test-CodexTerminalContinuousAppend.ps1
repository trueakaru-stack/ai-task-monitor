$ErrorActionPreference='Stop'
$source=Join-Path $PSScriptRoot '..\app\CodexProgress.ps1'
Add-Type -Path (Join-Path $PSScriptRoot '..\app\CodexRecentEventObserver.cs') -ErrorAction Stop
$tokens=$null;$errors=$null
$ast=[Management.Automation.Language.Parser]::ParseFile($source,[ref]$tokens,[ref]$errors)
if($errors.Count){throw 'Application source could not be parsed.'}
$definitions=foreach($name in @('Prop','Test-CodexBenignTokenSuffix','Confirm-CodexTerminal')){
 $node=$ast.Find({param($item) $item -is [Management.Automation.Language.FunctionDefinitionAst] -and $item.Name -eq $name},$true)
 if($null -eq $node){throw "Missing function: $name"};$node.Extent.Text
}
$checks=@'
function Require([bool]$value,[string]$message){if(-not $value){throw $message}}
$userBefore=[Environment]::GetEnvironmentVariable('Path','User');$machineBefore=[Environment]::GetEnvironmentVariable('Path','Machine')
$temp=[IO.Path]::GetFullPath([IO.Path]::GetTempPath()).TrimEnd('\')+'\'
$fixture=[IO.Path]::GetFullPath((Join-Path $temp ('aitm-terminal-append-'+[guid]::NewGuid().ToString('N'))))
if(-not $fixture.StartsWith($temp,[StringComparison]::OrdinalIgnoreCase) -or [IO.Directory]::Exists($fixture)){throw 'Unsafe synthetic fixture.'}
[void][IO.Directory]::CreateDirectory($fixture)
$id='synthetic-terminal';$path=Join-Path $fixture 'session.jsonl';$backup=Join-Path $fixture 'saved.jsonl'
$utf8=[Text.UTF8Encoding]::new($false)
$header=@{type='session_meta';payload=@{id=$id}}|ConvertTo-Json -Compress
$start=@{type='event_msg';payload=@{type='task_started';turn_id='turn-one'}}|ConvertTo-Json -Compress
$terminal=@{type='event_msg';payload=@{type='task_complete';turn_id='turn-one'}}|ConvertTo-Json -Compress
$token=@{type='event_msg';payload=@{type='token_count'}}|ConvertTo-Json -Compress
$newStart=@{type='event_msg';payload=@{type='task_started';turn_id='turn-two'}}|ConvertTo-Json -Compress
$script:appendAtFileStat=$false;$script:forcedAppends=0
function Get-Item {
 [CmdletBinding()]param([string]$LiteralPath)
 $item=Microsoft.PowerShell.Management\Get-Item -LiteralPath $LiteralPath -ErrorAction Stop
 if($script:appendAtFileStat -and [string]::Equals($LiteralPath,$path,[StringComparison]::OrdinalIgnoreCase)){
  [IO.File]::AppendAllText($path,($token+"`n"),$utf8);$script:forcedAppends++
 }
 return $item
}
[IO.File]::WriteAllText($path,($header+"`n"+$start+"`n"),$utf8)
$identity=[AITaskMonitor.CodexObservation.CodexRecentEventObserver]::CaptureHeaderIdentity($path,$id)
$observer=[AITaskMonitor.CodexObservation.CodexRecentEventObserver]::new($fixture)
$script:codexRecentEventObserver=$observer
$script:codexRolloutReader=[PSCustomObject]@{}
$script:codexRolloutReader|Add-Member ScriptMethod RefreshSoon {param($thread)}
$script:codexRolloutPaths=@{};$script:codexRolloutPaths[$id]=$path
$script:codexRolloutSnapshot=[PSCustomObject]@{CheckedTicks=@{}}
$script:codexObservedStarts=@{};$script:codexObservedStarts[$id]=[PSCustomObject]@{Path=$path;StartKey='turn:turn-one';Identity=$identity}
$script:codexTerminalChecks=@{}
try{
 $watch=[Diagnostics.Stopwatch]::StartNew();$proof=$null
 do{$proof=$observer.LongLifecycle($id,$path,$identity);if($proof.Ready){break};Start-Sleep -Milliseconds 15}while($watch.ElapsedMilliseconds -lt 10000)
 Require ($null -ne $proof -and $proof.Ready -and $proof.Lifecycle -ceq 'task_started') 'The synthetic active proof was not ready.'
 [IO.File]::AppendAllText($path,($terminal+"`n"),$utf8)
 $file=Get-Item -LiteralPath $path
 $state=[PSCustomObject]@{State='completed';StartKey='turn:turn-one';ObservedLength=[long]$file.Length;ObservedStamp=[long]$file.LastWriteTimeUtc.Ticks}
 [IO.File]::AppendAllText($path,($token+"`n"),$utf8)
 Require (-not (Confirm-CodexTerminal $id $state $path $identity)) 'A terminal was accepted without a later rollout lookup.'
 Require ($script:codexTerminalChecks.ContainsKey($id)) 'The later rollout check was not requested.'
 $script:codexRolloutSnapshot.CheckedTicks[$id]=[long]$script:codexTerminalChecks[$id].After+1
 [IO.File]::AppendAllText($path,($token+"`n"),$utf8)
 $script:appendAtFileStat=$true
 Require (Confirm-CodexTerminal $id $state $path $identity) 'Benign appends prevented a confirmed terminal.'
 $script:appendAtFileStat=$false
 Require ($script:forcedAppends -ge 2) 'The synthetic writer did not overlap both file checks.'
 [IO.File]::AppendAllText($path,'{"type":"event_msg","payload":',$utf8)
 Require (-not (Confirm-CodexTerminal $id $state $path $identity)) 'A partial later record was ignored.'
 [IO.File]::AppendAllText($path,('{"type":"token_count"}}'+"`n"),$utf8)
 Require (Confirm-CodexTerminal $id $state $path $identity) 'A complete benign later record prevented confirmation.'
 [IO.File]::AppendAllText($path,($newStart+"`n"),$utf8)
 Require (-not (Confirm-CodexTerminal $id $state $path $identity)) 'A newer turn was mistaken for the old terminal.'
 [IO.File]::Move($path,$backup)
 [IO.File]::WriteAllText($path,[IO.File]::ReadAllText($backup),$utf8)
 Require (-not (Confirm-CodexTerminal $id $state $path $identity)) 'A replacement source reused the old identity.'
 Write-Output 'Synthetic terminal: appends, later lookup, partial record, new turn and replacement passed.'
}finally{
 $observer.Dispose()
 foreach($item in @($path,$backup)){if([IO.File]::Exists($item)){[IO.File]::Delete($item)}}
 if([IO.Directory]::Exists($fixture)){[IO.Directory]::Delete($fixture)}
 if([Environment]::GetEnvironmentVariable('Path','User') -cne $userBefore -or [Environment]::GetEnvironmentVariable('Path','Machine') -cne $machineBefore){throw 'A persistent PATH changed during the synthetic test.'}
}
'@
& ([scriptblock]::Create(($definitions -join "`n")+"`n"+$checks))
