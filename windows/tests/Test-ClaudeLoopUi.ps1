param([string]$EvidenceDirectory='')
$ErrorActionPreference='Stop'
$sourceAppRoot=[IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..\app'))
$testRoot=[IO.Path]::GetFullPath((Join-Path ([IO.Path]::GetTempPath()) ('aitm-claude-loop-ui-'+[guid]::NewGuid().ToString('N'))))
$tempPrefix=[IO.Path]::GetFullPath([IO.Path]::GetTempPath()).TrimEnd('\')+'\'
if(-not $testRoot.StartsWith($tempPrefix,[StringComparison]::OrdinalIgnoreCase)){throw 'Unsafe test directory.'}
[void][IO.Directory]::CreateDirectory($testRoot)
$oldLocal=$env:LOCALAPPDATA;$oldProfile=$env:USERPROFILE;$oldAppData=$env:APPDATA;$oldCodex=$env:CODEX_HOME
$oldTemp=$env:TEMP;$oldTmp=$env:TMP
try{
 $appRoot=Join-Path $testRoot 'app'
 [void][IO.Directory]::CreateDirectory($appRoot)
 Get-ChildItem -LiteralPath $sourceAppRoot -Force | Copy-Item -Destination $appRoot -Recurse
 if((Get-FileHash -LiteralPath (Join-Path $sourceAppRoot 'CodexProgress.ps1') -Algorithm SHA256).Hash -cne
    (Get-FileHash -LiteralPath (Join-Path $appRoot 'CodexProgress.ps1') -Algorithm SHA256).Hash){throw 'The isolated application differs from the source.'}
 $compiler=Join-Path $env:WINDIR 'Microsoft.NET\Framework64\v4.0.30319\csc.exe'
 if(-not [IO.File]::Exists($compiler)){$compiler=Join-Path $env:WINDIR 'Microsoft.NET\Framework\v4.0.30319\csc.exe'}
 if(-not [IO.File]::Exists($compiler)){throw 'The Windows C# compiler is unavailable.'}
 $helper=Join-Path $appRoot 'ClaudeStageObservation.dll'
 & $compiler /nologo /target:library /platform:anycpu /optimize+ /reference:System.Web.Extensions.dll ("/out:"+$helper) (Join-Path $appRoot 'ClaudeStageObservation.cs')
 if($LASTEXITCODE -ne 0 -or -not [IO.File]::Exists($helper)){throw 'The isolated Claude stage helper did not compile.'}
 $env:LOCALAPPDATA=Join-Path $testRoot 'local';$env:USERPROFILE=Join-Path $testRoot 'profile'
 $env:APPDATA=Join-Path $testRoot 'roaming';$env:CODEX_HOME=Join-Path $testRoot 'codex'
 $env:TEMP=$testRoot;$env:TMP=$testRoot
 foreach($directory in @($env:LOCALAPPDATA,$env:USERPROFILE,$env:APPDATA,$env:CODEX_HOME)){[void][IO.Directory]::CreateDirectory($directory)}
 $powershell=Join-Path ([Environment]::GetFolderPath('System')) 'WindowsPowerShell\v1.0\powershell.exe'
 foreach($theme in @('dark','light')){
  foreach($mode in @('full','compact')){
   $snapshot=Join-Path $testRoot ($theme+'-'+$mode+'.png')
   $data=Join-Path $testRoot ($theme+'-'+$mode+'-data')
   $pipe='AITM.Test.ClaudeUi.'+[guid]::NewGuid().ToString('N')
   $parameters=@('-NoProfile','-STA','-NonInteractive','-ExecutionPolicy','Bypass','-File',(Join-Path $appRoot 'CodexProgress.ps1'),
    '-PreviewActiveTasks','3','-PreviewOffscreen','-PreviewProvider','claude','-ThemeOverride',$theme,'-LanguageOverride','ru','-DiagnosticDirectory',$data,
    '-PreviewClaudeLoopPipe',$pipe,'-PreviewClaudeLoopUiTest','-SnapshotFile',$snapshot,'-PreferencesFile',(Join-Path $testRoot ($theme+'-'+$mode+'-preferences.json')))
   if($mode -eq 'compact'){$parameters+='-CompactMode'}
   & $powershell @parameters
   if($LASTEXITCODE -ne 0 -or -not (Test-Path -LiteralPath $snapshot)){throw "Claude loop UI failed for $theme $mode."}
   if(-not (Test-Path -LiteralPath (Join-Path $data 'CodexTaskProgress\claude-events-v2.jsonl') -PathType Leaf)){throw 'The real synthetic hook was not exercised.'}
   if($EvidenceDirectory){
    if(-not (Test-Path -LiteralPath $EvidenceDirectory -PathType Container)){[void][IO.Directory]::CreateDirectory($EvidenceDirectory)}
    Copy-Item -LiteralPath $snapshot -Destination (Join-Path $EvidenceDirectory ($theme+'-'+$mode+'.png'))
   }
  }
 }
 foreach($file in @(Get-ChildItem -LiteralPath $testRoot -Recurse -File -Filter '*.jsonl')){
  $text=[IO.File]::ReadAllText($file.FullName)
  if($text -match 'synthetic-private-command|synthetic-private-project|synthetic-private-output'){throw 'Sensitive synthetic content entered an application-owned journal.'}
 }
 Write-Output 'Claude loop UI: full and compact views, both themes, isolation and warning behavior verified.'
}finally{
 $env:LOCALAPPDATA=$oldLocal;$env:USERPROFILE=$oldProfile;$env:APPDATA=$oldAppData;$env:CODEX_HOME=$oldCodex
 $env:TEMP=$oldTemp;$env:TMP=$oldTmp
 if(Test-Path -LiteralPath $testRoot){
  $resolved=(Resolve-Path -LiteralPath $testRoot).Path
  if($resolved -ne $testRoot -or -not $resolved.StartsWith($tempPrefix,[StringComparison]::OrdinalIgnoreCase) -or
     (([IO.File]::GetAttributes($resolved) -band [IO.FileAttributes]::ReparsePoint) -ne 0)){throw 'Unsafe test cleanup path.'}
  Remove-Item -LiteralPath $resolved -Recurse -Force
 }
}
