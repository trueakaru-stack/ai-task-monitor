$ErrorActionPreference='Stop'
$userBefore=[Environment]::GetEnvironmentVariable('Path','User')
$machineBefore=[Environment]::GetEnvironmentVariable('Path','Machine')
$source=Join-Path $PSScriptRoot '..\app\CodexProgress.ps1'
Add-Type -Path (Join-Path $PSScriptRoot '..\app\CodexRecentEventObserver.cs') -ErrorAction Stop
$errors=$null
$ast=[Management.Automation.Language.Parser]::ParseFile($source,[ref]$null,[ref]$errors)
if($errors.Count){throw 'Application source could not be parsed.'}
$names=@('Prop','Codex-TurnStartIndex','Codex-FigmaCompleted','Codex-SafeLastText','Read-ObservedCodexTail',
 'Codex-ParseLastAgentActivity','Test-CodexBenignTokenSuffix','Codex-LastAgentActivity','Confirm-CodexTerminal')
$definitions=foreach($name in $names){
 $node=$ast.Find({param($item) $item -is [Management.Automation.Language.FunctionDefinitionAst] -and $item.Name -eq $name},$true)
 if($null -eq $node){throw ('Missing function: '+$name)};$node.Extent.Text
}
$checks=@'
function Require([bool]$condition,[string]$message){if(-not $condition){throw $message}}
$temp=[IO.Path]::GetFullPath([IO.Path]::GetTempPath()).TrimEnd('\')+'\'
$fixture=[IO.Path]::GetFullPath((Join-Path $temp ('aitm-consumer-suffix-'+[guid]::NewGuid().ToString('N'))))
if(-not $fixture.StartsWith($temp,[StringComparison]::OrdinalIgnoreCase) -or [IO.Directory]::Exists($fixture)){throw 'Unsafe synthetic fixture.'}
[void][IO.Directory]::CreateDirectory($fixture)
$utf8=[Text.UTF8Encoding]::new($false);$files=[Collections.Generic.List[string]]::new();$script:fixturePaths=@{}
$observer=[AITaskMonitor.CodexObservation.CodexRecentEventObserver]::new($fixture)
$script:codexRecentEventObserver=$observer
function Session-File([string]$id){return [string]$script:fixturePaths[$id]}
function New-Case([string]$id){
 $path=Join-Path $fixture ($id+'.jsonl');$files.Add($path);$script:fixturePaths[$id]=$path
 $header=@{type='session_meta';payload=@{id=$id}}|ConvertTo-Json -Compress
 $start=@{type='event_msg';payload=@{type='task_started';thread_id=$id;turn_id='turn-one'}}|ConvertTo-Json -Compress
 $summary=@{type='response_item';payload=@{type='reasoning';summary=@(@{type='summary_text';text='**Synthetic heading**'})}}|ConvertTo-Json -Compress -Depth 6
 [IO.File]::WriteAllText($path,(($header,$start,$summary -join [string][char]10)+[string][char]10),$utf8)
 $identity=[AITaskMonitor.CodexObservation.CodexRecentEventObserver]::CaptureHeaderIdentity($path,$id)
 $watch=[Diagnostics.Stopwatch]::StartNew();$proof=$null
 do{$proof=$observer.LongLifecycle($id,$path,$identity);if($proof.Ready){break};Start-Sleep -Milliseconds 15}while($watch.ElapsedMilliseconds -lt 10000)
 Require ($identity -and $proof.Ready -and $proof.Lifecycle -ceq 'task_started') 'A synthetic active proof was not established.'
 return [PSCustomObject]@{Id=$id;Path=$path;Identity=$identity;Proof=$proof}
}
function Append($case,[string]$value){[IO.File]::AppendAllText($case.Path,($value+[char]10),$utf8)}
$token='{"type":"event_msg","payload":{"type":"token_count"}}'
$terminal='{"type":"event_msg","payload":{"type":"task_complete","turn_id":"turn-one"}}'
$newTurn='{"type":"event_msg","payload":{"type":"task_started","turn_id":"turn-two"}}'
$unsafe='{"type":"response_item","payload":{"type":"reasoning","summary":[{"type":"summary_text","text":"PRIVATE_UNHEADED"}]}}'
$originalRead=(Get-Item Function:\Read-ObservedCodexTail).ScriptBlock;$script:syntheticOriginalRead=$originalRead
$readWrapper={
 param([string]$path,[string]$id,[int]$maxBytes,[bool]$requireComplete,[long]$length,[string]$digest,[long]$tailLength,[string]$tailDigest)
 $value=& $script:syntheticOriginalRead $path $id $maxBytes $requireComplete $length $digest $tailLength $tailDigest
 if($script:syntheticReadSuffix){[IO.File]::AppendAllText($path,($script:syntheticReadSuffix+[char]10),$utf8);$script:syntheticReadSuffix=''}
 return $value
}
try{
 foreach($kind in @('token','terminal','new-turn','unsafe')){
  $case=New-Case ('synthetic-'+$kind)
  $script:syntheticReadSuffix=switch($kind){'token'{$token}'terminal'{$terminal}'new-turn'{$newTurn}'unsafe'{$unsafe}}
  Set-Item Function:\Read-ObservedCodexTail $readWrapper
  $actual=Codex-LastAgentActivity $case.Id 'turn:turn-one' $case.Path $case.Identity $null $case.Proof
  Set-Item Function:\Read-ObservedCodexTail $originalRead
  Require (-not $script:syntheticReadSuffix) 'The synthetic append was not injected.'
  if($kind -ceq 'token'){Require ($actual -ceq 'Synthetic heading') 'A harmless token suffix hid the latest action.'}
  else{Require (-not $actual) ('A '+$kind+' suffix exposed an earlier action.')}
 }
 $blank=New-Case 'synthetic-blank';Append $blank ''
 Require (-not (Test-CodexBenignTokenSuffix $blank.Path $blank.Id $blank.Identity $blank.Proof)) 'A blank JSONL record was accepted.'
 $partial=New-Case 'synthetic-partial';[IO.File]::AppendAllText($partial.Path,'{"type":"event_msg"',$utf8)
 Require (-not (Test-CodexBenignTokenSuffix $partial.Path $partial.Id $partial.Identity $partial.Proof)) 'An incomplete suffix was accepted.'
 $duplicate=New-Case 'synthetic-duplicate';Append $duplicate '{"type":"event_msg","payload":{"type":"token_count","type":"task_complete"}}'
 Require (-not (Test-CodexBenignTokenSuffix $duplicate.Path $duplicate.Id $duplicate.Identity $duplicate.Proof)) 'Ambiguous JSON was accepted.'
 $foreign=New-Case 'synthetic-foreign';Append $foreign '{"type":"event_msg","payload":{"type":"token_count","turn_id":"other"}}'
 Require (-not (Test-CodexBenignTokenSuffix $foreign.Path $foreign.Id $foreign.Identity $foreign.Proof)) 'A different turn was accepted.'
 # A benign append does not make a changed byte in the proven tail safe.
 $changed=New-Case 'synthetic-tail-change'
 $padding='{"type":"response_item","payload":{"type":"function_call_output","output":"'+('x'*512)+'"}}'
 Append $changed $padding
 $changed.Proof=$observer.AdvanceLongSnapshot($changed.Id,$changed.Path,$changed.Identity,$changed.Proof)
 Require ([bool]$changed.Proof.Ready) 'The synthetic padding could not be included in the proof.'
 $contents=[IO.File]::ReadAllText($changed.Path,$utf8);$position=$contents.IndexOf('Synthetic heading',[StringComparison]::Ordinal)
 Require ($position -ge 0 -and $position -lt [long]$changed.Proof.FileLength-256) 'The synthetic activity is not outside the short anchor.'
 $stream=[IO.File]::Open($changed.Path,[IO.FileMode]::Open,[IO.FileAccess]::ReadWrite,([IO.FileShare]::ReadWrite -bor [IO.FileShare]::Delete))
 try{[void]$stream.Seek($position,[IO.SeekOrigin]::Begin);$stream.WriteByte([byte][char]'T');$stream.Flush()}finally{$stream.Dispose()}
 Append $changed $token
 Require (-not (Test-CodexBenignTokenSuffix $changed.Path $changed.Id $changed.Identity $changed.Proof)) 'A changed proven tail was accepted with a benign suffix.'
 $fake=New-Case 'synthetic-fake-proof'
 $fabricated=[PSCustomObject]@{Ready=$true;IdentityToken=$fake.Identity;Lifecycle='task_started';TurnId='turn-one';FileLength=$fake.Proof.FileLength;LastWriteUtcTicks=$fake.Proof.LastWriteUtcTicks;AnchorDigest=$fake.Proof.AnchorDigest;TailLength=$fake.Proof.TailLength;TailDigest=$fake.Proof.TailDigest}
 Require (-not (Codex-LastAgentActivity $fake.Id 'turn:turn-one' $fake.Path $fake.Identity $null $fabricated)) 'A fabricated proof was accepted without advancing it.'

 foreach($kind in @('token','new-turn')){
  $case=New-Case ('synthetic-terminal-'+$kind);Append $case $terminal
  $file=Get-Item -LiteralPath $case.Path
  $state=[PSCustomObject]@{State='completed';StartKey='turn:turn-one';ObservedLength=[long]$file.Length;ObservedStamp=$file.LastWriteTimeUtc.Ticks}
  Append $case $token
  $script:codexRolloutReader=[PSCustomObject]@{};$script:codexRolloutReader|Add-Member ScriptMethod RefreshSoon {param($id)}
  $script:codexRolloutPaths=@{};$script:codexRolloutPaths[$case.Id]=$case.Path
  $script:codexObservedStarts=@{};$script:codexObservedStarts[$case.Id]=[PSCustomObject]@{Path=$case.Path;StartKey='turn:turn-one';Identity=$case.Identity}
  $script:codexTerminalChecks=@{};$script:codexRolloutSnapshot=[PSCustomObject]@{CheckedTicks=@{}}
  $script:codexRecentEventObserver=$observer
  Require (-not (Confirm-CodexTerminal $case.Id $state $case.Path $case.Identity)) 'A terminal skipped the later index lookup.'
  $script:codexRolloutSnapshot.CheckedTicks[$case.Id]=[long]$script:codexTerminalChecks[$case.Id].After+1
  $proxy=[PSCustomObject]@{Inner=$observer}
  $proxy|Add-Member ScriptMethod LongLifecycle {param($id,$path,$identity) return $this.Inner.LongLifecycle($id,$path,$identity)}
  $proxy|Add-Member ScriptMethod AdvanceLongSnapshot {
   param($id,$path,$identity,$proof)
   $value=$this.Inner.AdvanceLongSnapshot($id,$path,$identity,$proof);$script:advanceCount++
   if($script:advanceCount -eq 2){[IO.File]::AppendAllText($path,($script:advanceSuffix+[char]10),$utf8)}
   return $value
  }
  $script:advanceCount=0;$script:advanceSuffix=if($kind -ceq 'token'){$token}else{$newTurn}
  $script:codexRecentEventObserver=$proxy
  $confirmed=Confirm-CodexTerminal $case.Id $state $case.Path $case.Identity
  Require ($script:advanceCount -eq 2) 'The synthetic final advance was not intercepted.'
  if($kind -ceq 'token'){Require $confirmed 'A harmless token after the final advance blocked confirmation.'}
  else{Require (-not $confirmed) 'A new turn after the final advance was hidden by the old terminal.'}
 }
 Write-Output 'Synthetic consumers: verified prefix, trailing token, newer activity, terminal, turn and invalid JSON passed.'
}finally{
 Set-Item Function:\Read-ObservedCodexTail $originalRead
 $observer.Dispose()
 foreach($item in $files){if([IO.File]::Exists($item)){[IO.File]::Delete($item)}}
 if([IO.Directory]::Exists($fixture)){[IO.Directory]::Delete($fixture)}
}
'@
try{& ([scriptblock]::Create(($definitions -join [Environment]::NewLine)+[Environment]::NewLine+$checks))}
finally{
 if([Environment]::GetEnvironmentVariable('Path','User') -cne $userBefore -or
    [Environment]::GetEnvironmentVariable('Path','Machine') -cne $machineBefore){throw 'A persistent PATH changed during the synthetic test.'}
}
