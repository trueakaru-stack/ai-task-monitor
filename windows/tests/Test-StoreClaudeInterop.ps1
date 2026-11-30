$ErrorActionPreference='Stop'
if($env:CI -cne 'true' -or $env:GITHUB_ACTIONS -cne 'true' -or $env:RUNNER_ENVIRONMENT -cne 'github-hosted' -or $env:RUNNER_OS -cne 'Windows'){
 throw 'The Store hook test requires a disposable hosted Windows runner.'
}
function Assert-StoreClaudeEvent($record,[string]$session){
 if($null -eq $record){throw 'Store hook produced an empty event.'}
 $providerMatches=[string]$record.provider -ceq 'claude';$sessionMatches=[string]$record.session_id -ceq $session
 $eventKind=if([string]$record.event -ceq 'UserPromptSubmit'){'expected'}elseif([string]$record.event -ceq 'Unknown'){'unknown'}else{'other'}
 $activeKind=if($record.active -isnot [bool]){'not-bool'}elseif($record.active){'true'}else{'false'}
 if(-not $providerMatches -or -not $sessionMatches -or $eventKind -cne 'expected' -or $activeKind -cne 'true'){
  throw ('Store hook event or session was not preserved: provider-match='+$providerMatches+'; event='+$eventKind+'; session-match='+$sessionMatches+'; active='+$activeKind+'.')
 }
 foreach($name in @('prompt','cwd','tool_input','tool_response')){
  if($null -ne $record.PSObject.Properties[$name]){throw 'Store hook persisted a private input field.'}
 }
}
function Invoke-SyntheticStoreHook([string]$encoded,[string]$inputText){
 $start=[Diagnostics.ProcessStartInfo]::new()
 $start.FileName=[IO.Path]::Combine([Environment]::GetFolderPath('System'),'WindowsPowerShell\v1.0\powershell.exe')
 $start.Arguments='-NoProfile -NonInteractive -ExecutionPolicy Bypass -EncodedCommand '+$encoded
 $start.UseShellExecute=$false;$start.CreateNoWindow=$true
 $start.RedirectStandardInput=$true;$start.RedirectStandardOutput=$true;$start.RedirectStandardError=$true
 $previousEncoding=[Console]::InputEncoding
 try{[Console]::InputEncoding=[Text.UTF8Encoding]::new($false);$process=[Diagnostics.Process]::Start($start)}
 finally{[Console]::InputEncoding=$previousEncoding}
 try{
  if($process.StandardInput.Encoding.GetPreamble().Length -ne 0){throw 'The synthetic hook input writer would prepend a BOM.'}
  $output=$process.StandardOutput.ReadToEndAsync();$errors=$process.StandardError.ReadToEndAsync()
  $bytes=[Text.UTF8Encoding]::new($false).GetBytes($inputText)
  $process.StandardInput.BaseStream.Write($bytes,0,$bytes.Length);$process.StandardInput.Close()
  if(-not $process.WaitForExit(30000)){throw 'The synthetic Store hook did not exit.'}
  if(-not $output.Wait(2000) -or -not $errors.Wait(2000) -or $process.ExitCode -ne 0){throw 'The synthetic Store hook process failed.'}
  if($output.Result){throw 'The synthetic Store hook produced unexpected output.'}
 }finally{
  try{if(-not $process.HasExited){$process.Kill();[void]$process.WaitForExit(10000)}}catch{}
  $process.Dispose()
 }
}
$root=[IO.Path]::GetFullPath((Join-Path ([IO.Path]::GetTempPath()) ('aitm-store-claude-'+[Guid]::NewGuid().ToString('N'))))
$prefix=[IO.Path]::GetFullPath([IO.Path]::GetTempPath()).TrimEnd('\')+'\'
if(-not $root.StartsWith($prefix,[StringComparison]::OrdinalIgnoreCase)){throw 'Unsafe test directory.'}
[void][IO.Directory]::CreateDirectory($root)
$oldProfile=$env:USERPROFILE;$oldLocal=$env:LOCALAPPDATA;$oldInstall=$env:AITM_TEST_INSTALL_PATH;$oldPublisher=$env:AITM_TEST_PUBLISHER;$oldMissing=$env:AITM_TEST_MISSING
try{
 $app=[IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..\app'))
 $store=[IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..\msix'))
 $compiler=[IO.Path]::Combine([Environment]::GetFolderPath('Windows'),'Microsoft.NET','Framework64','v4.0.30319\csc.exe')
 if(-not [IO.File]::Exists($compiler)){$compiler=[IO.Path]::Combine([Environment]::GetFolderPath('Windows'),'Microsoft.NET','Framework','v4.0.30319\csc.exe')}
 if(-not [IO.File]::Exists($compiler)){throw 'The Windows C# compiler is unavailable.'}
 $helper=Join-Path $root 'ClaudeStageObservation.dll'
 & $compiler /nologo /target:library /platform:anycpu /optimize+ /reference:System.Web.Extensions.dll ("/out:"+$helper) (Join-Path $app 'ClaudeStageObservation.cs')
 if($LASTEXITCODE -ne 0 -or -not [IO.File]::Exists($helper)){throw 'The synthetic Claude stage helper did not compile.'}
 $layouts=@((Join-Path $root "package version 'one'"),(Join-Path $root 'package-version-two'))
 foreach($layout in $layouts){
  [void][IO.Directory]::CreateDirectory($layout)
  foreach($name in @('Configure-ClaudeIntegration.ps1','ClaudeTaskHook.ps1','ClaudeLoopClient.ps1','CodexProgress.ps1')){Copy-Item -LiteralPath (Join-Path $app $name) -Destination (Join-Path $layout $name)}
  Copy-Item -LiteralPath $helper -Destination (Join-Path $layout 'ClaudeStageObservation.dll')
  Copy-Item -LiteralPath (Join-Path $store 'StoreClaudeHook.ps1') -Destination (Join-Path $layout 'StoreClaudeHook.ps1')
  [IO.File]::WriteAllText((Join-Path $layout 'store-channel.marker'),'store')
  [IO.File]::WriteAllText((Join-Path $layout 'AppxManifest.xml'),'<Package xmlns="http://schemas.microsoft.com/appx/manifest/foundation/windows10"><Identity Name="imatrue.AITaskMonitor" Publisher="CN=115CA8A1-932E-47B0-A1AB-4491DF2684C5" Version="1.0.0.0" ProcessorArchitecture="x64"/></Package>')
 }
 $env:USERPROFILE=Join-Path $root 'profile';$env:LOCALAPPDATA=Join-Path $root 'local';$env:AITM_TEST_PUBLISHER='CN=115CA8A1-932E-47B0-A1AB-4491DF2684C5';$env:AITM_TEST_MISSING='0'
 $claude=Join-Path $env:USERPROFILE '.claude';[void][IO.Directory]::CreateDirectory($claude)
 $settings=Join-Path $claude 'settings.json'
 [IO.File]::WriteAllText($settings,'{"unrelated":"keep","hooks":{"PreToolUse":[{"hooks":[{"type":"command","command":"echo foreign"}]}]}}',[Text.UTF8Encoding]::new($false))
 & powershell.exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $layouts[0] 'Configure-ClaudeIntegration.ps1') -Mode Install
 if($LASTEXITCODE -ne 0){throw 'Store hook installation failed.'}
 $parsed=Get-Content -Raw -Encoding UTF8 -LiteralPath $settings|ConvertFrom-Json
 $command=[string]$parsed.hooks.UserPromptSubmit[0].hooks[0].command
 $head='powershell.exe -NoProfile -ExecutionPolicy Bypass -EncodedCommand '
 if(-not $command.StartsWith($head)){throw 'Unexpected Store hook command.'}
 . (Join-Path $layouts[0] 'StoreClaudeHook.ps1')
 if($command -cne (Get-StoreClaudeHookCommand $layouts[0]) -or $command -cne (Get-StoreClaudeHookCommand $layouts[1])){throw 'Store hook must stay identical across package paths.'}
 $decoded=[Text.Encoding]::Unicode.GetString([Convert]::FromBase64String($command.Substring($head.Length)))
 if($decoded.Contains($layouts[0]) -or $decoded.Contains($layouts[1])){throw 'Store hook contains a versioned package path.'}
 $mock=@'
function Get-AppxPackage {
 [CmdletBinding()]param([string]$Name)
 if($env:AITM_TEST_MISSING -ne '1') { [PSCustomObject]@{Name=$Name;Publisher=$env:AITM_TEST_PUBLISHER;InstallLocation=$env:AITM_TEST_INSTALL_PATH} }
}
'@
 $encoded=[Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes($mock+"`n"+$decoded))
 $eventFile=Join-Path $env:USERPROFILE '.ai-task-monitor\claude-events-v2.jsonl'
 for($i=0;$i -lt $layouts.Count;$i++){
  $env:AITM_TEST_INSTALL_PATH=$layouts[$i]
  Invoke-SyntheticStoreHook $encoded ('{"hook_event_name":"UserPromptSubmit","session_id":"synthetic-'+$i+'","prompt":"do not store me","cwd":"C:\\private"}')
  if(-not (Test-Path -LiteralPath $eventFile -PathType Leaf)){throw 'Store hook did not write its synthetic event.'}
 }
 $events=@(Get-Content -LiteralPath $eventFile -Encoding UTF8)
 if($events.Count -ne 2 -or ($events -join '') -match 'do not store me|C:\\\\private'){throw 'Store hook lost events or persisted private input.'}
 for($i=0;$i -lt $events.Count;$i++){
  try{$record=$events[$i] | ConvertFrom-Json -ErrorAction Stop}catch{throw 'Store hook produced invalid event JSON.'}
  Assert-StoreClaudeEvent $record ('synthetic-'+$i)
 }
 # The former count-only assertion accepted two Unknown records when the
 # helper was missing. Prove that the exact-event assertion rejects one.
 $savedProfile=$env:USERPROFILE;$missingProfile=Join-Path $root 'missing-helper-profile'
 $missingHelper=Join-Path $layouts[1] 'ClaudeStageObservation.dll';$parkedHelper=Join-Path $layouts[1] 'ClaudeStageObservation.synthetic-parked.dll'
 if([IO.File]::Exists($parkedHelper)){throw 'Synthetic helper parking path already exists.'}
 try{
  [IO.Directory]::CreateDirectory($missingProfile)|Out-Null
  $env:USERPROFILE=$missingProfile;$env:AITM_TEST_INSTALL_PATH=$layouts[1]
  [IO.File]::Move($missingHelper,$parkedHelper)
  Invoke-SyntheticStoreHook $encoded '{"hook_event_name":"UserPromptSubmit","session_id":"synthetic-missing","prompt":"do not store me","cwd":"C:\\private"}'
  $badFile=Join-Path $missingProfile '.ai-task-monitor\claude-events-v2.jsonl'
  if(-not [IO.File]::Exists($badFile)){throw 'The missing-helper control did not produce its synthetic record.'}
  $badEvents=@(Get-Content -LiteralPath $badFile -Encoding UTF8)
  if($badEvents.Count -ne 1){throw 'The missing-helper control produced an unexpected number of records.'}
  $badRecord=$badEvents[0] | ConvertFrom-Json -ErrorAction Stop
  if([string]$badRecord.event -cne 'Unknown' -or [string]$badRecord.session_id -cne ''){throw 'The missing-helper control did not exercise the former failure.'}
  $rejected=$false;try{Assert-StoreClaudeEvent $badRecord 'synthetic-missing'}catch{$rejected=$true}
  if(-not $rejected){throw 'The exact-event assertion accepted a missing stage helper.'}
 }finally{
  $env:USERPROFILE=$savedProfile
  if([IO.File]::Exists($parkedHelper) -and -not [IO.File]::Exists($missingHelper)){[IO.File]::Move($parkedHelper,$missingHelper)}
 }
 if(Test-Path -LiteralPath (Join-Path $env:LOCALAPPDATA 'CodexTaskProgress\claude-events-v2.jsonl')){throw 'Store hook wrote to the standalone edition directory.'}
 $env:AITM_TEST_PUBLISHER='CN=Other Publisher'
 Invoke-SyntheticStoreHook $encoded '{"hook_event_name":"UserPromptSubmit","session_id":"untrusted"}'
 if(@(Get-Content -LiteralPath $eventFile).Count -ne 2){throw 'Store hook used an unexpected publisher.'}
 $env:AITM_TEST_PUBLISHER='CN=115CA8A1-932E-47B0-A1AB-4491DF2684C5';$env:AITM_TEST_MISSING='1'
 Invoke-SyntheticStoreHook $encoded '{"hook_event_name":"UserPromptSubmit","session_id":"absent"}'
 if(@(Get-Content -LiteralPath $eventFile).Count -ne 2){throw 'A removed Store package must fail silently.'}
 & powershell.exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $layouts[1] 'Configure-ClaudeIntegration.ps1') -Mode Install
 if($LASTEXITCODE -ne 0){throw 'Store hook reconnection failed.'}
 $parsed=Get-Content -Raw -Encoding UTF8 -LiteralPath $settings|ConvertFrom-Json
 if(@($parsed.hooks.UserPromptSubmit).Count -ne 1 -or $parsed.unrelated -ne 'keep'){throw 'Store hook duplicated or altered unrelated settings.'}
 & powershell.exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $layouts[1] 'Configure-ClaudeIntegration.ps1') -Mode Remove
 if($LASTEXITCODE -ne 0){throw 'Store hook removal failed.'}
 $parsed=Get-Content -Raw -Encoding UTF8 -LiteralPath $settings|ConvertFrom-Json
 if($null -ne $parsed.hooks.PSObject.Properties['UserPromptSubmit'] -or $parsed.unrelated -ne 'keep' -or $parsed.hooks.PreToolUse[0].hooks[0].command -ne 'echo foreign'){throw 'Store hook removal changed unrelated settings.'}
 Write-Output 'Store Claude hook: exact events and sessions, missing-helper control, package identity, privacy and safe removal verified.'
}finally{
 $env:USERPROFILE=$oldProfile;$env:LOCALAPPDATA=$oldLocal;$env:AITM_TEST_INSTALL_PATH=$oldInstall;$env:AITM_TEST_PUBLISHER=$oldPublisher;$env:AITM_TEST_MISSING=$oldMissing
 if(Test-Path -LiteralPath $root){$resolved=(Resolve-Path -LiteralPath $root).Path;if($resolved -ne $root -or -not $resolved.StartsWith($prefix,[StringComparison]::OrdinalIgnoreCase)){throw 'Unsafe fixture cleanup path.'};Remove-Item -LiteralPath $resolved -Recurse -Force}
}
