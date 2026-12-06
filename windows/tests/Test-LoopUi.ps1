$ErrorActionPreference="Stop"
. (Join-Path $PSScriptRoot 'Enter-SyntheticTestProcess.ps1')
$fixture=Enter-SyntheticTestProcess 'loop-ui' $PSCommandPath
$app=Join-Path $PSScriptRoot "..\app\CodexProgress.ps1"
$powershell=Join-Path ([Environment]::GetFolderPath('System')) 'WindowsPowerShell\v1.0\powershell.exe'
foreach($mode in @("full","compact")){
 $arguments=@("-NoProfile","-STA","-NonInteractive","-ExecutionPolicy","Bypass","-File",$app,"-PreviewActiveTasks","1","-PreviewOffscreen","-PreviewLoopWarning","-PreviewLoopUiTest","-LanguageOverride","ru","-SnapshotFile",(Join-Path $fixture ($mode+".png")),"-PreferencesFile",(Join-Path $fixture ($mode+"-preferences.json")),"-DiagnosticDirectory",(Join-Path $fixture ($mode+"-data")))
 if($mode -eq "compact"){$arguments+="-CompactMode";$arguments+=@("-ThemeOverride","light")}else{$arguments+=@("-ThemeOverride","dark")}
 & $powershell @arguments
 if($LASTEXITCODE -ne 0){throw "Loop UI $mode fixture failed."}
}
Write-Output "Loop UI: expanded and compact resolution, warning icons and settings controls verified."
