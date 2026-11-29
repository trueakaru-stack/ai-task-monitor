$ErrorActionPreference='Stop'
$workspace=[IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..\..')).TrimEnd('\')
$build=[IO.Path]::GetFullPath((Join-Path $workspace 'build'))
$fixture=[IO.Path]::GetFullPath((Join-Path $build ('synthetic-source-ui-'+[guid]::NewGuid().ToString('N'))))
if(-not $fixture.StartsWith($build+'\',[StringComparison]::OrdinalIgnoreCase) -or [IO.Directory]::Exists($fixture)){throw 'Unsafe synthetic fixture.'}
for($item=[IO.DirectoryInfo]::new($build);$null -ne $item;$item=$item.Parent){if($item.Exists -and (($item.Attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0)){throw 'Synthetic fixture parent is redirected.'}}
. (Join-Path $PSScriptRoot 'Path-State.ps1')
$userPath=Get-PersistentPathState 'User';$machinePath=Get-PersistentPathState 'Machine'
try{
[void][IO.Directory]::CreateDirectory($fixture)
$env:USERPROFILE=Join-Path $fixture 'profile';$env:LOCALAPPDATA=Join-Path $fixture 'local';$env:APPDATA=Join-Path $fixture 'roaming';$env:CODEX_HOME=Join-Path $fixture 'codex';$env:TEMP=$fixture;$env:TMP=$fixture;$env:PSModuleAnalysisCachePath=Join-Path $fixture 'module-analysis.cache'
foreach($folder in @($env:USERPROFILE,$env:LOCALAPPDATA,$env:APPDATA,$env:CODEX_HOME)){[void][IO.Directory]::CreateDirectory($folder)}
$now=[DateTime]::UtcNow;$when=$now.AddSeconds(5).ToString('o');$id='10000000-0000-0000-0000-000000000001'
$sessions=Join-Path $env:CODEX_HOME 'sessions';$dated=Join-Path (Join-Path (Join-Path $sessions $now.ToString('yyyy')) $now.ToString('MM')) $now.ToString('dd');$locks=Join-Path $env:CODEX_HOME 'thread-writer-locks'
[void][IO.Directory]::CreateDirectory($dated);[void][IO.Directory]::CreateDirectory($locks)
$entry=@{id=$id;thread_name='Synthetic root';updated_at=$when}|ConvertTo-Json -Compress
[IO.File]::WriteAllText((Join-Path $env:CODEX_HOME 'session_index.jsonl'),($entry+"`n"),[Text.UTF8Encoding]::new($false))
$meta=@{type='session_meta';payload=@{id=$id;source='vscode'}}|ConvertTo-Json -Compress
$start=@{timestamp=$when;type='event_msg';payload=@{type='task_started';turn_id='synthetic-turn'}}|ConvertTo-Json -Compress
$rollout=Join-Path $dated ('rollout-'+$now.ToString('yyyy-MM-ddTHH-mm-ss')+'-'+$id+'.jsonl')
[IO.File]::WriteAllText($rollout,($meta+"`n"+$start+"`n"),[Text.UTF8Encoding]::new($false))
[IO.File]::WriteAllText((Join-Path $locks ($id+'.lock')),'')
$claude=Join-Path $fixture 'claude-events.jsonl'
$oldClaudeTime=$now.AddMinutes(-2).ToString('o')
$prompt=@{timestamp=$oldClaudeTime;session_id='synthetic-claude';event='UserPromptSubmit';active=$true}|ConvertTo-Json -Compress
$action=@{timestamp=$oldClaudeTime;session_id='synthetic-claude';event='PreToolUse';active=$true;tool_name='Read'}|ConvertTo-Json -Compress
[IO.File]::WriteAllText($claude,($prompt+"`n"+$action+"`n"),[Text.UTF8Encoding]::new($false))
$snapshot=Join-Path $fixture 'compact.png'
$powershell=Join-Path ([Environment]::GetFolderPath('System')) 'WindowsPowerShell\v1.0\powershell.exe'
$app=Join-Path $workspace 'windows\app\CodexProgress.ps1'
$ready=Join-Path $fixture 'worker-ready.flag';$collectorLog=Join-Path $fixture 'worker-collector-stage.log'
$start=New-Object Diagnostics.ProcessStartInfo;$start.FileName=$powershell
$arguments=@('-NoProfile','-NonInteractive','-ExecutionPolicy','Bypass','-Sta','-File',('"'+$app+'"'),'-PreviewActiveTasks','2','-PreviewOffscreen','-CompactMode','-PreviewSourceWorker','-PreviewCompactPendingSourceUiTest',
 '-PreviewSourceFixtureRoot',('"'+$fixture+'"'),'-SnapshotFile',('"'+$snapshot+'"'),'-PreferencesFile',('"'+(Join-Path $fixture 'preferences.json')+'"'),
 '-DiagnosticDirectory',('"'+(Join-Path $fixture 'diagnostics')+'"'),'-ClaudeEventFile',('"'+$claude+'"'),'-PreviewStartupReadyFile',('"'+$ready+'"'),'-PreviewStartupDelayMilliseconds','1')
$start.Arguments=$arguments -join ' ';$start.UseShellExecute=$false;$start.CreateNoWindow=$true;$start.WindowStyle=[Diagnostics.ProcessWindowStyle]::Hidden
$start.RedirectStandardOutput=$true;$start.RedirectStandardError=$true
$startupWatch=[Diagnostics.Stopwatch]::StartNew()
$process=[Diagnostics.Process]::Start($start);$stdout=$process.StandardOutput.ReadToEndAsync();$stderr=$process.StandardError.ReadToEndAsync()
function Fail-SyntheticPreview([string]$reason){
 if(-not $process.HasExited){$process.Kill();[void]$process.WaitForExit(3000)}
 $stdoutText=if($stdout.Wait(2000)){$stdout.Result}else{'output still open'}
 $stderrText=if($stderr.Wait(2000)){$stderr.Result}else{'error output still open'}
 throw ($reason+'; exit='+$process.ExitCode+'; stdout='+$stdoutText+'; stderr='+$stderrText)
}
try{
 while(-not [IO.File]::Exists($ready) -and -not $process.HasExited -and $startupWatch.ElapsedMilliseconds -lt 90000){Start-Sleep -Milliseconds 25}
 if(-not [IO.File]::Exists($ready)){Fail-SyntheticPreview ('The synthetic application did not reach startup after '+$startupWatch.ElapsedMilliseconds+' ms.')}
 Write-Output ('Synthetic preview startup: '+$startupWatch.ElapsedMilliseconds+' ms.')
 $watch=[Diagnostics.Stopwatch]::StartNew();$collectorStages=''
 while(-not $process.HasExited -and $watch.ElapsedMilliseconds -lt 15000){
  if([IO.File]::Exists($collectorLog)){try{$collectorStages=[IO.File]::ReadAllText($collectorLog)}catch{$collectorStages=''}}
  if($collectorStages.Contains('claude-end') -and $collectorStages.Contains('snapshot-end')){break}
  Start-Sleep -Milliseconds 25
 }
 if(-not $collectorStages.Contains('claude-end') -or -not $collectorStages.Contains('snapshot-end')){Fail-SyntheticPreview 'The synthetic application did not finish its baseline snapshot.'}
 if((([IO.File]::GetAttributes($claude)) -band [IO.FileAttributes]::ReparsePoint) -ne 0){throw 'The synthetic Claude event file is redirected.'}
 $freshTime=[DateTime]::UtcNow.ToString('o')
 $freshPrompt=@{timestamp=$freshTime;session_id='synthetic-claude';event='UserPromptSubmit';active=$true}|ConvertTo-Json -Compress
 $freshAction=@{timestamp=$freshTime;session_id='synthetic-claude';event='PreToolUse';active=$true;tool_name='Read'}|ConvertTo-Json -Compress
 [IO.File]::AppendAllText($claude,($freshPrompt+"`n"+$freshAction+"`n"),[Text.UTF8Encoding]::new($false))
 if(-not $process.WaitForExit(30000)){Fail-SyntheticPreview 'The synthetic application did not exit.'}
 $outputText=$stdout.GetAwaiter().GetResult();$errorText=$stderr.GetAwaiter().GetResult()
 if($process.ExitCode -ne 0){throw ('The synthetic application check failed: '+$errorText)}
}finally{
 if(-not $process.HasExited){$process.Kill();[void]$process.WaitForExit(3000)}
 $process.Dispose()
}
$output=@($outputText -split "`r?`n" | Where-Object {$_})
if(-not [IO.File]::Exists($snapshot) -or -not [IO.File]::Exists((Join-Path $fixture 'pending-before.png')) -or -not [IO.File]::Exists((Join-Path $fixture 'pending-after.png')) -or
   -not @($output|Where-Object {$_ -like 'Pending source UI: compact click and rendered title switch *'}).Count -or
   -not @($output|Where-Object {$_ -ceq 'Pending source UI: window close preserved worker-owned readers, cancelled delivery and stopped the collector.'}).Count){throw 'The pending-source click, reader ownership, close, or snapshot was not verified.'}
$stages=@([IO.File]::ReadAllLines((Join-Path $fixture 'worker-stage.log')))
if(@($stages|Where-Object {$_ -like 'first-tick active=True error=False*'}).Count -ne 2 -or
   @($stages|Where-Object {$_ -ceq 'wait-exit'}).Count -ne 2 -or
   @($stages|Where-Object {$_ -ceq 'capture-after-finish'}).Count -ne 1){throw 'The isolated worker diagnostic stages were not observed.'}
$output
}finally{
 if(-not (Test-RawPathStateEqual $userPath (Get-PersistentPathState 'User')) -or
    -not (Test-RawPathStateEqual $machinePath (Get-PersistentPathState 'Machine'))){throw 'A persistent PATH changed during the synthetic check.'}
}
