$ErrorActionPreference='Stop'
Add-Type -Path (Join-Path $PSScriptRoot '..\app\CodexRecentEventObserver.cs') -ErrorAction Stop
function Require([bool]$value,[string]$message) { if (-not $value) { throw $message } }
$tempRoot=[IO.Path]::GetFullPath([IO.Path]::GetTempPath()).TrimEnd('\')+'\'
$fixture=[IO.Path]::GetFullPath((Join-Path $tempRoot ('aitm-synthetic-overwrite-'+[guid]::NewGuid().ToString('N'))))
if (-not $fixture.StartsWith($tempRoot,[StringComparison]::OrdinalIgnoreCase) -or [IO.Directory]::Exists($fixture)) { throw 'Unsafe fixture path.' }
[void][IO.Directory]::CreateDirectory($fixture)
$sessions=Join-Path $fixture 'sessions'; [void][IO.Directory]::CreateDirectory($sessions)
$id='synthetic-rewrite'; $path=Join-Path $sessions ($id+'.jsonl'); $utf8=[Text.UTF8Encoding]::new($false)
$header=@{type='session_meta';payload=@{id=$id}} | ConvertTo-Json -Compress
$start=@{type='event_msg';payload=@{type='task_started';thread_id=$id;turn_id='turn-before'}} | ConvertTo-Json -Compress
$padding=@{type='response_item';payload=@{type='function_call_output';output=('x'*524288)}} | ConvertTo-Json -Compress -Depth 4
$old='{"type":"event_msg","payload":{"type":"token_count__","thread_id":"synthetic-rewrite","turn_id":"turn-before"}}'
$replacement='{"type":"event_msg","payload":{"type":"task_complete","thread_id":"synthetic-rewrite","turn_id":"turn-before"}}'
Require ($old.Length -eq $replacement.Length) 'Synthetic marker lengths differ.'
$writer=[IO.StreamWriter]::new($path,$false,$utf8)
try {
    $writer.WriteLine($header); $writer.WriteLine($start)
    for($i=0;$i -lt 3;$i++) { $writer.WriteLine($padding) }
    $writer.Flush(); $marker=[long]$writer.BaseStream.Position; $writer.WriteLine($old)
    for($i=0;$i -lt 7;$i++) { $writer.WriteLine($padding) }
} finally { $writer.Dispose() }
$initial=[long](Get-Item -LiteralPath $path).Length
$identity=[AITaskMonitor.CodexObservation.CodexRecentEventObserver]::CaptureHeaderIdentity($path,$id)
Require ([bool]$identity) 'The fixture identity is missing.'
$gate=[Threading.AutoResetEvent]::new($false)
$observer=[AITaskMonitor.CodexObservation.CodexRecentEventObserver]::new($sessions,$gate)
function State { return $observer.LongLifecycle($id,$path,$identity) }
function Step {
    $previous=[long](State).CheckCount; [void]$gate.Set(); $watch=[Diagnostics.Stopwatch]::StartNew()
    do { $state=State; if ([long]$state.CheckCount -gt $previous) { return $state }; Start-Sleep -Milliseconds 5 } while($watch.ElapsedMilliseconds -lt 10000)
    throw 'The gated reader did not advance.'
}
try {
    [void](State); [void](Step); $state=Step
    Require ($state.BytesScanned -gt 0) 'The reader did not begin the backward scan.'
    $writer=[IO.StreamWriter]::new($path,$true,$utf8)
    try { for($i=0;$i -lt 20;$i++) { $writer.WriteLine($padding) } } finally { $writer.Dispose() }
    $blockCount=[long][Math]::Ceiling([double]$initial/262144.0)
    $verifiedChecks=2*$blockCount
    while ([long]$state.CheckCount -lt $verifiedChecks) { $state=Step; Require (-not $state.Ready) 'The reader published before the mutation.' }
    Require ([long]$state.BytesScanned -eq $initial) 'The original region was not fully scanned.'
    $file=[IO.File]::Open($path,[IO.FileMode]::Open,[IO.FileAccess]::ReadWrite,([IO.FileShare]::ReadWrite -bor [IO.FileShare]::Delete))
    try {
        [void]$file.Seek($marker,[IO.SeekOrigin]::Begin); $bytes=$utf8.GetBytes($replacement); $file.Write($bytes,0,$bytes.Length)
        [void]$file.Seek(0,[IO.SeekOrigin]::End); $extra=$utf8.GetBytes('{"type":"event_msg","payload":{"type":"token_count"}}'+[char]10); $file.Write($extra,0,$extra.Length); $file.Flush()
    } finally { $file.Dispose() }
    $steps=0
    while (-not $state.Ready -and $steps -lt 500) { $state=Step; $steps++ }
    Require ($state.Ready -and $state.Lifecycle -ceq 'task_complete' -and $state.TurnId -ceq 'turn-before') 'An overwritten lifecycle record produced a stale proof or could not be recovered.'
    Write-Output ('A verified lifecycle overwrite with append was detected and recovered; steps='+$steps+'.')
} finally {
    $observer.Dispose(); $gate.Dispose()
    if ([IO.File]::Exists($path)) { [IO.File]::Delete($path) }
    if ([IO.Directory]::Exists($sessions)) { [IO.Directory]::Delete($sessions) }
    if ([IO.Directory]::Exists($fixture)) { [IO.Directory]::Delete($fixture) }
}
