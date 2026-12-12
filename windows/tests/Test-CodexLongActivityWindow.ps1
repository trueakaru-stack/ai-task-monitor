$ErrorActionPreference='Stop'
$source=Join-Path $PSScriptRoot '..\app\CodexProgress.ps1'
Add-Type -Path (Join-Path $PSScriptRoot '..\app\CodexRecentEventObserver.cs') -ErrorAction Stop
$tokens=$null; $errors=$null
$ast=[Management.Automation.Language.Parser]::ParseFile($source,[ref]$tokens,[ref]$errors)
if ($errors.Count) { throw 'Application source could not be parsed.' }
$definitions=foreach($name in @('Prop','Codex-TurnStartIndex','Codex-FigmaCompleted','Codex-SafeLastText','Read-ObservedCodexTail','Codex-ParseLastAgentActivity','Test-CodexBenignTokenSuffix','Codex-LastAgentActivity')) {
    $node=$ast.Find({ param($item) $item -is [Management.Automation.Language.FunctionDefinitionAst] -and $item.Name -eq $name },$true)
    if ($null -eq $node) { throw ('Missing function: '+$name) }
    $node.Extent.Text
}
$checks=@'
function Require([bool]$value,[string]$message) { if (-not $value) { throw $message } }
$tempRoot=[IO.Path]::GetFullPath([IO.Path]::GetTempPath()).TrimEnd('\')+'\'
$fixture=[IO.Path]::GetFullPath((Join-Path $tempRoot ('aitm-long-activity-window-'+[guid]::NewGuid().ToString('N'))))
if (-not $fixture.StartsWith($tempRoot,[StringComparison]::OrdinalIgnoreCase) -or [IO.Directory]::Exists($fixture)) { throw 'Unsafe fixture path.' }
[void][IO.Directory]::CreateDirectory($fixture)
$sessions=Join-Path $fixture 'sessions'; [void][IO.Directory]::CreateDirectory($sessions)
$id='synthetic-window'; $path=Join-Path $sessions ($id+'.jsonl'); $utf8=[Text.UTF8Encoding]::new($false)
function Session-File([string]$requestedId) { if ($requestedId -ceq $id) { return $path }; return '' }
function Json($value) { return $value | ConvertTo-Json -Compress -Depth 8 }
$header=Json @{type='session_meta';payload=@{id=$id}}
$start=Json @{type='event_msg';payload=@{type='task_started';thread_id=$id;turn_id='turn-one'}}
$padding=Json @{type='response_item';payload=@{type='function_call_output';output=('x'*524288)}}
$summary=Json @{type='event_msg';payload=@{type='item_completed';thread_id=$id;turn_id='turn-one';item=@{type='Reasoning';summary_text=@('**Synthetic safe heading**');raw_content=@('SYNTHETIC_PRIVATE_BODY')}}}
$foreignThread=Json @{type='event_msg';payload=@{type='item_completed';thread_id='foreign-thread';turn_id='turn-one';item=@{type='Reasoning';summary_text=@('**FOREIGN_THREAD_MARKER**')}}}
$foreignTurn=Json @{type='event_msg';payload=@{type='item_completed';thread_id=$id;turn_id='foreign-turn';item=@{type='Reasoning';summary_text=@('**FOREIGN_TURN_MARKER**')}}}
$writer=[IO.StreamWriter]::new($path,$false,$utf8)
try {
    $writer.WriteLine($header); $writer.WriteLine($start)
    for($i=0;$i -lt 14;$i++) { $writer.WriteLine($padding) }
    $writer.Flush(); $headingOffset=[long]$writer.BaseStream.Position
    $writer.WriteLine($summary); $writer.WriteLine($foreignThread); $writer.WriteLine($foreignTurn)
    for($i=0;$i -lt 6;$i++) { $writer.WriteLine($padding) }
} finally { $writer.Dispose() }
$identity=[AITaskMonitor.CodexObservation.CodexRecentEventObserver]::CaptureHeaderIdentity($path,$id)
Require ([bool]$identity) 'The synthetic source identity is unavailable.'
$length=[long](Get-Item -LiteralPath $path).Length
Require (($length-$headingOffset) -gt 2097152 -and ($length-$headingOffset) -lt 8388608) 'The activity fixture is outside the required 2-8 MiB window.'
$gate=[Threading.AutoResetEvent]::new($false)
$observer=[AITaskMonitor.CodexObservation.CodexRecentEventObserver]::new($sessions,$gate)
$script:codexRecentEventObserver=$observer; $script:codexLastAgentCache=@{}
function State { return $observer.LongLifecycle($id,$path,$identity) }
function Step {
    $previous=[long](State).CheckCount; [void]$gate.Set(); $watch=[Diagnostics.Stopwatch]::StartNew()
    do { $state=State; if ([long]$state.CheckCount -gt $previous) { return $state }; Start-Sleep -Milliseconds 5 } while($watch.ElapsedMilliseconds -lt 10000)
    throw 'The synthetic proof reader did not advance.'
}
function WaitProof([string]$turn) {
    $state=State
    for($i=0;$i -lt 500;$i++) {
        $item=Get-Item -LiteralPath $path
        if ($state.Ready -and $state.TurnId -ceq $turn -and [long]$state.FileLength -eq [long]$item.Length -and $state.LastWriteUtcTicks -eq $item.LastWriteTimeUtc.Ticks) { return $state }
        $state=Step
    }
    throw 'The synthetic proof did not reach the requested turn and version.'
}
try {
    [void](State); $proof=WaitProof 'turn-one'
    Require ($proof.Lifecycle -ceq 'task_started' -and $proof.TailLength -eq 8388608) 'The active turn or eight-MiB tail is not confirmed.'
    $actual=Codex-LastAgentActivity $id 'turn:turn-one' $path $identity $null $proof
    Require ($actual -ceq 'Synthetic safe heading') 'A safe heading 2-8 MiB back was lost, or another thread, turn or private body was exposed.'
    Require (-not (Codex-LastAgentActivity $id 'turn:turn-one' ($path+'.other') $identity $null $proof)) 'A different selected source was trusted.'

    # Mutate a byte inside the proven eight-MiB tail but outside its last two MiB.
    # The previous proof must no longer authorize the old activity.
    $file=[IO.File]::Open($path,[IO.FileMode]::Open,[IO.FileAccess]::ReadWrite,([IO.FileShare]::ReadWrite -bor [IO.FileShare]::Delete))
    try {
        [void]$file.Seek($headingOffset+8,[IO.SeekOrigin]::Begin); $original=$file.ReadByte()
        [void]$file.Seek($headingOffset+8,[IO.SeekOrigin]::Begin); $file.WriteByte([byte]($original -bxor 1)); $file.Flush()
    } finally { $file.Dispose() }
    Require (-not (Codex-LastAgentActivity $id 'turn:turn-one' $path $identity $null $proof)) 'A changed byte outside the previous two-MiB tail was trusted.'
    $file=[IO.File]::Open($path,[IO.FileMode]::Open,[IO.FileAccess]::ReadWrite,([IO.FileShare]::ReadWrite -bor [IO.FileShare]::Delete))
    try { [void]$file.Seek($headingOffset+8,[IO.SeekOrigin]::Begin); $file.WriteByte([byte]$original); $file.Flush() } finally { $file.Dispose() }
    $proof=WaitProof 'turn-one'
    Require ((Codex-LastAgentActivity $id 'turn:turn-one' $path $identity $null $proof) -ceq 'Synthetic safe heading') 'A restored source did not regain its own safe heading.'

    $unsafe=Json @{type='event_msg';payload=@{type='item_completed';thread_id=$id;turn_id='turn-one';item=@{type='Reasoning';summary_text=@('**password=SYNTHETIC_PRIVATE_TOKEN**')}}}
    [IO.File]::AppendAllText($path,($unsafe+[char]10),$utf8)
    $proof=$observer.AdvanceLongSnapshot($id,$path,$identity,$proof)
    Require ($proof.Ready) 'The unsafe synthetic event could not be reconciled.'
    Require (-not (Codex-LastAgentActivity $id 'turn:turn-one' $path $identity $null $proof)) 'An unsafe heading or older activity was exposed.'
    $terminal=Json @{type='event_msg';payload=@{type='task_complete';thread_id=$id;turn_id='turn-one'}}
    [IO.File]::AppendAllText($path,($terminal+[char]10),$utf8)
    $proof=$observer.AdvanceLongSnapshot($id,$path,$identity,$proof)
    Require ($proof.Ready -and $proof.Lifecycle -ceq 'task_complete') 'The matching terminal was not reconciled.'
    Require (-not (Codex-LastAgentActivity $id 'turn:turn-one' $path $identity $null $proof)) 'A completed turn retained an activity.'
    $newStart=Json @{type='event_msg';payload=@{type='task_started';thread_id=$id;turn_id='turn-two'}}
    $newSummary=Json @{type='event_msg';payload=@{type='item_completed';thread_id=$id;turn_id='turn-two';item=@{type='Reasoning';summary_text=@('**Synthetic second-turn heading**')}}}
    [IO.File]::AppendAllText($path,($newStart+[char]10+$newSummary+[char]10),$utf8)
    $proof=$observer.AdvanceLongSnapshot($id,$path,$identity,$proof)
    Require ($proof.Ready -and $proof.TurnId -ceq 'turn-two' -and $proof.Lifecycle -ceq 'task_started') 'The new turn was not reconciled.'
    Require (-not (Codex-LastAgentActivity $id 'turn:turn-one' $path $identity $null $proof)) 'The previous turn leaked after a new turn started.'
    Require ((Codex-LastAgentActivity $id 'turn:turn-two' $path $identity $null $proof) -ceq 'Synthetic second-turn heading') 'The new turn lost its own heading.'

    [IO.File]::AppendAllText($path,'{"type":"event_msg","payload":',$utf8)
    Require (-not (Codex-LastAgentActivity $id 'turn:turn-two' $path $identity $null $proof)) 'An incomplete append reused an older activity.'
    [IO.File]::AppendAllText($path,('{"type":"token_count"}}'+[char]10),$utf8)
    $proof=$observer.AdvanceLongSnapshot($id,$path,$identity,$proof)
    Require ($proof.Ready) 'The completed synthetic append was not reconciled.'
    Require ((Codex-LastAgentActivity $id 'turn:turn-two' $path $identity $null $proof) -ceq 'Synthetic second-turn heading') 'The same-turn activity did not return after a completed append.'
    Write-Output 'Long activity window: 2-8 MiB heading, full-tail integrity, source and turn isolation, partial events, lifecycle and privacy passed.'
} finally {
    $observer.Dispose(); $gate.Dispose()
    if ([IO.File]::Exists($path)) { [IO.File]::Delete($path) }
    if ([IO.Directory]::Exists($sessions)) { [IO.Directory]::Delete($sessions) }
    if ([IO.Directory]::Exists($fixture)) { [IO.Directory]::Delete($fixture) }
}
'@
& ([scriptblock]::Create(($definitions -join [string][char]10)+[string][char]10+$checks))
