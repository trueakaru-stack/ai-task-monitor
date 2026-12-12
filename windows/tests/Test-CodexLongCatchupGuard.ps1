$ErrorActionPreference='Stop'
Add-Type -Path (Join-Path $PSScriptRoot '..\app\CodexRecentEventObserver.cs') -ErrorAction Stop
function Require([bool]$value,[string]$message) { if (-not $value) { throw $message } }
$tempRoot=[IO.Path]::GetFullPath([IO.Path]::GetTempPath()).TrimEnd('\')+'\'
$fixture=[IO.Path]::GetFullPath((Join-Path $tempRoot ('aitm-gated-proof-'+[guid]::NewGuid().ToString('N'))))
if (-not $fixture.StartsWith($tempRoot,[StringComparison]::OrdinalIgnoreCase) -or [IO.Directory]::Exists($fixture)) { throw 'Unsafe fixture path.' }
[void][IO.Directory]::CreateDirectory($fixture)
$sessions=Join-Path $fixture 'sessions'; [void][IO.Directory]::CreateDirectory($sessions)
$id='synthetic-gated'; $path=Join-Path $sessions ($id+'.jsonl'); $utf8=[Text.UTF8Encoding]::new($false)
$header=@{type='session_meta';payload=@{id=$id}} | ConvertTo-Json -Compress
$start=@{type='event_msg';payload=@{type='task_started';thread_id=$id;turn_id='turn-before'}} | ConvertTo-Json -Compress
$padding=@{type='response_item';payload=@{type='function_call_output';output=('x'*524288)}} | ConvertTo-Json -Compress -Depth 4
$end=@{type='event_msg';payload=@{type='task_complete';thread_id=$id;turn_id='turn-before'}} | ConvertTo-Json -Compress
$next=@{type='event_msg';payload=@{type='task_started';thread_id=$id;turn_id='turn-after'}} | ConvertTo-Json -Compress
$writer=[IO.StreamWriter]::new($path,$false,$utf8)
try { $writer.WriteLine($header); $writer.WriteLine($start); for($i=0;$i -lt 10;$i++) { $writer.WriteLine($padding) } } finally { $writer.Dispose() }
$identity=[AITaskMonitor.CodexObservation.CodexRecentEventObserver]::CaptureHeaderIdentity($path,$id)
Require ([bool]$identity) 'The fixture identity is missing.'
$gate=[Threading.AutoResetEvent]::new($false)
$observer=[AITaskMonitor.CodexObservation.CodexRecentEventObserver]::new($sessions,$gate)
function State { return $observer.LongLifecycle($id,$path,$identity) }
function Step {
    $previous=[long](State).CheckCount
    [void]$gate.Set(); $watch=[Diagnostics.Stopwatch]::StartNew()
    do { $state=State; if ([long]$state.CheckCount -gt $previous) { return $state }; Start-Sleep -Milliseconds 5 } while($watch.ElapsedMilliseconds -lt 10000)
    throw 'The gated reader did not advance.'
}
try {
    [void](State)
    $state=Step; Require (-not $state.Ready -and $state.BytesScanned -eq 0) 'The first checkpoint did not initialize the cursor.'
    $state=Step; Require (-not $state.Ready -and $state.BytesScanned -gt 0) 'The gated reader did not begin the backward scan.'
    $scannedBefore=[long]$state.BytesScanned
    $writer=[IO.StreamWriter]::new($path,$true,$utf8)
    try { for($i=0;$i -lt 20;$i++) { $writer.WriteLine($padding) }; $writer.WriteLine($end); $writer.WriteLine($next) } finally { $writer.Dispose() }
    $state=Step
    Require (-not $state.Ready -and $state.BytesScanned -gt $scannedBefore) 'The amended reader reset during the large append.'
    $steps=0
    while (-not $state.Ready -and $steps -lt 500) { $state=Step; $steps++ }
    Require ($state.Ready -and $state.TurnId -ceq 'turn-after' -and $state.Lifecycle -ceq 'task_started') 'The large append did not reconcile the new turn.'
    $info=Get-Item -LiteralPath $path
    Require ([long]$state.FileLength -eq [long]$info.Length -and $state.TailLength -eq [Math]::Min([long]8388608,[long]$info.Length)) 'The proof does not cover the current snapshot and expected tail.'
    Write-Output ('Long proof: a 10 MiB append retained progress; steps='+$steps+'; terminal and new turn reconciled; proof-tail='+$state.TailLength+'.')
    [IO.File]::AppendAllText($path,'{"type":"event_msg","payload":',$utf8)
    $state=Step
    if($state.Ready){Require (-not $observer.AdvanceLongSnapshot($id,$path,$identity,$state).Ready) 'A partial event advanced an older proof.'}
    [IO.File]::AppendAllText($path,('{"type":"task_complete","thread_id":"'+$id+'","turn_id":"turn-after"}}'+[char]10),$utf8)
    $steps=0
    while ((-not $state.Ready -or $state.Lifecycle -cne 'task_complete' -or [long]$state.FileLength -ne [long](Get-Item -LiteralPath $path).Length) -and $steps -lt 500) { $state=Step; $steps++ }
    Require ($state.Ready -and $state.TurnId -ceq 'turn-after' -and $state.Lifecycle -ceq 'task_complete') 'A completed partial terminal was lost.'
    $foreign=@{type='event_msg';payload=@{type='task_started';thread_id='foreign-thread';turn_id='foreign-turn'}} | ConvertTo-Json -Compress
    [IO.File]::AppendAllText($path,($foreign+[char]10),$utf8)
    $state=Step
    if($state.Ready){Require (-not $observer.AdvanceLongSnapshot($id,$path,$identity,$state).Ready) 'A foreign-thread lifecycle advanced an older proof.'}
    Write-Output 'Partial event, matching terminal and foreign-thread lifecycle: passed.'
} finally {
    $observer.Dispose(); $gate.Dispose()
    if ([IO.File]::Exists($path)) { [IO.File]::Delete($path) }
    if ([IO.Directory]::Exists($sessions)) { [IO.Directory]::Delete($sessions) }
    if ([IO.Directory]::Exists($fixture)) { [IO.Directory]::Delete($fixture) }
}
