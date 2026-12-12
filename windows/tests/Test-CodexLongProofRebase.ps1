$ErrorActionPreference='Stop'
Add-Type -Path (Join-Path $PSScriptRoot '..\app\CodexRecentEventObserver.cs') -ErrorAction Stop
function Require([bool]$value,[string]$message) { if (-not $value) { throw $message } }
$tempRoot=[IO.Path]::GetFullPath([IO.Path]::GetTempPath()).TrimEnd('\')+'\'
$fixture=[IO.Path]::GetFullPath((Join-Path $tempRoot ('aitm-synthetic-rebase-'+[guid]::NewGuid().ToString('N'))))
if (-not $fixture.StartsWith($tempRoot,[StringComparison]::OrdinalIgnoreCase) -or [IO.Directory]::Exists($fixture)) { throw 'Unsafe fixture path.' }
[void][IO.Directory]::CreateDirectory($fixture)
$sessions=Join-Path $fixture 'sessions'; [void][IO.Directory]::CreateDirectory($sessions)
$id='synthetic-rebase'; $path=Join-Path $sessions ($id+'.jsonl'); $utf8=[Text.UTF8Encoding]::new($false)
$header=@{type='session_meta';payload=@{id=$id}} | ConvertTo-Json -Compress
$start=@{type='event_msg';payload=@{type='task_started';thread_id=$id;turn_id='turn-one'}} | ConvertTo-Json -Compress
$padding=@{type='response_item';payload=@{type='function_call_output';output=('x'*524288)}} | ConvertTo-Json -Compress -Depth 4
$old='{"type":"event_msg","payload":{"type":"token_count__","thread_id":"synthetic-rebase","turn_id":"turn-one"}}'
$terminal='{"type":"event_msg","payload":{"type":"task_complete","thread_id":"synthetic-rebase","turn_id":"turn-one"}}'
Require ($old.Length -eq $terminal.Length) 'Synthetic marker lengths differ.'
$writer=[IO.StreamWriter]::new($path,$false,$utf8)
try {
    $writer.WriteLine($header); $writer.WriteLine($start)
    for($i=0;$i -lt 10;$i++) { $writer.WriteLine($padding) }
    $writer.Flush(); $marker=[long]$writer.BaseStream.Position; $writer.WriteLine($old)
    for($i=0;$i -lt 10;$i++) { $writer.WriteLine($padding) }
} finally { $writer.Dispose() }
$identity=[AITaskMonitor.CodexObservation.CodexRecentEventObserver]::CaptureHeaderIdentity($path,$id)
Require ([bool]$identity) 'The synthetic identity is missing.'
$gate=[Threading.AutoResetEvent]::new($false)
$observer=[AITaskMonitor.CodexObservation.CodexRecentEventObserver]::new($sessions,$gate)
function State { return $observer.LongLifecycle($id,$path,$identity) }
function Step {
    $previous=[long](State).CheckCount; [void]$gate.Set(); $watch=[Diagnostics.Stopwatch]::StartNew()
    do { $state=State; if ([long]$state.CheckCount -gt $previous) { return $state }; Start-Sleep -Milliseconds 5 } while($watch.ElapsedMilliseconds -lt 10000)
    throw 'The synthetic rebase reader did not advance.'
}
try {
    [void](State); $state=Step; $steps=1
    while (-not $state.Ready -and $steps -lt 500) { $state=Step; $steps++ }
    Require ($state.Ready -and $state.Lifecycle -ceq 'task_started' -and $state.TurnId -ceq 'turn-one') 'The initial long proof was not established.'
    $min=1000; $max=0; $watch=[Diagnostics.Stopwatch]::StartNew()
    for($round=0;$round -lt 24;$round++) {
        [IO.File]::AppendAllText($path,('{"type":"event_msg","payload":{"type":"token_count"}}'+[char]10),$utf8)
        $state=Step; $count=1
        while ((-not $state.Ready -or [long]$state.FileLength -ne [long](Get-Item -LiteralPath $path).Length) -and $count -lt 100) { $state=Step; $count++ }
        $info=Get-Item -LiteralPath $path
        Require ($state.Ready -and $state.Lifecycle -ceq 'task_started' -and $state.TurnId -ceq 'turn-one' -and [long]$state.FileLength -eq [long]$info.Length) 'A small append lost or altered the current proof.'
        $min=[Math]::Min($min,$count); $max=[Math]::Max($max,$count)
    }
    Require ($max -le 40 -and ($max-$min) -le 1) 'Rechecking work accumulated across successive small appends.'
    $updateMilliseconds=$watch.ElapsedMilliseconds
    Require (((Get-Item -LiteralPath $path).Length-$marker) -lt 8388608) 'The overwrite marker is no longer inside the rebased tail.'
    $file=[IO.File]::Open($path,[IO.FileMode]::Open,[IO.FileAccess]::ReadWrite,([IO.FileShare]::ReadWrite -bor [IO.FileShare]::Delete))
    try {
        [void]$file.Seek($marker,[IO.SeekOrigin]::Begin); $bytes=$utf8.GetBytes($terminal); $file.Write($bytes,0,$bytes.Length)
        [void]$file.Seek(0,[IO.SeekOrigin]::End); $extra=$utf8.GetBytes('{"type":"event_msg","payload":{"type":"token_count"}}'+[char]10); $file.Write($extra,0,$extra.Length); $file.Flush()
    } finally { $file.Dispose() }
    $state=Step; $steps=1
    if($state.Ready){Require (-not $observer.AdvanceLongSnapshot($id,$path,$identity,$state).Ready) 'A changed proven tail advanced an older proof.'}
    while ((-not $state.Ready -or $state.Lifecycle -cne 'task_complete' -or [long]$state.FileLength -ne [long](Get-Item -LiteralPath $path).Length) -and $steps -lt 500) { $state=Step; $steps++ }
    Require ($state.Ready -and $state.Lifecycle -ceq 'task_complete' -and $state.TurnId -ceq 'turn-one') 'The rebased tail failed to detect an overwritten terminal.'
    Write-Output ('Rebased proof: 24 small appends; steps-per-proof='+$min+'..'+$max+'; update-elapsed-ms='+$updateMilliseconds+'; in-tail rewrite detected and terminal recovered.')
} finally {
    $observer.Dispose(); $gate.Dispose()
    if ([IO.File]::Exists($path)) { [IO.File]::Delete($path) }
    if ([IO.Directory]::Exists($sessions)) { [IO.Directory]::Delete($sessions) }
    if ([IO.Directory]::Exists($fixture)) { [IO.Directory]::Delete($fixture) }
}
