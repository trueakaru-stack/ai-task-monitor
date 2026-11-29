$ErrorActionPreference = 'Stop'
$source = Join-Path $PSScriptRoot '..\app\CodexProgress.ps1'
$tokens = $null; $parseErrors = $null
$ast = [Management.Automation.Language.Parser]::ParseFile($source, [ref]$tokens, [ref]$parseErrors)
if ($parseErrors.Count) { throw 'The application source failed to parse.' }
$definitions = foreach ($name in @('Prop', 'Lock-State', 'Read-TailText', 'Thread-State', 'Codex-Uncertain', 'Plan-Progress', 'Codex-IndexCandidates', 'Codex-SubagentMetadata', 'Codex-ReadSubagentMetadata', 'Codex-UnindexedCandidates', 'Group-CodexTasks', 'Codex-Tasks')) {
    $node = $ast.Find({ param($item) $item -is [Management.Automation.Language.FunctionDefinitionAst] -and $item.Name -eq $name }, $true)
    if ($null -eq $node) {
        if ($name -eq 'Codex-IndexCandidates') { continue }
        throw "Missing function: $name"
    }
    $node.Extent.Text
}
$root = [IO.Path]::GetFullPath((Join-Path ([IO.Path]::GetTempPath()) ('aitm-index-history-' + [Guid]::NewGuid().ToString('N'))))
$prefix = [IO.Path]::GetFullPath([IO.Path]::GetTempPath()).TrimEnd('\') + '\'
if (-not $root.StartsWith($prefix, [StringComparison]::OrdinalIgnoreCase)) { throw 'Unsafe test directory.' }
[void][IO.Directory]::CreateDirectory($root)
$checks = @'
$codexHome = $args[0]
$sessionIndex = Join-Path $codexHome 'session_index.jsonl'
$sessionsDirectory = Join-Path $codexHome 'sessions'
$lockDirectory = Join-Path $codexHome 'thread-writer-locks'
[void][IO.Directory]::CreateDirectory($lockDirectory)
$script:sessionDates = @{}
$script:sessionIndexLookup = @{}
$script:lifecycleState = @{}
$script:observedCodex = @{}
$script:lastCodexTasks = @()
$script:monitorStartedUtc = [DateTime]::UtcNow.AddSeconds(-5)
$sessionPath=Join-Path $codexHome 'synthetic-older-session.jsonl'
function Manual-Tasks($sessions) { return @{} }
function Codex-Plan([string]$id) { return @() }
function Codex-Activity([string]$id) { return '' }
function Codex-ObservedActivity([string]$id,[string]$key) { return 'Synthetic action' }
function Session-File([string]$id) { if($id -ceq 'older-active'){return $sessionPath};return '' }
function Append-Event([string]$type,[string]$turn){
    $record=@{timestamp=[DateTime]::UtcNow.ToString('o');type='event_msg';payload=@{type=$type;turn_id=$turn}}|ConvertTo-Json -Compress
    [IO.File]::AppendAllText($sessionPath,($record+"`n"),[Text.UTF8Encoding]::new($false))
}
$now = [DateTime]::UtcNow.ToString('o')
$records = New-Object 'Collections.Generic.List[string]'
$records.Add((@{id='older-active';thread_name='Synthetic older';updated_at=$now}|ConvertTo-Json -Compress))
for ($i=0; $i -lt 60; $i++) { $records.Add((@{id=('quiet-'+$i);thread_name='Synthetic quiet';updated_at=$now}|ConvertTo-Json -Compress)) }
[IO.File]::WriteAllLines($sessionIndex, $records, [Text.UTF8Encoding]::new($false))
$lockPath=Join-Path $lockDirectory 'older-active.lock'
[IO.File]::WriteAllText($sessionPath,'{"type":"session_meta","payload":{"id":"older-active"}}'+"`n",[Text.UTF8Encoding]::new($false))
$lock = [IO.File]::Open($lockPath, [IO.FileMode]::CreateNew, [IO.FileAccess]::ReadWrite, [IO.FileShare]::None)
try {
    if (@(Codex-Tasks | Where-Object { $_.Id -eq 'older-active' }).Count -ne 0) { throw 'A lock without a task start invented a task.' }
    Append-Event 'task_started' 'turn:test'
    [IO.File]::SetLastWriteTimeUtc($sessionPath,$script:monitorStartedUtc.AddHours(-1))
    $active = @(Codex-Tasks | Where-Object { $_.Id -eq 'older-active' -and $_.Active -and $_.Status -eq 'В работе' })
    if ($active.Count -ne 1) { throw 'A started session outside the last 50 index rows must remain visible as working.' }
    $again = @(Codex-Tasks | Where-Object { $_.Id -eq 'older-active' -and $_.Active -and $_.Status -eq 'В работе' })
    if ($again.Count -ne 1) { throw 'The older started session must remain visible on the next refresh.' }
    $records[0] = (@{id='older-active';thread_name='Synthetic renamed older task';updated_at=$now}|ConvertTo-Json -Compress)
    [IO.File]::WriteAllLines($sessionIndex, $records, [Text.UTF8Encoding]::new($false))
    $renamed = @(Codex-Tasks | Where-Object { $_.Id -eq 'older-active' -and $_.Title -eq 'Synthetic renamed older task' })
    if ($renamed.Count -ne 1) { throw 'A rewritten index must invalidate the older-session cache.' }
} finally { $lock.Dispose() }
[IO.File]::Delete($lockPath)
$started = @(Codex-Tasks | Where-Object { $_.Id -eq 'older-active' -and $_.Active })
if ($started.Count -ne 1) { throw 'A previously observed start must remain visible until a matching ending.' }
Append-Event 'task_complete' 'turn:test'
if (@(Codex-Tasks | Where-Object { $_.Id -eq 'older-active' }).Count -ne 0) { throw 'A matching completion did not remove the older task.' }
$restartedLock=[IO.File]::Open($lockPath,[IO.FileMode]::CreateNew,[IO.FileAccess]::ReadWrite,[IO.FileShare]::None)
try{
    Append-Event 'task_started' 'next'
    if (@(Codex-Tasks | Where-Object { $_.Id -eq 'older-active' -and $_.Active -and $_.StartKey -eq 'turn:next' }).Count -ne 1) { throw 'A newer turn was hidden by an older completion.' }
}finally{$restartedLock.Dispose()}
Write-Output 'Codex index: older active and previously observed sessions remain visible.'
'@
try { & ([scriptblock]::Create(($definitions -join "`n") + "`n" + $checks)) $root }
finally {
    if (Test-Path -LiteralPath $root) {
        $resolved = (Resolve-Path -LiteralPath $root).Path
        if ($resolved -ne $root -or -not $resolved.StartsWith($prefix, [StringComparison]::OrdinalIgnoreCase)) { throw 'Unsafe test cleanup path.' }
        Remove-Item -LiteralPath $resolved -Recurse -Force
    }
}
