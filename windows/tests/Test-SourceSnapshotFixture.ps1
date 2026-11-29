param([string]$FixtureRoot='', [string]$FixtureToken='')
$ErrorActionPreference='Stop'
. (Join-Path $PSScriptRoot 'SourceWorkerTestHelpers.ps1')
$workspace=[IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..\..')).TrimEnd('\')
$build=[IO.Path]::GetFullPath((Join-Path $workspace 'build'))
if(-not $FixtureRoot){
 $fixture=[IO.Path]::GetFullPath((Join-Path $build ('synthetic-snapshot-'+[guid]::NewGuid().ToString('N'))))
 if(-not $fixture.StartsWith($build+'\',[StringComparison]::OrdinalIgnoreCase) -or [IO.Directory]::Exists($fixture)){throw 'Unsafe synthetic fixture.'}
 for($item=[IO.DirectoryInfo]::new($build);$null -ne $item;$item=$item.Parent){if($item.Exists -and (($item.Attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0)){throw 'Synthetic fixture parent is redirected.'}}
 [void][IO.Directory]::CreateDirectory($fixture)
 $token=[guid]::NewGuid().ToString('N');[IO.File]::WriteAllText((Join-Path $fixture '.snapshot-fixture'),$token)
 $env:USERPROFILE=Join-Path $fixture 'profile';$env:LOCALAPPDATA=Join-Path $fixture 'local';$env:APPDATA=Join-Path $fixture 'roaming';$env:TEMP=$fixture;$env:TMP=$fixture;$env:PSModuleAnalysisCachePath=Join-Path $fixture 'module-analysis.cache'
 foreach($folder in @($env:USERPROFILE,$env:LOCALAPPDATA,$env:APPDATA)){[void][IO.Directory]::CreateDirectory($folder)}
 $powershell=Join-Path ([Environment]::GetFolderPath('System')) 'WindowsPowerShell\v1.0\powershell.exe'
 # Only the verified synthetic child is stopped if initialization or a worker
 # cannot finish. Preserve its stage markers before the CI's outer timeout.
 foreach($argument in @($PSCommandPath,$fixture,$token)){if($argument.Contains('"') -or $argument.EndsWith('\')){throw 'Unsupported synthetic argument.'}}
 $childInfo=[Diagnostics.ProcessStartInfo]::new()
 $childInfo.FileName=$powershell
 $childInfo.Arguments=(@('-NoProfile','-NonInteractive','-ExecutionPolicy','Bypass','-File',$PSCommandPath,'-FixtureRoot',$fixture,'-FixtureToken',$token) | ForEach-Object {'"'+$_+'"'}) -join ' '
 $childInfo.UseShellExecute=$false;$childInfo.CreateNoWindow=$true
 $childInfo.RedirectStandardOutput=$true;$childInfo.RedirectStandardError=$true
 $child=[Diagnostics.Process]::Start($childInfo)
 try{
  $childOutput=$child.StandardOutput.ReadToEndAsync();$childError=$child.StandardError.ReadToEndAsync()
  $exited=$child.WaitForExit(120000)
  if(-not $exited){
   try{if(-not $child.HasExited){$child.Kill()}}catch{if(-not $child.HasExited){throw}}
   [void]$child.WaitForExit(5000)
  }
  $stages=foreach($name in @('fixture-stage.log','worker-collector-stage.log')){
   $path=[IO.Path]::Combine($fixture,$name)
   if([IO.File]::Exists($path)){[IO.File]::ReadAllText($path)}
  }
  if(-not $exited){throw ('The synthetic fixture child timed out. Stages: '+($stages -join ' | '))}
  # A descendant may retain an inherited pipe even after the direct child
  # exits. A blocked drain must fail rather than hang the surrounding CI job.
  $outputClosed=$childOutput.Wait(2000);$errorClosed=$childError.Wait(2000)
  if(-not $outputClosed -or -not $errorClosed){throw ('The synthetic fixture output did not close. Stages: '+($stages -join ' | '))}
  if($child.ExitCode -ne 0){
   throw ('The synthetic fixture child failed with exit code '+$child.ExitCode+'. Stages: '+($stages -join ' | '))
  }
  Write-Output 'Synthetic Codex and Claude files: collected on the background owner and transferred to the UI snapshot.'
 }finally{$child.Dispose()}
 exit 0
}
$fixture=[IO.Path]::GetFullPath($FixtureRoot)
if(-not $fixture.StartsWith($build+'\synthetic-snapshot-',[StringComparison]::OrdinalIgnoreCase) -or $FixtureToken -cnotmatch '^[0-9a-f]{32}$' -or
   -not [IO.File]::Exists((Join-Path $fixture '.snapshot-fixture')) -or [IO.File]::ReadAllText((Join-Path $fixture '.snapshot-fixture')) -cne $FixtureToken){throw 'Unverified synthetic fixture.'}
if((([IO.File]::GetAttributes($fixture)) -band [IO.FileAttributes]::ReparsePoint) -ne 0 -or (([IO.File]::GetAttributes((Join-Path $fixture '.snapshot-fixture'))) -band [IO.FileAttributes]::ReparsePoint) -ne 0){throw 'Synthetic fixture is redirected.'}
for($item=[IO.DirectoryInfo]::new($build);$null -ne $item;$item=$item.Parent){if($item.Exists -and (($item.Attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0)){throw 'Synthetic fixture parent is redirected.'}}
$fixtureClock=[Diagnostics.Stopwatch]::StartNew()
function Write-FixtureStage([string]$name){
 $line=$name+' elapsed-ms='+$fixtureClock.ElapsedMilliseconds
 [IO.File]::AppendAllText([IO.Path]::Combine($fixture,'fixture-stage.log'),($line+"`n"),[Text.UTF8Encoding]::new($false))
}
Write-FixtureStage 'verified'
$env:USERPROFILE=Join-Path $fixture 'profile';$env:LOCALAPPDATA=Join-Path $fixture 'local';$env:APPDATA=Join-Path $fixture 'roaming';$env:TEMP=$fixture;$env:TMP=$fixture;$env:PSModuleAnalysisCachePath=Join-Path $fixture 'module-analysis.cache'
$env:DSH_HOME=Join-Path $fixture 'dsh';$env:HERMES_HOME=Join-Path $fixture 'hermes';$env:KIMI_CODE_HOME=Join-Path $fixture 'kimi'
$env:PATH=[Environment]::GetFolderPath('System')
foreach($folder in @($env:USERPROFILE,$env:LOCALAPPDATA,$env:APPDATA)){[void][IO.Directory]::CreateDirectory($folder)}
$appRoot=Join-Path $workspace 'windows\app';$source=Join-Path $appRoot 'CodexProgress.ps1'
Write-FixtureStage 'add-type-start'
Add-Type -Path (Join-Path $appRoot 'SnapshotMailbox.cs') -ErrorAction Stop
Write-FixtureStage 'add-type-end'
$tokens=$null;$errors=$null;$ast=[Management.Automation.Language.Parser]::ParseFile($source,[ref]$tokens,[ref]$errors)
if($errors.Count){throw 'Application source did not parse.'}
$definitions=foreach($node in $ast.EndBlock.Statements){if($node -is [Management.Automation.Language.FunctionDefinitionAst]){$node.Extent.Text.Replace('$PSScriptRoot','$script:workerAppRoot')}}
Write-FixtureStage 'definitions-ready'
function Require([bool]$condition,[string]$message){if(-not $condition){throw $message}}
$codexRoot=Join-Path $fixture 'codex';$sessions=Join-Path $codexRoot 'sessions';$locks=Join-Path $codexRoot 'thread-writer-locks';$today=[DateTime]::UtcNow
$dated=Join-Path (Join-Path (Join-Path $sessions $today.ToString('yyyy')) $today.ToString('MM')) $today.ToString('dd')
[void][IO.Directory]::CreateDirectory($dated);[void][IO.Directory]::CreateDirectory($locks)
$id='10000000-0000-0000-0000-000000000001';$when=$today.ToString('o')
$index=Join-Path $codexRoot 'session_index.jsonl';$entry=@{id=$id;thread_name='Synthetic root';updated_at=$when}|ConvertTo-Json -Compress
[IO.File]::WriteAllText($index,($entry+"`n"),[Text.UTF8Encoding]::new($false))
$rollout=Join-Path $dated ('rollout-'+$today.ToString('yyyy-MM-ddTHH-mm-ss')+'-'+$id+'.jsonl')
$meta=@{type='session_meta';payload=@{id=$id;source='vscode'}}|ConvertTo-Json -Compress
$start=@{timestamp=$when;type='event_msg';payload=@{type='task_started';turn_id='synthetic-turn'}}|ConvertTo-Json -Compress
[IO.File]::WriteAllText($rollout,($meta+"`n"+$start+"`n"),[Text.UTF8Encoding]::new($false))
$claude=Join-Path $fixture 'claude-events.jsonl'
$prompt=@{timestamp=$when;session_id='synthetic-claude';event='UserPromptSubmit';active=$true}|ConvertTo-Json -Compress
$action=@{timestamp=$when;session_id='synthetic-claude';event='PreToolUse';active=$true;tool_name='Read'}|ConvertTo-Json -Compress
[IO.File]::WriteAllText($claude,($prompt+"`n"+$action+"`n"),[Text.UTF8Encoding]::new($false))
$files=@{};$dates=[hashtable]::Synchronized(@{})
$discovery=[PSCustomObject]@{Gate=[object]::new();Files=$files;Rollouts=$null;LastScanTicks=[long]0;Attempted=$false;ScanFailed=$false;RetrySeconds=5;HotUntilTicks=[long]0;IndexVersions=@{};DatedMisses=@{};RolloutMisses=@{}}
$initial=@{
 codexHome=$codexRoot;sessionIndex=$index;sessionsDirectory=$sessions;lockDirectory=$locks;claudeEventPath=$claude;claudeLegacyEventPath='';ClaudeEventFile=$claude;SnapshotFile='';PreviewActiveTasks=-1;PreviewSources=$false;ProgressFile=''
 sessionFiles=$files;sessionDates=$dates;sessionDiscovery=$discovery;sessionIndexLookup=@{};planCache=@{};planConfirmations=@{};lifecycleState=@{};observedCodex=@{};monitorStartedUtc=$today.AddSeconds(-2);lastCodexTasks=@()
 codexSourcePartial=$false;codexCoverageLimited=$false;codexTitleReader=$null;codexRolloutReader=$null;codexRolloutPaths=@{};codexRolloutSnapshot=$null;codexObservedStarts=@{};codexTerminalChecks=@{};codexRecentEventObserver=$null;codexRootEvidenceReader=$null;lastClaudeTasks=@()
 externalProviderController=$null;externalProviderModulesAvailable=$false;lastExternalTasks=@();seenExternalConnections=@{};kimiModulesAvailable=$false;kimiController=$null;deepSeekModulesAvailable=$false;deepSeekController=$null;hermesModulesAvailable=$false;hermesController=$null;codexCloudModulesAvailable=$false;codexCloudController=$null;resolvedLanguage='ru';translations=@{};isStoreEdition=$false
}
. (Join-Path $appRoot 'integrations\ProviderEventView.ps1')
. (Join-Path $appRoot 'integrations\ProviderRuntime.ps1')
. (Join-Path $appRoot 'integrations\KimiRuntime.ps1')
. (Join-Path $appRoot 'integrations\DeepSeekRuntime.ps1')
. (Join-Path $appRoot 'integrations\HermesRuntime.ps1')
. (Join-Path $appRoot 'integrations\CodexCloudRuntime.ps1')
foreach($module in @('DiagnosticPolicy.ps1','DiagnosticStore.ps1','LoopDetection.ps1','DiagnosticCollector.ps1','DiagnosticRuntime.ps1')){. (Join-Path $appRoot $module)}
$initial.externalProviderModulesAvailable=$true;$initial.externalProviderController=New-ExternalProviderController -PipeName ('synthetic-'+[guid]::NewGuid().ToString('N'))
$discoveryGates=@{}
foreach($provider in @('kimi','deepseek','hermes')){
 $prefix='Local\AITM-Discovery-'+[guid]::NewGuid().ToString('N')
 $discoveryGates[$provider]=[PSCustomObject]@{EnteredName=($prefix+'-entered');ReleaseName=($prefix+'-release');Entered=[Threading.EventWaitHandle]::new($false,[Threading.EventResetMode]::ManualReset,($prefix+'-entered'));Release=[Threading.EventWaitHandle]::new($false,[Threading.EventResetMode]::ManualReset,($prefix+'-release'))}
}
$initial.kimiModulesAvailable=$true;$initial.kimiController=New-KimiMonitorController -AppRoot $appRoot -FixtureDiscoveryGate $discoveryGates.kimi
$initial.deepSeekModulesAvailable=$true;$initial.deepSeekController=New-DeepSeekMonitorController -AppRoot $appRoot -FixtureDiscoveryGate $discoveryGates.deepseek
$initial.hermesModulesAvailable=$true;$initial.hermesController=New-HermesMonitorController -AppRoot $appRoot -FixtureDiscoveryGate $discoveryGates.hermes
$initial.codexCloudModulesAvailable=$true;$initial.codexCloudController=New-CodexCloudController
$initial.diagnosticModulesAvailable=$true;$initial.diagnosticDirectory=Join-Path $fixture 'diagnostics';$initial.diagnosticError=''
$initial.sourceFixtureEnabled=$true
$workerStages=[Collections.Concurrent.ConcurrentQueue[string]]::new()
$initial.workerFixtureStages=$workerStages;$initial.workerFixtureStageFile=Join-Path $fixture 'worker-collector-stage.log'
$initial.diagnosticRuntime=New-DiagnosticRuntime -Directory $initial.diagnosticDirectory -Since ([DateTimeOffset]$today.AddSeconds(-2)) -Now ([DateTimeOffset]$today)
Write-FixtureStage 'runtime-ready'
$mailbox=[AITaskMonitor.Snapshots.SnapshotMailbox]::new();$runspace=[RunspaceFactory]::CreateRunspace();$runspace.Open()
$worker=[PowerShell]::Create();$worker.Runspace=$runspace
[void]$worker.AddCommand((Join-Path $appRoot 'SourceSnapshotWorker.ps1')).AddParameter('Mailbox',$mailbox).AddParameter('Initial',$initial).AddParameter('Definitions',($definitions -join "`n")).AddParameter('ApplicationRoot',$appRoot)
$async=$worker.BeginInvoke()
Write-FixtureStage 'worker-started'
try{
 [void]$mailbox.RequestRefresh(0);$clock=[Diagnostics.Stopwatch]::StartNew();$result=$null
 do{$result=$mailbox.Consume();if($null -ne $result -or $async.IsCompleted){break};[Threading.Thread]::Yield()|Out-Null}while($clock.ElapsedMilliseconds -lt 15000)
 if($null -eq $result -and $async.IsCompleted){try{$worker.EndInvoke($async)|Out-Null}catch{Write-Output ('Synthetic worker failure: '+[string]$_)};foreach($errorItem in $worker.Streams.Error){Write-Output ('Synthetic worker error: '+[string]$errorItem)}}
 if($null -eq $result){
  $errorTypes=Get-CompletedSourceWorkerErrorTypes $worker $async
  throw ('The source worker did not publish the synthetic snapshot; completed='+$async.IsCompleted+'; errors='+$errorTypes+'; stages='+(@($workerStages.ToArray()) -join ' | '))
 }
 Write-FixtureStage 'first-snapshot-received'
 $decoded=[Management.Automation.PSSerializer]::Deserialize($result.Payload)
 Require (-not $decoded.Error -and $null -ne $decoded.Snapshot) 'The source worker failed to collect synthetic sources.'
 Require ($null -eq $decoded.Snapshot.PSObject.Properties['DiagnosticTasks']) 'Internal diagnostic tasks leaked into the UI snapshot.'
 $tasks=@($decoded.Snapshot.Tasks)
 Require (@($tasks|Where-Object {$_.Id -ceq $id -and $_.Title -ceq 'Synthetic root'}).Count -eq 1 -and @($tasks|Where-Object {$_.Id -ceq 'claude:synthetic-claude'}).Count -eq 1) 'The worker lost a synthetic Codex or Claude task.'
 foreach($provider in @('kimi','deepseek','hermes')){
  Require ($discoveryGates[$provider].Entered.WaitOne(10000) -and -not $discoveryGates[$provider].Release.WaitOne(0)) 'A synthetic provider discovery did not remain blocked while the main snapshot arrived.'
 }
 Require (@($tasks|Where-Object {$_.Updated -isnot [DateTime] -or $_.Started -isnot [DateTime]}).Count -eq 0) 'Snapshot transfer changed task timestamps.'
 Require ($null -ne $decoded.Views.Cloud -and $null -ne $decoded.Views.Kimi -and $null -ne $decoded.Views.DeepSeek -and $null -ne $decoded.Views.Hermes) 'A source controller view was lost in transfer.'
 Require ($null -ne $decoded.Views.Diagnostics -and $decoded.Views.Diagnostics.Key -is [byte[]] -and $decoded.Views.Diagnostics.Key.Length -eq 32 -and $decoded.Views.Diagnostics.LoopStates -is [hashtable]) 'Diagnostic settings or loop state did not transfer safely.'
 Require (-not $decoded.Views.DiagnosticError) ('Synthetic diagnostics did not update in the collector: '+[string]$decoded.Views.DiagnosticError)
 Save-DiagnosticSettings -Directory $initial.diagnosticDirectory -LoopThreshold 7
 $generation=$mailbox.Enqueue('diagnostic-settings','','reload',0);$clock.Restart();$changed=$null
 do{$changed=$mailbox.Consume();if($null -ne $changed){break};[Threading.Thread]::Yield()|Out-Null}while($clock.ElapsedMilliseconds -lt 10000)
 Require ($null -ne $changed -and $changed.Generation -eq $generation) 'The diagnostic settings command was not applied.'
 $settingsResult=[Management.Automation.PSSerializer]::Deserialize($changed.Payload)
 Require (-not $settingsResult.Error -and -not $settingsResult.Views.DiagnosticError -and $settingsResult.Views.Diagnostics.Settings.LoopThreshold -eq 7) 'The diagnostic settings change did not reach the source owner.'
 Write-FixtureStage 'settings-applied'
 $generation=$mailbox.Enqueue('diagnostic-clear','','',0);$clock.Restart();$cleared=$null
 do{$cleared=$mailbox.Consume();if($null -ne $cleared){break};[Threading.Thread]::Yield()|Out-Null}while($clock.ElapsedMilliseconds -lt 10000)
 Require ($null -ne $cleared -and $cleared.Generation -eq $generation) 'The diagnostic clear command was not applied.'
 $clearResult=[Management.Automation.PSSerializer]::Deserialize($cleared.Payload)
 Require (-not $clearResult.Error -and -not $clearResult.Views.DiagnosticError) 'The diagnostic clear failed.'
 Write-FixtureStage 'clear-applied'
}finally{
 Write-FixtureStage 'closing';$mailbox.Close()
 $stoppedWhileDiscoveryBlocked=$mailbox.WaitForStop(10000)
 foreach($gate in $discoveryGates.Values){[void]$gate.Release.Set();$gate.Entered.Dispose();$gate.Release.Dispose()}
}
Require $stoppedWhileDiscoveryBlocked 'The synthetic source worker did not stop while provider discovery was blocked.'
Write-FixtureStage 'worker-stopped'
$clock.Restart();while(-not $async.IsCompleted -and $clock.ElapsedMilliseconds -lt 3000){[Threading.Thread]::Yield()|Out-Null}
Require $async.IsCompleted 'The synthetic source runspace did not finish.'
$worker.EndInvoke($async)|Out-Null;$worker.Dispose();$runspace.Dispose()
Write-FixtureStage 'complete'
Write-Output 'Synthetic Codex and Claude files: collected on the background owner and transferred to the UI snapshot.'
