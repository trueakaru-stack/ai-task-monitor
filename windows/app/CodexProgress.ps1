param(
 [string]$ProgressFile = "",
 [string]$SnapshotFile = "",
 [switch]$CompactMode,
 [ValidateSet("","system","dark","light")][string]$ThemeOverride = "",
 [ValidateSet("","system","ru","en")][string]$LanguageOverride = "",
 [string]$PreferencesFile = "",
 [switch]$PreviewLanguageUiTest,
 [string]$SettingsSnapshotFile = "",
 [string]$JournalSnapshotFile = "",
 [switch]$PreviewJournalSettings,
 [switch]$PreviewJournalClearConfirmation,
 [string]$JournalDropdownSnapshotFile = "",
 [string]$JournalFilterDropdownSnapshotFile = "",
 [switch]$PreviewJournalFilterTask,
 [switch]$PreviewSettingsBackHover,
 [switch]$PreviewSettingsEnd,
 [switch]$PreviewSources,
 [ValidateSet('','disconnected','connected','error','partial')][string]$PreviewCloudState = '',
 [switch]$PreviewCloudUiTest,
 [switch]$PreviewCloudTask,
 [switch]$PreviewKimiTask,
 [switch]$PreviewDeepSeekUiTest,
 [switch]$PreviewDeepSeekErrorUiTest,
 [ValidateSet('','disconnected','connected','disabled','error')][string]$PreviewKimiState = '',
 [switch]$PreviewKimiUiTest,
 [ValidateSet('','absent','prepared','enabled','long','error','unselected')][string]$PreviewHermesState = '',
 [switch]$PreviewHermesUiTest,
 [switch]$PreviewHermesFocus,
 [switch]$PreviewHermesSelection,
 [switch]$PreviewHermesDisableSelection,
 [switch]$PreviewAbout,
 [switch]$PreviewAboutUiTest,
 [switch]$PreviewClipboardUiTest,
 [switch]$PreviewUpdate,
 [switch]$PreviewUpdateUiTest,
 [switch]$PreviewLoopWarning,
 [switch]$PreviewLoopSettings,
 [switch]$PreviewLoopUiTest,
 [string]$PreviewClaudeLoopPipe = "",
 [switch]$PreviewClaudeLoopUiTest,
 [switch]$PreviewJournalRecoveryUiTest,
 [string]$JournalRecoverySnapshotFile = "",
 [switch]$PreviewIconUiTest,
 [string]$PreviewStartupReadyFile = "",
 [ValidateRange(0,5000)][int]$PreviewStartupDelayMilliseconds = 0,
 [ValidateRange(-1,6)][int]$PreviewActiveTasks = -1,
 [switch]$PreviewManyProviders,
 [switch]$PreviewRelatedAgents,
 [ValidateRange(0,24)][int]$PreviewRelatedAgentCount = 3,
 [switch]$PreviewAgentCountUiTest,
 [switch]$PreviewSharedScrollUiTest,
 [ValidateRange(-1,23)][int]$PreviewAgentCountWarningIndex = -1,
 [switch]$PreviewRelatedAgentsUiTest,
 [switch]$PreviewRelatedAgentsExpanded,
 [switch]$PreviewRelatedAgentsNamedTitle,
 [switch]$PreviewRelatedAgentsLongActivity,
 [switch]$PreviewRootLastActivity,
 [switch]$PreviewPlanLongSteps,
 [switch]$PreviewPlanNoActiveStep,
 [switch]$PreviewPlanStepUiTest,
 [switch]$PreviewPlanScrollBottom,
 [switch]$PreviewPlanScrollTop,
 [switch]$PreviewSourceWorker,
 [switch]$PreviewCompactPendingSourceUiTest,
 [string]$PreviewSourceFixtureRoot = '',
 [switch]$PreviewRelatedAgentsShowcase,
 [switch]$PreviewRelatedAgentsSelectClaude,
 [switch]$PreviewRelatedAgentLoopUiTest,
 [ValidateRange(0,2)][int]$PreviewRelatedAgentLoopIndex = 0,
 [switch]$PreviewRelatedAgentLoopNarrow,
 [ValidateSet('','partial-data','partial-connection','partial-both','unavailable')][string]$PreviewSourceWarning = '',
 [ValidateSet('deepseek','codex')][string]$PreviewWarningProvider = 'deepseek',
 [switch]$PreviewTabsUiTest,
 [switch]$PreviewProviderLabelsUiTest,
 [ValidateSet("default","planned","unplanned")][string]$PreviewScenario = "default",
 [switch]$PreviewActivityUiTest,
 [switch]$PreviewFocusUiTest,
 [ValidateSet("default","on","off")][string]$PreviewMotion = "default",
 [ValidateRange(0,2500)][int]$PreviewMotionDelayMilliseconds = 0,
 [switch]$PreviewMotionUiTest,
 [switch]$PreviewOffscreen,
 [switch]$PreviewCompactSwitchUiTest,
 [switch]$PreviewCompactLayoutUiTest,
 [switch]$PreviewUnconfirmed,
 [switch]$PreviewPlanUnconfirmed,
 [switch]$PreviewPlanUiTest,
 [ValidateSet("all","codex","claude","kimi","deepseek","hermes","opencode")][string]$PreviewProvider = "all",
 [string]$ClaudeEventFile = "",
 [string]$DiagnosticDirectory = "",
 [string]$HintSnapshotFile = "",
 [string]$HintRawSnapshotFile = ""
)

Set-StrictMode -Version 2.0
$ErrorActionPreference = "Stop"
if($PreviewCompactSwitchUiTest){
 if($env:RUNNER_ENVIRONMENT -cne 'github-hosted' -or $env:RUNNER_OS -cne 'Windows' -or $env:GITHUB_ACTIONS -cne 'true' -or
    -not $env:RUNNER_TEMP -or -not $SnapshotFile -or -not $PreferencesFile -or -not $DiagnosticDirectory -or
    -not $PreviewOffscreen -or -not $CompactMode -or $PreviewActiveTasks -ne 2){
  throw 'Compact switch UI checks require a hosted Windows runner, synthetic tasks and isolated preview paths.'
 }
 $hostedTemp=[IO.Path]::GetFullPath($env:RUNNER_TEMP).TrimEnd('\')+'\'
 foreach($name in @('USERPROFILE','APPDATA','LOCALAPPDATA','TEMP','TMP')){
  $value=[Environment]::GetEnvironmentVariable($name,'Process')
  if(-not $value -or -not ([IO.Path]::GetFullPath($value).TrimEnd('\')+'\').StartsWith($hostedTemp,[StringComparison]::OrdinalIgnoreCase)){
   throw 'Compact switch UI checks require an isolated hosted-runner profile.'
  }
 }
 foreach($value in @($SnapshotFile,$PreferencesFile,$DiagnosticDirectory)){
  if(-not ([IO.Path]::GetFullPath($value)).StartsWith($hostedTemp,[StringComparison]::OrdinalIgnoreCase)){
   throw 'Compact switch UI outputs must remain within the hosted-runner temporary directory.'
  }
 }
 if($env:CODEX_HOME -and -not ([IO.Path]::GetFullPath($env:CODEX_HOME).TrimEnd('\')+'\').StartsWith($hostedTemp,[StringComparison]::OrdinalIgnoreCase)){
  throw 'Compact switch UI checks cannot use a Codex profile outside the hosted-runner temporary directory.'
 }
}
if($PreviewCompactLayoutUiTest){
 if(-not $PreviewOffscreen -or -not $CompactMode -or $PreviewActiveTasks -ne 1 -or -not $SnapshotFile -or -not $PreferencesFile -or -not $DiagnosticDirectory){throw 'Compact layout checks require an offscreen synthetic preview with isolated paths.'}
 $temporaryRoot=[IO.Path]::GetFullPath([IO.Path]::GetTempPath()).TrimEnd('\')+'\'
 foreach($value in @($SnapshotFile,$PreferencesFile,$DiagnosticDirectory,$env:USERPROFILE,$env:APPDATA,$env:LOCALAPPDATA,$env:CODEX_HOME)){
  if(-not $value -or -not ([IO.Path]::GetFullPath($value)).StartsWith($temporaryRoot,[StringComparison]::OrdinalIgnoreCase)){throw 'Compact layout paths must stay inside the isolated temporary profile.'}
 }
}
if($PreviewLoopUiTest){
 if($PreviewActiveTasks -lt 1 -or -not $PreviewLoopWarning -or -not $SnapshotFile -or -not $DiagnosticDirectory){throw "Loop UI tests require synthetic tasks, a snapshot, and an isolated diagnostic directory."}
 $previewDataPath=[IO.Path]::GetFullPath($DiagnosticDirectory)
 $temporaryRoot=[IO.Path]::GetFullPath([IO.Path]::GetTempPath()).TrimEnd('\')+'\'
 if(-not $previewDataPath.StartsWith($temporaryRoot,[StringComparison]::OrdinalIgnoreCase)){throw "Loop UI tests require a diagnostic directory inside the temporary folder."}
}
if($PreviewClaudeLoopPipe -or $PreviewClaudeLoopUiTest){
 if(-not $SnapshotFile -or -not $DiagnosticDirectory -or $PreviewActiveTasks -lt 2 -or $PreviewClaudeLoopPipe -cnotmatch '^AITM\.Test\.[A-Za-z0-9_.-]{1,100}$'){
  throw "Claude loop previews require synthetic tasks, a test pipe, a snapshot, and an isolated diagnostic directory."
 }
 $previewDataPath=[IO.Path]::GetFullPath($DiagnosticDirectory)
 $temporaryRoot=[IO.Path]::GetFullPath([IO.Path]::GetTempPath()).TrimEnd('\')+'\'
 if(-not $previewDataPath.StartsWith($temporaryRoot,[StringComparison]::OrdinalIgnoreCase)){throw "Claude loop previews require a diagnostic directory inside the temporary folder."}
}
if($PreviewJournalRecoveryUiTest){
 if(-not $SnapshotFile -or -not $DiagnosticDirectory -or $PreviewActiveTasks -lt 0){throw "Journal recovery tests require synthetic tasks, a snapshot, and an isolated diagnostic directory."}
 $previewDataPath=[IO.Path]::GetFullPath($DiagnosticDirectory)
 $temporaryRoot=[IO.Path]::GetFullPath([IO.Path]::GetTempPath()).TrimEnd('\')+'\'
 if(-not $previewDataPath.StartsWith($temporaryRoot,[StringComparison]::OrdinalIgnoreCase)){throw "Journal recovery tests require a diagnostic directory inside the temporary folder."}
}
if($PreviewIconUiTest -and (-not $SnapshotFile -or $PreviewActiveTasks -lt 1)){throw "Icon UI tests require a synthetic snapshot."}
if($PreviewSources -and (-not $SnapshotFile -or -not $SettingsSnapshotFile -or $PreviewActiveTasks -lt 0)){throw 'Source previews require synthetic tasks and settings snapshots.'}
if($PreviewCloudState -and -not $PreviewSources){throw 'Cloud source previews require synthetic source snapshots.'}
if($PreviewCloudUiTest -and (-not $PreviewSources -or -not $PreferencesFile)){throw 'Cloud UI tests require synthetic sources and isolated preferences.'}
if($PreviewCloudTask -and (-not $SnapshotFile -or $PreviewActiveTasks -lt 0)){throw 'Cloud task previews require synthetic tasks and a snapshot.'}
if($PreviewKimiTask -and (-not $SnapshotFile -or $PreviewActiveTasks -lt 0)){throw 'Kimi task previews require synthetic tasks and a snapshot.'}
if($PreviewDeepSeekUiTest -and -not $PreviewSources){throw 'DeepSeek UI tests require a synthetic source preview.'}
if($PreviewDeepSeekErrorUiTest -and -not $PreviewDeepSeekUiTest){throw 'DeepSeek error previews require the synthetic DeepSeek UI test.'}
if(($PreviewKimiState -or $PreviewKimiUiTest) -and -not $PreviewSources){throw 'Kimi source previews require synthetic source snapshots.'}
if(($PreviewHermesState -or $PreviewHermesUiTest) -and -not $PreviewSources){throw 'Hermes source previews require synthetic source snapshots.'}
if($PreviewHermesFocus -and (-not $PreviewSources -or $PreviewHermesState -notin @('prepared','enabled','long'))){throw 'Hermes focus previews require a prepared synthetic profile.'}
if($PreviewHermesSelection -and -not $PreviewHermesFocus){throw 'Hermes selection previews require the isolated focus preview.'}
if($PreviewHermesDisableSelection -and -not $PreviewHermesSelection){throw 'Hermes disable selection requires the isolated selection preview.'}
if(($PreviewManyProviders -or $PreviewTabsUiTest) -and (-not $SnapshotFile -or -not $PreviewManyProviders -or $PreviewActiveTasks -ne 6)){throw 'Provider tab previews require six synthetic tasks and a snapshot.'}
if($PreviewProviderLabelsUiTest -and (-not $SnapshotFile -or $PreviewActiveTasks -lt 1)){throw 'Provider label checks require synthetic tasks and a snapshot.'}
if($PreviewSourceWarning){
 if(-not $SnapshotFile -or $PreviewActiveTasks -lt 0 -or ($PreviewActiveTasks -eq 0 -and $PreviewWarningProvider -ne 'codex') -or -not $DiagnosticDirectory){throw 'Source warning previews require synthetic tasks, a snapshot and an isolated diagnostic directory.'}
 $previewDataPath=[IO.Path]::GetFullPath($DiagnosticDirectory)
 $temporaryRoot=[IO.Path]::GetFullPath([IO.Path]::GetTempPath()).TrimEnd('\')+'\'
 if(-not $previewDataPath.StartsWith($temporaryRoot,[StringComparison]::OrdinalIgnoreCase)){throw 'Source warning previews require a temporary diagnostic directory.'}
}
if($PreviewActivityUiTest -and (-not $SnapshotFile -or $PreviewActiveTasks -ne 1 -or $PreviewScenario -eq "default")){throw "Activity UI tests require one synthetic task, a scenario and a snapshot."}
if($PreviewFocusUiTest -and (-not $SnapshotFile -or $PreviewActiveTasks -ne 1 -or -not $CompactMode)){throw "Focus UI tests require a compact synthetic snapshot."}
if(($PreviewMotion -ne "default" -or $PreviewMotionDelayMilliseconds -gt 0) -and (-not $SnapshotFile -or $PreviewActiveTasks -lt 1)){throw "Motion previews require synthetic tasks and a snapshot."}
if($PreviewMotionUiTest -and (-not $SnapshotFile -or $PreviewActiveTasks -ne 1)){throw "Motion UI tests require one synthetic task and a snapshot."}
if($PreferencesFile){
 if(-not $SnapshotFile -or $PreviewActiveTasks -lt 0){throw 'Isolated preferences are available only for synthetic snapshots.'}
 $preferencesPath=[IO.Path]::GetFullPath($PreferencesFile)
 $temporaryRoot=[IO.Path]::GetFullPath([IO.Path]::GetTempPath()).TrimEnd('\')+'\'
 if(-not $preferencesPath.StartsWith($temporaryRoot,[StringComparison]::OrdinalIgnoreCase)){throw 'Isolated preferences must be inside the temporary folder.'}
}
if($PreviewLanguageUiTest -and (-not $PreferencesFile -or -not $SnapshotFile -or $PreviewActiveTasks -lt 1)){throw 'Language UI tests require isolated preferences and synthetic tasks.'}
if(($PreviewPlanUnconfirmed -or $PreviewPlanUiTest) -and (-not $SnapshotFile -or $PreviewActiveTasks -ne 1 -or $PreviewScenario -ne 'planned')){throw 'Plan UI tests require one synthetic planned task and a snapshot.'}
if($PreviewRelatedAgents -and (-not $SnapshotFile -or $PreviewScenario -ne 'planned' -or $(if($PreviewRelatedAgentsShowcase){$PreviewActiveTasks -ne 2}else{$PreviewActiveTasks -ne 1}))){throw 'Agent grouping previews require synthetic planned tasks and a snapshot.'}
if($PreviewRelatedAgentsExpanded -and -not $PreviewRelatedAgents){throw 'Expanded agent previews require synthetic grouped agents.'}
if($PreviewRelatedAgentsNamedTitle -and -not $PreviewRelatedAgents){throw 'A named agent preview requires synthetic grouped agents.'}
if($PreviewRelatedAgentsLongActivity -and (-not $PreviewRelatedAgents -or $CompactMode)){throw 'Long agent activity requires an expanded synthetic agent preview.'}
if($PreviewRootLastActivity -and ($PreviewActiveTasks -lt 1 -or -not $PreviewOffscreen -or -not $SnapshotFile)){throw 'Root historical activity requires an isolated synthetic preview.'}
if(($PreviewPlanLongSteps -or $PreviewPlanStepUiTest -or $PreviewPlanScrollBottom -or $PreviewPlanScrollTop) -and (-not $PreviewRelatedAgents -or $CompactMode -or -not $PreviewOffscreen -or -not $SnapshotFile)){throw 'Plan step previews require an isolated expanded synthetic task.'}
if(($PreviewPlanScrollBottom -and $PreviewPlanScrollTop) -or (($PreviewPlanScrollBottom -or $PreviewPlanScrollTop) -and -not $PreviewRelatedAgentsExpanded)){throw 'The plan scroll preview requires one position and an expanded agent list.'}
if($PreviewPlanNoActiveStep -and -not $PreviewPlanLongSteps){throw 'The no-active-step preview requires synthetic plan steps.'}
if($PreviewSharedScrollUiTest -and (-not $PreviewAgentCountUiTest -or -not $PreviewPlanNoActiveStep -or -not $PreviewRelatedAgentsExpanded -or $PreviewRelatedAgentCount -lt 6 -or $CompactMode)){throw 'Shared-scroll checks require a hosted expanded plan with multiple agents and no active step.'}
if($PreviewSourceWorker){
 if(-not $PreviewOffscreen -or -not $SnapshotFile -or -not $PreferencesFile -or -not $DiagnosticDirectory -or -not $ClaudeEventFile -or -not $PreviewSourceFixtureRoot -or $PreviewActiveTasks -lt 1){throw 'A source worker preview requires isolated synthetic files.'}
 $fixtureRoot=[IO.Path]::GetFullPath($PreviewSourceFixtureRoot).TrimEnd('\')
 foreach($path in @($env:USERPROFILE,$env:LOCALAPPDATA,$env:APPDATA,$env:CODEX_HOME,$ClaudeEventFile,$SnapshotFile,$PreferencesFile,$DiagnosticDirectory)){
  if(-not $path -or -not [IO.Path]::GetFullPath($path).StartsWith($fixtureRoot+'\',[StringComparison]::OrdinalIgnoreCase)){throw 'A source worker preview path is outside the synthetic fixture.'}
 }
 for($ancestor=[IO.DirectoryInfo]::new($fixtureRoot);$null -ne $ancestor;$ancestor=$ancestor.Parent){if($ancestor.Exists -and (($ancestor.Attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0)){throw 'A source worker fixture parent is redirected.'}}
}
if($PreviewCompactPendingSourceUiTest -and (-not $PreviewSourceWorker -or -not $CompactMode)){throw 'The pending source check requires an isolated compact preview.'}
if($PreviewRelatedAgentsShowcase -and -not $PreviewRelatedAgents){throw 'The agent showcase requires synthetic grouped agents.'}
if($PreviewRelatedAgentsSelectClaude -and (-not $PreviewRelatedAgentsShowcase -or -not $CompactMode)){throw 'Claude selection requires a compact synthetic agent showcase.'}
if($PreviewRelatedAgentLoopUiTest -and (-not $PreviewRelatedAgentsShowcase -or -not $PreviewRelatedAgentsExpanded -or -not $PreviewOffscreen -or $CompactMode -or -not $DiagnosticDirectory)){throw 'Agent loop checks require an expanded, isolated synthetic showcase.'}
if($PreviewRelatedAgentLoopNarrow -and -not $PreviewRelatedAgentLoopUiTest){throw 'Narrow agent loop previews require the isolated agent warning check.'}
if($PreviewRelatedAgentsUiTest -and (-not $PreviewRelatedAgents -or -not $PreviewOffscreen -or $env:RUNNER_ENVIRONMENT -cne 'github-hosted' -or $env:RUNNER_OS -cne 'Windows' -or $env:GITHUB_ACTIONS -cne 'true')){throw 'Agent grouping UI checks require a disposable hosted Windows preview.'}
if($PreviewRelatedAgentsUiTest -and $PreviewRelatedAgentCount -ne 3){throw 'The existing agent grouping UI check requires the default three-agent preview.'}
if($PSBoundParameters.ContainsKey('PreviewRelatedAgentCount') -or $PreviewAgentCountUiTest){
 if(-not $PreviewRelatedAgents -or -not $PreviewOffscreen -or -not $SnapshotFile -or -not $PreferencesFile -or -not $DiagnosticDirectory -or
    -not $env:RUNNER_TEMP -or $env:RUNNER_ENVIRONMENT -cne 'github-hosted' -or $env:RUNNER_OS -cne 'Windows' -or $env:GITHUB_ACTIONS -cne 'true'){
  throw 'Agent count previews require a disposable hosted Windows runner and isolated synthetic preview paths.'
 }
 $agentPreviewRoot=[IO.Path]::GetFullPath($env:RUNNER_TEMP).TrimEnd('\')+'\'
 foreach($agentPreviewPath in @($SnapshotFile,$PreferencesFile,$DiagnosticDirectory)){
  if(-not [IO.Path]::GetFullPath($agentPreviewPath).StartsWith($agentPreviewRoot,[StringComparison]::OrdinalIgnoreCase)){throw 'Agent count preview paths must stay in the hosted runner temporary directory.'}
 }
}
if($PreviewAgentCountWarningIndex -ge 0 -and (-not $PreviewAgentCountUiTest -or $CompactMode -or
   -not $PreviewRelatedAgentsExpanded -or $PreviewAgentCountWarningIndex -ge $PreviewRelatedAgentCount)){
 throw 'Agent warning previews require an expanded isolated count check and a valid agent index.'
}
if($PreviewOffscreen -and (-not $SnapshotFile -or $PreviewActiveTasks -lt 0)){throw "Offscreen previews require synthetic tasks and a snapshot."}
if(($PreviewAbout -or $PreviewAboutUiTest) -and (-not $PreviewAbout -or -not $SnapshotFile -or $PreviewActiveTasks -lt 0)){throw "About previews require synthetic tasks and a snapshot."}
if($PreviewClipboardUiTest -and -not $PreviewAboutUiTest){throw 'Clipboard UI testing requires the isolated About preview.'}
if(($PreviewUpdate -or $PreviewUpdateUiTest) -and (-not $PreviewUpdate -or -not $SnapshotFile -or $PreviewActiveTasks -lt 0)){throw "Update previews require synthetic tasks and a snapshot."}
if($PreviewStartupReadyFile){
 if(-not $SnapshotFile -or -not $DiagnosticDirectory -or $PreviewStartupDelayMilliseconds -le 0){throw "A startup probe requires an isolated snapshot test."}
 $probePath=[IO.Path]::GetFullPath($PreviewStartupReadyFile)
 $temporaryRoot=[IO.Path]::GetFullPath([IO.Path]::GetTempPath()).TrimEnd('\')+'\'
 if(-not $probePath.StartsWith($temporaryRoot,[StringComparison]::OrdinalIgnoreCase)){throw "A startup probe must be inside the temporary folder."}
}
if($PreviewCompactPendingSourceUiTest){
 $script:previewStartupClock=[Diagnostics.Stopwatch]::StartNew()
 $script:previewStartupLog=[IO.Path]::Combine($PreviewSourceFixtureRoot,'worker-startup-stage.log')
 try{
  if(-not [IO.File]::Exists($script:previewStartupLog) -or (([IO.File]::GetAttributes($script:previewStartupLog) -band [IO.FileAttributes]::ReparsePoint) -eq 0)){
   [IO.File]::AppendAllText($script:previewStartupLog,('first-call-before elapsed-ms='+$script:previewStartupClock.ElapsedMilliseconds+"`n"),[Text.UTF8Encoding]::new($false))
  }
 }catch{}
}
function Write-PreviewStartupStage([string]$stage){
 if(-not $PreviewCompactPendingSourceUiTest -or -not $PreviewSourceWorker -or -not $PreviewSourceFixtureRoot){return}
 try{
  $path=$script:previewStartupLog
  if([IO.File]::Exists($path) -and (([IO.File]::GetAttributes($path) -band [IO.FileAttributes]::ReparsePoint) -ne 0)){return}
  [IO.File]::AppendAllText($path,($stage+' elapsed-ms='+$script:previewStartupClock.ElapsedMilliseconds+"`n"),[Text.UTF8Encoding]::new($false))
 }catch{}
}
Write-PreviewStartupStage 'assemblies-before'
Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase, System.Windows.Forms, System.Drawing
Write-PreviewStartupStage 'assemblies-after'

$codexHome = if ($env:CODEX_HOME) { $env:CODEX_HOME } else { Join-Path $env:USERPROFILE ".codex" }
$sessionIndex = Join-Path $codexHome "session_index.jsonl"
$sessionsDirectory = Join-Path $codexHome "sessions"
$lockDirectory = Join-Path $codexHome "thread-writer-locks"
$script:isStoreEdition=Test-Path -LiteralPath (Join-Path $PSScriptRoot "store-channel.marker") -PathType Leaf
$dataDirectory=if($script:isStoreEdition){Join-Path $env:USERPROFILE '.ai-task-monitor'}else{Join-Path $env:LOCALAPPDATA 'CodexTaskProgress'}
$claudeEventPath = if($ClaudeEventFile){$ClaudeEventFile}else{Join-Path $dataDirectory "claude-events-v2.jsonl"}
$claudeLegacyEventPath = if($ClaudeEventFile){""}else{Join-Path $dataDirectory "claude-events.jsonl"}
$script:fingerprint = ""
$script:sessionFiles = @{}
$script:sessionDates = [hashtable]::Synchronized(@{})
$script:sessionDiscovery = [PSCustomObject]@{
 Gate=[object]::new()
 Files=$script:sessionFiles
 Rollouts=$null
 LastScanTicks=[long]0
 Attempted=$false
 ScanFailed=$false
 RetrySeconds=5
 HotUntilTicks=[long]0
 IndexVersions=@{}
 DatedMisses=@{}
 RolloutMisses=@{}
}
$script:sessionIndexLookup = @{}
$script:planCache = @{}
$script:planConfirmations = @{}
$script:lifecycleState = @{}
$script:observedCodex = @{}
$script:monitorStartedUtc = [DateTime]::UtcNow
$script:lastTasks = @()
$script:lastAllTasks = @()
$script:lastCodexTasks = @()
$script:codexSourcePartial = $false
$script:codexCoverageLimited = $false
$script:codexTitleReader = $null
$script:codexRolloutReader = $null
$script:codexRolloutPaths = @{}
$script:codexRolloutSnapshot = $null
$script:codexObservedStarts = @{}
$script:codexTerminalChecks = @{}
Write-PreviewStartupStage 'codex-reader-before'
try {
 if(-not ('AITaskMonitor.CodexTitles.Reader' -as [type])){
  Add-Type -TypeDefinition @'
using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.Runtime.InteropServices;
using System.Text;
using System.Threading;
using System.Threading.Tasks;

namespace AITaskMonitor.CodexTitles {
 public sealed class Reader : IDisposable {
  private readonly object gate = new object();
  private readonly CancellationTokenSource stop = new CancellationTokenSource();
  private Task<Dictionary<string,string>> pending;
  private Dictionary<string,string> cache = new Dictionary<string,string>(StringComparer.Ordinal);
  private string requestedHome = "";
  private string pendingHome = "";
  private long nextScan;

  // This method only observes a completed worker and schedules another worker.
  // SQLite and filesystem operations never run on the UI thread.
  public Dictionary<string,string> Snapshot(string home, string[] ids) {
   lock (gate) {
    if (!String.Equals(requestedHome,home,StringComparison.OrdinalIgnoreCase)) {
     requestedHome=home; cache.Clear(); nextScan=0;
    }
    if (pending != null && pending.IsCompleted) {
     try {
      Dictionary<string,string> value=pending.Result;
      if (String.Equals(pendingHome,requestedHome,StringComparison.OrdinalIgnoreCase)) cache=value;
     } catch { cache.Clear(); }
     pending=null;
    }
    long now=Stopwatch.GetTimestamp();
    if (!stop.IsCancellationRequested && pending == null && ids != null && ids.Length > 0 && now >= nextScan) {
     string capturedHome=home;
     string[] capturedIds=(string[])ids.Clone();
     pendingHome=capturedHome;
     nextScan=now+5*Stopwatch.Frequency;
     CancellationToken token=stop.Token;
     pending=Task.Factory.StartNew(() => ReadNow(capturedHome,capturedIds,token),token,TaskCreationOptions.None,TaskScheduler.Default);
    }
    return new Dictionary<string,string>(cache,StringComparer.Ordinal);
   }
  }

  public static Dictionary<string,string> ReadNow(string home, string[] ids) {
   return ReadNow(home,ids,CancellationToken.None);
  }
  private static Dictionary<string,string> ReadNow(string home, string[] ids, CancellationToken stop) {
   Dictionary<string,string> result=new Dictionary<string,string>(StringComparer.Ordinal);
   if (String.IsNullOrWhiteSpace(home) || ids == null || ids.Length == 0 || stop.IsCancellationRequested) return result;
   try {
    string root=Path.GetFullPath(home);
    string database=Path.Combine(root,"state_5.sqlite");
    // Skip if sidecars are absent at this check. SQLite may recreate them if
    // they disappear concurrently; it uses SHM for normal read coordination.
    if (!SafeFile(database) || !SafeFile(database+"-wal") || !SafeFile(database+"-shm") ||
        !SafeParents(root) || !CanShareRead(database) || !CanShareRead(database+"-wal") || !CanShareRead(database+"-shm")) return result;
    using (var sqlite=new Native()) {
     if (sqlite.Version() < 3031000) return result;
     IntPtr db=IntPtr.Zero, query=IntPtr.Zero;
     Native.ProgressFn progress=null;
     try {
      int rc=sqlite.Open(Utf8(database),out db,0x00000001 | 0x00008000 | 0x01000000,IntPtr.Zero);
      if (rc != 0 || db == IntPtr.Zero || sqlite.ReadOnly(db,Utf8("main")) != 1) return result;
      sqlite.BusyTimeout(db,0);
      sqlite.Limit(db,0,65536);
      var clock=Stopwatch.StartNew();
      progress=unused => stop.IsCancellationRequested || clock.ElapsedMilliseconds >= 80 ? 1 : 0;
      sqlite.SetProgress(db,1000,progress,IntPtr.Zero);
      // The id is bound, not interpolated. Only name metadata is read.
      rc=sqlite.Prepare(db,Utf8("SELECT name,title,history_mode FROM main.threads WHERE id=?1 LIMIT 2"),-1,out query,IntPtr.Zero);
      if (rc != 0 || query == IntPtr.Zero || sqlite.StatementReadOnly(query) != 1) return result;
      var seen=new HashSet<string>(StringComparer.Ordinal);
      foreach (string id in ids) {
       if (stop.IsCancellationRequested || seen.Count >= 256 || clock.ElapsedMilliseconds >= 80) break;
       if (String.IsNullOrEmpty(id) || id.Length > 128 || !seen.Add(id)) continue;
       sqlite.Reset(query); sqlite.ClearBindings(query);
       byte[] key=Utf8(id);
       if (sqlite.BindText(query,1,key,key.Length-1,new IntPtr(-1)) != 0) { result.Clear(); break; }
       rc=sqlite.Step(query);
       if (rc == 101) continue;
       if (rc != 100) { result.Clear(); break; }
       string name=sqlite.Column(query,0), title=sqlite.Column(query,1), mode=sqlite.Column(query,2);
       if (sqlite.Step(query) != 101) { result.Clear(); break; }
       string display=String.Equals(mode,"paginated",StringComparison.Ordinal) ? name :
                      String.Equals(mode,"legacy",StringComparison.Ordinal) ? title : null;
       if (!String.IsNullOrWhiteSpace(display) && display.Length <= 4096 && display.IndexOf('\0') < 0)
        result[id]=display.Trim();
      }
     } finally { if (query != IntPtr.Zero) sqlite.Finalize(query); if (db != IntPtr.Zero) sqlite.Close(db); GC.KeepAlive(progress); }
    }
   } catch { result.Clear(); }
   return result;
  }
  internal static byte[] Utf8(string value) { return Encoding.UTF8.GetBytes(value+"\0"); }
  internal static bool SafeFile(string path) {
   try { var a=File.GetAttributes(path); return (a & (FileAttributes.Directory|FileAttributes.ReparsePoint)) == 0; }
   catch { return false; }
  }
  internal static bool CanShareRead(string path) {
   try { using(FileStream stream=File.Open(path,FileMode.Open,FileAccess.Read,FileShare.ReadWrite|FileShare.Delete)) return true; }
   catch { return false; }
  }
  internal static bool SafeParents(string path) {
   try { for (DirectoryInfo d=new DirectoryInfo(path); d != null; d=d.Parent) {
     FileAttributes a=d.Attributes;
     if ((a & FileAttributes.Directory)==0 || (a & FileAttributes.ReparsePoint)!=0) return false;
    }
    return true;
   } catch { return false; }
  }
  public void Dispose() { stop.Cancel(); }

  internal sealed class Native : IDisposable {
   [UnmanagedFunctionPointer(CallingConvention.Cdecl)] public delegate int VersionFn();
   [UnmanagedFunctionPointer(CallingConvention.Cdecl)] public delegate int OpenFn(byte[] p,out IntPtr db,int f,IntPtr v);
   [UnmanagedFunctionPointer(CallingConvention.Cdecl)] public delegate int DbFn(IntPtr db);
   [UnmanagedFunctionPointer(CallingConvention.Cdecl)] public delegate int ReadOnlyFn(IntPtr db,byte[] name);
   [UnmanagedFunctionPointer(CallingConvention.Cdecl)] public delegate int TimeoutFn(IntPtr db,int ms);
   [UnmanagedFunctionPointer(CallingConvention.Cdecl)] public delegate int LimitFn(IntPtr db,int id,int value);
   [UnmanagedFunctionPointer(CallingConvention.Cdecl)] public delegate int PrepareFn(IntPtr db,byte[] sql,int bytes,out IntPtr stmt,IntPtr tail);
   [UnmanagedFunctionPointer(CallingConvention.Cdecl)] public delegate int BindFn(IntPtr stmt,int index,byte[] bytes,int length,IntPtr destroy);
   [UnmanagedFunctionPointer(CallingConvention.Cdecl)] public delegate int ProgressFn(IntPtr ignored);
   [UnmanagedFunctionPointer(CallingConvention.Cdecl)] public delegate void ProgressHandlerFn(IntPtr db,int operations,ProgressFn callback,IntPtr context);
   [UnmanagedFunctionPointer(CallingConvention.Cdecl)] public delegate IntPtr TextFn(IntPtr stmt,int column);
   [UnmanagedFunctionPointer(CallingConvention.Cdecl)] public delegate int BytesFn(IntPtr stmt,int column);
   [DllImport("kernel32.dll",CharSet=CharSet.Unicode,SetLastError=true)] static extern IntPtr LoadLibraryEx(string name,IntPtr file,uint flags);
   [DllImport("kernel32.dll",CharSet=CharSet.Ansi,SetLastError=true)] static extern IntPtr GetProcAddress(IntPtr module,string name);
   [DllImport("kernel32.dll",SetLastError=true)] static extern bool FreeLibrary(IntPtr module);
   private IntPtr library;
   public VersionFn Version; public OpenFn Open; public DbFn Close; public ReadOnlyFn ReadOnly;
   public TimeoutFn BusyTimeout; public LimitFn Limit; public PrepareFn Prepare; public DbFn StatementReadOnly;
   public DbFn Step, Reset, ClearBindings, Finalize; public BindFn BindText; private TextFn text; private BytesFn bytes;
   public ProgressHandlerFn SetProgress; private BytesFn type;
   private T Get<T>(string name) where T:class {
    IntPtr p=GetProcAddress(library,name);
    if (p == IntPtr.Zero) throw new InvalidOperationException("SQLite function unavailable.");
    return Marshal.GetDelegateForFunctionPointer(p,typeof(T)) as T;
   }
   public Native() {
    string path=Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.System),"winsqlite3.dll");
    library=LoadLibraryEx(path,IntPtr.Zero,0x00000800);
    if (library==IntPtr.Zero) throw new InvalidOperationException("SQLite unavailable.");
    try {
     Version=Get<VersionFn>("sqlite3_libversion_number"); Open=Get<OpenFn>("sqlite3_open_v2");
     Close=Get<DbFn>("sqlite3_close_v2"); ReadOnly=Get<ReadOnlyFn>("sqlite3_db_readonly");
     BusyTimeout=Get<TimeoutFn>("sqlite3_busy_timeout"); Limit=Get<LimitFn>("sqlite3_limit");
     Prepare=Get<PrepareFn>("sqlite3_prepare_v2"); StatementReadOnly=Get<DbFn>("sqlite3_stmt_readonly");
     Step=Get<DbFn>("sqlite3_step"); Reset=Get<DbFn>("sqlite3_reset"); ClearBindings=Get<DbFn>("sqlite3_clear_bindings");
     Finalize=Get<DbFn>("sqlite3_finalize"); BindText=Get<BindFn>("sqlite3_bind_text");
     SetProgress=Get<ProgressHandlerFn>("sqlite3_progress_handler"); type=Get<BytesFn>("sqlite3_column_type");
     text=Get<TextFn>("sqlite3_column_text"); bytes=Get<BytesFn>("sqlite3_column_bytes");
    } catch { Dispose(); throw; }
   }
   public string Column(IntPtr stmt,int column) {
    if(type(stmt,column)!=3) return null;
    IntPtr p=text(stmt,column); if(p==IntPtr.Zero) return null;
    int count=bytes(stmt,column); if(count<0 || count>16384) return null;
    byte[] buffer=new byte[count]; Marshal.Copy(p,buffer,0,count);
    return new UTF8Encoding(false,true).GetString(buffer);
   }
   public void Dispose() { if(library!=IntPtr.Zero){FreeLibrary(library);library=IntPtr.Zero;} }
  }
 }

 public sealed class CodexParentReference {
  public string ParentThreadId,AgentNickname,IdentityToken,EdgeStatus;
  public bool Conflict,IsRoot;
 }
 public sealed class RolloutSnapshot {
  public bool Success;
  public long StartedTicks;
  public Dictionary<string,string> Paths=new Dictionary<string,string>(StringComparer.OrdinalIgnoreCase);
  public Dictionary<string,long> CheckedTicks=new Dictionary<string,long>(StringComparer.OrdinalIgnoreCase);
  public Dictionary<string,CodexParentReference> ParentReferences=new Dictionary<string,CodexParentReference>(StringComparer.OrdinalIgnoreCase);
 }

 // SQLite and rollout-header reads are restricted to a bounded background worker.
 public sealed class RolloutReader : IDisposable {
  private sealed class Entry { public string Revision,Path; public long StartedTicks; public CodexParentReference Parent; }
  private readonly object gate=new object();
  private readonly CancellationTokenSource stop=new CancellationTokenSource();
  private readonly Dictionary<string,Entry> entries=new Dictionary<string,Entry>(StringComparer.OrdinalIgnoreCase);
  private readonly Dictionary<string,long> attempts=new Dictionary<string,long>(StringComparer.OrdinalIgnoreCase);
  private Dictionary<string,string> wanted=new Dictionary<string,string>(StringComparer.OrdinalIgnoreCase);
  private Dictionary<string,string> pendingIds;
  private Task<RolloutSnapshot> pending,abandoned;
  private string home="",pendingHome="";
  private long pendingStarted;

  public RolloutSnapshot Snapshot(string requestedHome,string[] ids) { return Snapshot(requestedHome,ids,null); }
  public RolloutSnapshot Snapshot(string requestedHome,string[] ids,string[] revisions) {
   lock(gate) {
    if(!String.Equals(home,requestedHome,StringComparison.OrdinalIgnoreCase)) {
     home=requestedHome; entries.Clear(); attempts.Clear();
    }
    var next=new Dictionary<string,string>(StringComparer.OrdinalIgnoreCase);
    if(ids!=null) for(int i=0;i<ids.Length && i<768;i++) {
     string id=ids[i]; if(String.IsNullOrEmpty(id) || id.Length>128)continue;
     next[id]=revisions!=null && i<revisions.Length ? (revisions[i] ?? "") : "";
    }
    foreach(var old in new List<string>(entries.Keys)) {
     string revision;
     if(!next.TryGetValue(old,out revision) || !String.Equals(entries[old].Revision,revision,StringComparison.Ordinal)) entries.Remove(old);
    }
    foreach(var item in next) {
     string prior;
     if(wanted.TryGetValue(item.Key,out prior) && !String.Equals(prior,item.Value,StringComparison.Ordinal)) attempts.Remove(item.Key);
    }
    wanted=next;
    long now=Stopwatch.GetTimestamp();
    if(pending!=null && !pending.IsCompleted && (now-pendingStarted)>=4*Stopwatch.Frequency && (abandoned==null || abandoned.IsCompleted)) {
     abandoned=pending; pending=null;
    }
    if(pending!=null && pending.IsCompleted) {
     try {
      RolloutSnapshot value=pending.Result;
      if(String.Equals(home,pendingHome,StringComparison.OrdinalIgnoreCase)) foreach(var item in pendingIds) {
       string current,path;
       if(!wanted.TryGetValue(item.Key,out current) || !String.Equals(current,item.Value,StringComparison.Ordinal)) continue;
       value.Paths.TryGetValue(item.Key,out path);
       CodexParentReference parent=null;
       if(value.Success)value.ParentReferences.TryGetValue(item.Key,out parent);
       entries[item.Key]=new Entry {Revision=current,Path=value.Success ? path : null,StartedTicks=value.StartedTicks,Parent=parent};
      }
     } catch { }
     pending=null;
    }
    if(!stop.IsCancellationRequested && pending==null && wanted.Count>0) {
     var due=new List<string>();
     foreach(var item in wanted) {
      long last;
      if(!attempts.TryGetValue(item.Key,out last) || now-last>=5*Stopwatch.Frequency || !entries.ContainsKey(item.Key)) due.Add(item.Key);
     }
     due.Sort((a,b) => { long x,y; attempts.TryGetValue(a,out x); attempts.TryGetValue(b,out y); int c=x.CompareTo(y); return c!=0 ? c : StringComparer.OrdinalIgnoreCase.Compare(a,b); });
     if(due.Count>0) {
      if(due.Count>64)due.RemoveRange(64,due.Count-64);
      pendingIds=new Dictionary<string,string>(StringComparer.OrdinalIgnoreCase);
      foreach(string id in due) {pendingIds[id]=wanted[id];attempts[id]=now;}
      if(attempts.Count>4096) {
       var expired=new List<string>();
       foreach(string id in attempts.Keys)if(!wanted.ContainsKey(id))expired.Add(id);
       expired.Sort((a,b) => attempts[a].CompareTo(attempts[b]));
       foreach(string id in expired){if(attempts.Count<=4096)break;attempts.Remove(id);}
      }
      string capturedHome=home; string[] capturedIds=due.ToArray(); CancellationToken token=stop.Token;
      pendingHome=capturedHome; pendingStarted=now;
      pending=Task.Factory.StartNew(() => ReadNow(capturedHome,capturedIds,token),token,TaskCreationOptions.None,TaskScheduler.Default);
     }
    }
    var result=new RolloutSnapshot {Success=true};
    foreach(var item in entries) {
     if(!String.IsNullOrEmpty(item.Value.Path))result.Paths[item.Key]=item.Value.Path;
     if(item.Value.Parent!=null)result.ParentReferences[item.Key]=item.Value.Parent;
     result.CheckedTicks[item.Key]=item.Value.StartedTicks;
    }
    return result;
   }
  }
  public void RefreshSoon(string id) {lock(gate){if(!String.IsNullOrEmpty(id))attempts.Remove(id);}}
  public static RolloutSnapshot ReadNow(string home,string[] ids) {return ReadNow(home,ids,CancellationToken.None);}
  private static RolloutSnapshot ReadNow(string home,string[] ids,CancellationToken stop) {
   var result=new RolloutSnapshot {StartedTicks=Stopwatch.GetTimestamp()};
   try {
    string root=NormalizeLocal(home), database=Path.Combine(root,"state_5.sqlite");
    if(ids==null || ids.Length==0 || !Reader.SafeParents(root) || !Reader.SafeFile(database) ||
       !Reader.SafeFile(database+"-wal") || !Reader.SafeFile(database+"-shm") || !Reader.CanShareRead(database) ||
       !Reader.CanShareRead(database+"-wal") || !Reader.CanShareRead(database+"-shm")) return result;
    using(var sqlite=new Reader.Native()) {
     if(sqlite.Version()<3031000)return result;
     IntPtr db=IntPtr.Zero,query=IntPtr.Zero,edgeQuery=IntPtr.Zero; Reader.Native.ProgressFn progress=null;
     try {
      int rc=sqlite.Open(Reader.Utf8(database),out db,0x00000001|0x00008000|0x01000000,IntPtr.Zero);
      if(rc!=0 || db==IntPtr.Zero || sqlite.ReadOnly(db,Reader.Utf8("main"))!=1)return result;
      sqlite.BusyTimeout(db,0);sqlite.Limit(db,0,65536);
      var clock=Stopwatch.StartNew();progress=unused => stop.IsCancellationRequested || clock.ElapsedMilliseconds>=1500 ? 1 : 0;
      sqlite.SetProgress(db,1000,progress,IntPtr.Zero);
      rc=sqlite.Prepare(db,Reader.Utf8("SELECT rollout_path,history_mode,CAST(archived AS TEXT) FROM main.threads WHERE id=?1 LIMIT 2"),-1,out query,IntPtr.Zero);
      if(rc!=0 || query==IntPtr.Zero || sqlite.StatementReadOnly(query)!=1)return result;
      // Older Codex versions may not have this table. Its absence is not a
      // closed-agent signal; continue showing the last verified relationship.
      int edgeRc=sqlite.Prepare(db,Reader.Utf8("SELECT parent_thread_id,status FROM main.thread_spawn_edges WHERE child_thread_id=?1 LIMIT 2"),-1,out edgeQuery,IntPtr.Zero);
      if(edgeRc!=0 || edgeQuery==IntPtr.Zero || sqlite.StatementReadOnly(edgeQuery)!=1){
       if(edgeQuery!=IntPtr.Zero)sqlite.Finalize(edgeQuery);edgeQuery=IntPtr.Zero;
      }
      foreach(string id in ids) {
       if(stop.IsCancellationRequested || clock.ElapsedMilliseconds>=1500)return result;
       if(String.IsNullOrEmpty(id) || id.Length>128)continue;
       sqlite.Reset(query);sqlite.ClearBindings(query);byte[] key=Reader.Utf8(id);
       if(sqlite.BindText(query,1,key,key.Length-1,new IntPtr(-1))!=0)return result;
       rc=sqlite.Step(query);if(rc==101)continue;if(rc!=100)return result;
       string path=sqlite.Column(query,0),mode=sqlite.Column(query,1),archived=sqlite.Column(query,2);
       if(sqlite.Step(query)!=101)return result;
       CodexParentReference parent=null;
       bool valid=archived=="0" && (mode=="paginated" || mode=="legacy") && ValidatePath(root,id,path,out parent);
       if(!valid && archived=="0" && (mode=="paginated" || mode=="legacy")){
        string relocated;
        if(RelocatePath(root,id,path,out relocated,out parent)){path=relocated;valid=true;}
       }
       if(valid){
        if(edgeQuery!=IntPtr.Zero && parent!=null && !parent.Conflict && !parent.IsRoot){
         sqlite.Reset(edgeQuery);sqlite.ClearBindings(edgeQuery);
         if(sqlite.BindText(edgeQuery,1,key,key.Length-1,new IntPtr(-1))==0 && sqlite.Step(edgeQuery)==100){
          string edgeParent=sqlite.Column(edgeQuery,0), edgeStatus=sqlite.Column(edgeQuery,1);
          if(sqlite.Step(edgeQuery)==101){
           if(!String.Equals(edgeParent,parent.ParentThreadId,StringComparison.OrdinalIgnoreCase))parent.Conflict=true;
           else if(edgeStatus=="open" || edgeStatus=="closed")parent.EdgeStatus=edgeStatus;
          }
         }
        }
        result.Paths[id]=NormalizeLocal(path);if(parent!=null)result.ParentReferences[id]=parent;
       }
      }
      result.Success=true;
     } finally {if(edgeQuery!=IntPtr.Zero)sqlite.Finalize(edgeQuery);if(query!=IntPtr.Zero)sqlite.Finalize(query);if(db!=IntPtr.Zero)sqlite.Close(db);GC.KeepAlive(progress);}
    }
   } catch {result.Paths.Clear();result.ParentReferences.Clear();result.Success=false;}
   finally {if(!result.Success){result.Paths.Clear();result.ParentReferences.Clear();}}
   return result;
  }
  private static string NormalizeLocal(string path) {
   if(String.IsNullOrWhiteSpace(path))throw new ArgumentException("Missing local path.");
   if(path.StartsWith(@"\\?\",StringComparison.OrdinalIgnoreCase))path=path.Substring(4);
   if(path.Length<3 || !Char.IsLetter(path[0]) || path[1]!=':' || (path[2]!='\\' && path[2]!='/'))throw new ArgumentException("Expected local drive path.");
   return Path.GetFullPath(path);
  }
  private static bool RelocatePath(string home,string id,string stale,out string relocated,out CodexParentReference parent) {
   relocated=null;parent=null;
   try {
    Guid thread;if(!Guid.TryParseExact(id,"D",out thread) || String.IsNullOrWhiteSpace(stale))return false;
    string name=Path.GetFileName(stale);
    string uuid=@"[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}";
    string pattern=@"^rollout-(?<date>\d{4}-\d{2}-\d{2})T\d{2}-\d{2}-\d{2}-"+
     System.Text.RegularExpressions.Regex.Escape(id)+@"(?:_"+uuid+@")?\.jsonl$";
    var match=System.Text.RegularExpressions.Regex.Match(name,pattern,System.Text.RegularExpressions.RegexOptions.IgnoreCase|System.Text.RegularExpressions.RegexOptions.CultureInvariant);
    DateTime day;
    if(!match.Success || !DateTime.TryParseExact(match.Groups["date"].Value,"yyyy-MM-dd",System.Globalization.CultureInfo.InvariantCulture,
       System.Globalization.DateTimeStyles.None,out day))return false;
    string candidate=Path.Combine(home,"sessions",day.ToString("yyyy",System.Globalization.CultureInfo.InvariantCulture),
     day.ToString("MM",System.Globalization.CultureInfo.InvariantCulture),day.ToString("dd",System.Globalization.CultureInfo.InvariantCulture),name);
    if(!ValidatePath(home,id,candidate,out parent) || String.IsNullOrEmpty(CaptureParentIdentity(candidate,id,null)))return false;
    relocated=candidate;return true;
   }catch{return false;}
  }
  private static bool ValidatePath(string home,string id,string path,out CodexParentReference parent) {
   parent=null;
   try {
    string root=NormalizeLocal(Path.Combine(home,"sessions")).TrimEnd(Path.DirectorySeparatorChar,Path.AltDirectorySeparatorChar)+Path.DirectorySeparatorChar;
    string full=NormalizeLocal(path);
    if(!full.StartsWith(root,StringComparison.OrdinalIgnoreCase))return false;
    string name=Path.GetFileName(full),prefix="-"+id; int position=name.LastIndexOf(prefix,StringComparison.OrdinalIgnoreCase);
    if(!name.StartsWith("rollout-",StringComparison.OrdinalIgnoreCase) || position<0)return false;
    string suffix=name.Substring(position+prefix.Length);Guid rolloutId;
    if(!String.Equals(suffix,".jsonl",StringComparison.OrdinalIgnoreCase) && !(suffix.Length==43 && suffix[0]=='_' && suffix.EndsWith(".jsonl",StringComparison.OrdinalIgnoreCase) && Guid.TryParseExact(suffix.Substring(1,36),"D",out rolloutId)))return false;
    for(DirectoryInfo dir=new DirectoryInfo(Path.GetDirectoryName(full));dir!=null;dir=dir.Parent) {
     string current=dir.FullName.TrimEnd(Path.DirectorySeparatorChar,Path.AltDirectorySeparatorChar)+Path.DirectorySeparatorChar;
     if(!current.StartsWith(root,StringComparison.OrdinalIgnoreCase))return false;
     FileAttributes a=dir.Attributes;if((a&FileAttributes.Directory)==0 || (a&FileAttributes.ReparsePoint)!=0)return false;
     if(String.Equals(current,root,StringComparison.OrdinalIgnoreCase))break;
    }
    if(!Reader.SafeFile(full))return false;
    byte[] buffer=new byte[65536],headerBytes=null;string line=null;
    using(FileStream file=File.Open(full,FileMode.Open,FileAccess.Read,FileShare.ReadWrite|FileShare.Delete)) using(var header=new MemoryStream()) {
     while(header.Length<=1048576) {
      int n=file.Read(buffer,0,buffer.Length);if(n<=0)break;int end=Array.IndexOf(buffer,(byte)10,0,n);int take=end<0?n:end;
      if(header.Length+take>1048576)return false;header.Write(buffer,0,take);
      if(end>=0){headerBytes=header.ToArray();line=new UTF8Encoding(false,true).GetString(headerBytes).TrimStart('\uFEFF').TrimEnd('\r');break;}
     }
    }
    if(line==null)return false;
    Type type=Type.GetType("System.Web.Script.Serialization.JavaScriptSerializer, System.Web.Extensions, Version=4.0.0.0, Culture=neutral, PublicKeyToken=31bf3856ad364e35",true);
    var record=type.GetMethod("DeserializeObject").Invoke(Activator.CreateInstance(type),new object[]{line}) as IDictionary<string,object>;
    object kind,payload,recorded; if(record==null || !record.TryGetValue("type",out kind) || !(kind is string) || (string)kind!="session_meta" || !record.TryGetValue("payload",out payload))return false;
    var meta=payload as IDictionary<string,object>;
    if(meta==null || !meta.TryGetValue("id",out recorded) || !(recorded is string) || !String.Equals((string)recorded,id,StringComparison.OrdinalIgnoreCase))return false;
    parent=ReadParent(meta,id);
    if(parent!=null && !parent.Conflict && !UniqueParentHeader(line))parent=new CodexParentReference {Conflict=true};
    if(parent!=null && !parent.Conflict)parent.IdentityToken=CaptureParentIdentity(full,id,headerBytes);
    return true;
   } catch {return false;}
  }
  private static IDictionary<string,object> Object(IDictionary<string,object> source,string key) {
   object value;return source!=null && source.TryGetValue(key,out value) ? value as IDictionary<string,object> : null;
  }
  private static bool UniqueParentHeader(string json) {
   try {
    Type observer=null;
    foreach(var assembly in AppDomain.CurrentDomain.GetAssemblies()) {
     observer=assembly.GetType("AITaskMonitor.CodexObservation.CodexRecentEventObserver",false);
     if(observer!=null)break;
    }
    var check=observer==null ? null : observer.GetMethod("HeaderHasUniqueKeys",System.Reflection.BindingFlags.Public|System.Reflection.BindingFlags.Static);
    return check!=null && (bool)check.Invoke(null,new object[]{json});
   } catch {return false;}
  }
  private static string CaptureParentIdentity(string path,string id,byte[] expectedHeader) {
   try {
    Type observer=null;
    foreach(var assembly in AppDomain.CurrentDomain.GetAssemblies()) {
     observer=assembly.GetType("AITaskMonitor.CodexObservation.CodexRecentEventObserver",false);
     if(observer!=null)break;
    }
    var check=observer==null ? null : observer.GetMethod("CaptureMatchingHeaderIdentity",System.Reflection.BindingFlags.Public|System.Reflection.BindingFlags.Static);
    return check==null ? "" : (string)check.Invoke(null,new object[]{path,id,expectedHeader});
   } catch {return "";}
  }
  private static string StringValue(IDictionary<string,object> source,string key) {
   object value;return source!=null && source.TryGetValue(key,out value) ? value as string : null;
  }
  private static CodexParentReference ReadParent(IDictionary<string,object> meta,string id) {
   var source=Object(meta,"source");
   var spawn=Object(Object(source,"subagent"),"thread_spawn");
   string parent=StringValue(meta,"parent_thread_id"),name=StringValue(meta,"agent_nickname"),path=StringValue(meta,"agent_path");
   bool hasHint=meta.ContainsKey("parent_thread_id") || meta.ContainsKey("agent_nickname") || meta.ContainsKey("agent_path") ||
                (source!=null && source.ContainsKey("subagent"));
   if(!hasHint) {
    string origin=StringValue(meta,"source"); object threadSource;
    bool knownOrigin=origin=="cli" || origin=="vscode" || origin=="exec" || origin=="mcp";
    bool knownThread=!meta.TryGetValue("thread_source",out threadSource) || threadSource==null ||
                     String.Equals(threadSource as string,"user",StringComparison.Ordinal) ||
                     String.Equals(threadSource as string,"agent_created_thread",StringComparison.Ordinal);
    return knownOrigin && knownThread ? new CodexParentReference {IsRoot=true} : new CodexParentReference {Conflict=true};
   }
   Guid parentId,childId;
   object threadKind;
   if((meta.TryGetValue("thread_source",out threadKind) && threadKind!=null && !String.Equals(threadKind as string,"subagent",StringComparison.Ordinal)) ||
      spawn==null || !Guid.TryParseExact(parent,"D",out parentId) || !Guid.TryParseExact(id,"D",out childId) || parentId==childId ||
      String.IsNullOrWhiteSpace(name) || name.Length>256 || name.IndexOfAny(new char[]{'\r','\n','\0'})>=0 ||
      !String.Equals(parent,StringValue(spawn,"parent_thread_id"),StringComparison.Ordinal) ||
      !String.Equals(name,StringValue(spawn,"agent_nickname"),StringComparison.Ordinal) ||
      !String.Equals(path,StringValue(spawn,"agent_path"),StringComparison.Ordinal) ||
      String.IsNullOrEmpty(path) || Encoding.UTF8.GetByteCount(path)>1024 ||
      !System.Text.RegularExpressions.Regex.IsMatch(path,@"^/root/[A-Za-z0-9_-]+(?:/[A-Za-z0-9_-]+)*$"))return new CodexParentReference {Conflict=true};
   foreach(char c in name)if(c<32 || c==127)return new CodexParentReference {Conflict=true};
   return new CodexParentReference {ParentThreadId=parent,AgentNickname=name.Trim()};
  }
  public void Dispose(){stop.Cancel();}
 }
}
'@
 }
 $script:codexTitleReader=[AITaskMonitor.CodexTitles.Reader]::new()
 $script:codexRolloutReader=[AITaskMonitor.CodexTitles.RolloutReader]::new()
}catch{}
Write-PreviewStartupStage 'codex-reader-after'
$script:codexRecentEventObserver=$null
$script:codexRootEvidenceReader=$null
try{
 if(-not ('AITaskMonitor.CodexObservation.CodexRecentEventObserver' -as [type])){
  Add-Type -Path (Join-Path $PSScriptRoot 'CodexRecentEventObserver.cs') -ErrorAction Stop
 }
 $script:codexRecentEventObserver=[AITaskMonitor.CodexObservation.CodexRecentEventObserver]::new($sessionsDirectory)
 $script:codexRootEvidenceReader=[AITaskMonitor.CodexObservation.CodexRootEvidenceReader]::new($codexHome)
}catch{}
Write-PreviewStartupStage 'observer-after'
$script:lastClaudeTasks = @()
$script:sourceErrors = @()
$script:sourcePartialConnections = @()
$script:sourcePartialData = @()
$script:sourceCodexIncomplete = $false
$script:compactTaskId = ""
$script:compactSelectionRevision = [long]0
$script:compactManualSelectionPending = $false
$script:sourceWorkerActive = $false
$script:sourceWorkerError = $false
$script:sourceSnapshotSelectionRevision = [long]0
$script:compactShowProviderLabels = $false
$script:compactScrollTaskId = ''
$script:compactWorkerError = $false
$script:previewCompactSourceFailure = $false
$script:taskPriority = @{}
$script:taskPriorityCounter = 0
$script:relatedAgentsExpanded = @{}
$script:relatedAgentButtons = @{}
$script:planScrollViewers = [Collections.Hashtable]::new([StringComparer]::Ordinal)
$script:planScrollPositions = [Collections.Hashtable]::new([StringComparer]::Ordinal)
$script:relatedScrollViewers = [Collections.Hashtable]::new([StringComparer]::Ordinal)
$script:relatedScrollPositions = [Collections.Hashtable]::new([StringComparer]::Ordinal)
$script:settingsPath = if($PreferencesFile){$preferencesPath}else{Join-Path $dataDirectory "settings.json"}
$script:diagnosticDirectory = if($DiagnosticDirectory){$DiagnosticDirectory}else{Join-Path (Split-Path -Parent $script:settingsPath) "diagnostics"}
$script:diagnosticRuntime = $null
$script:diagnosticError = ""
$script:diagnosticModulesAvailable = $true
$script:claudeLoopChannel=$null
$script:claudeLoopStates=New-Object System.Collections.Hashtable ([StringComparer]::Ordinal)
$script:claudeLoopError=""
$script:claudeLoopModulesAvailable=$false
$script:previewDiagnosticFailure=""
$script:previewReaderFailure=""
try {
 foreach($module in @("DiagnosticPolicy.ps1","DiagnosticStore.ps1","LoopDetection.ps1","DiagnosticCollector.ps1","DiagnosticRuntime.ps1")){
  $modulePath=Join-Path $PSScriptRoot $module
  if(-not (Test-Path -LiteralPath $modulePath -PathType Leaf)){throw "Diagnostic module missing."}
  . $modulePath
 }
}catch{$script:diagnosticModulesAvailable=$false;$script:diagnosticError="Журнал недоступен";if($PreviewStartupReadyFile){$script:previewDiagnosticFailure=$_.Exception.ToString()}}
try{
 . (Join-Path $PSScriptRoot "ClaudeLoopDetection.ps1")
 if(-not (Test-Path -LiteralPath (Join-Path $PSScriptRoot "ClaudeLoopChannel.cs") -PathType Leaf)){throw "Claude loop channel missing."}
 $script:claudeLoopModulesAvailable=$true
}catch{$script:claudeLoopModulesAvailable=$false}
try { . (Join-Path $PSScriptRoot "ClaudeReaderCore.ps1") }catch{if($PreviewStartupReadyFile){$script:previewReaderFailure=$_.Exception.ToString()}}
$script:claudeRetentionAvailable=$false
try{
 if(-not ('AITaskMonitor.Claude.Retention' -as [type])){
  Add-Type -AssemblyName System.Web.Extensions
  Add-Type -Path (Join-Path $PSScriptRoot 'ClaudeRetention.cs') -ReferencedAssemblies System.Web.Extensions
 }
 $script:claudeRetentionAvailable=$true
}catch{}
$script:releaseUpdatesAvailable=$false
$script:releaseUpdatesPath=Join-Path $PSScriptRoot "ReleaseUpdates.ps1"
try { . $script:releaseUpdatesPath;if(-not $script:isStoreEdition){Initialize-UpdateTransport};$script:releaseUpdatesAvailable=$true }catch{}
$script:externalProviderController=$null
$script:externalProviderModulesAvailable=$false
$script:lastExternalTasks=@()
$script:seenExternalConnections=@{}
try{
 . (Join-Path $PSScriptRoot 'integrations\ProviderEventView.ps1')
 . (Join-Path $PSScriptRoot 'integrations\ProviderRuntime.ps1')
 $script:externalProviderController=New-ExternalProviderController
 $script:externalProviderModulesAvailable=$true
}catch{}
$script:kimiModulesAvailable=$false
$script:kimiController=$null
try{
 . (Join-Path $PSScriptRoot 'integrations\KimiRuntime.ps1')
 $script:kimiController=New-KimiMonitorController -AppRoot $PSScriptRoot
 $script:kimiModulesAvailable=$true
}catch{}
$script:deepSeekModulesAvailable=$false
$script:deepSeekController=$null
try{
 . (Join-Path $PSScriptRoot 'integrations\DeepSeekRuntime.ps1')
 $script:deepSeekController=New-DeepSeekMonitorController -AppRoot $PSScriptRoot
 $script:deepSeekModulesAvailable=$true
}catch{}
$script:hermesModulesAvailable=$false
$script:hermesController=$null
$script:hermesPreviewRequest=''
if(-not $PreviewSources){
 try{
  . (Join-Path $PSScriptRoot 'integrations\HermesRuntime.ps1')
  $script:hermesController=New-HermesMonitorController -AppRoot $PSScriptRoot
  $script:hermesModulesAvailable=$true
 }catch{}
}
$script:codexCloudModulesAvailable=$false
$script:codexCloudController=$null
$script:codexCloudPreferenceError=''
try{
 if(-not ('AITaskMonitor.CodexCloud.Command' -as [type])){Add-Type -Path (Join-Path $PSScriptRoot 'integrations\CodexCloudProcess.cs') -ErrorAction Stop}
 . (Join-Path $PSScriptRoot 'integrations\CodexCloudRuntime.ps1')
 $script:codexCloudController=New-CodexCloudController
 $script:codexCloudModulesAvailable=$true
}catch{}
$script:currentVersion='0.2.23'
$script:availableUpdate=$null
$script:dismissedUpdate=''
$script:updateRequest=$null
$script:updateCancellation=$null
$script:updateParser=$null
$script:updateParserRequest=$null
$script:updateTransportResult=$null
$script:updateRetry=if($script:releaseUpdatesAvailable){New-UpdateRetryState}else{$null}
$script:themeMode = "system"
$script:resolvedTheme = "dark"
$script:palette = @{}
$script:motionEnabled = $false
$accentColor = [Windows.SystemParameters]::WindowGlassColor
$script:accentHex = "#{0:X2}{1:X2}{2:X2}" -f $accentColor.R, $accentColor.G, $accentColor.B
$accentLuma = (0.299 * $accentColor.R) + (0.587 * $accentColor.G) + (0.114 * $accentColor.B)
$script:accentForeground = if ($accentLuma -gt 155) { "#161616" } else { "#FFFFFF" }
$script:languageMode='system'
$script:resolvedLanguage='ru'
$script:translations=@{
 'Окно всегда поверх других окон'='Keep window on top'
 'Свернуть в панель задач'='Minimize to taskbar'
 'Компактный режим'='Compact view'
 'Закрыть'='Close'
 'Ход выполнения'='Progress'
 'Открыть настройки'='Open settings'
 'Настройки'='Settings'
 'Развернуть'='Expand'
 'Назад к задачам'='Back to tasks'
 'Внешний вид'='Appearance'
 'Системная'='System'
 'Системный'='System'
 'Тёмная'='Dark'
 'Светлая'='Light'
 'Язык'='Language'
 'Источники'='Sources'
 'Использует установленный Codex, его вход в аккаунт и интернет. Статус облачных задач может быть неподтверждённым.'='Uses the installed Codex, its signed-in account and the internet. Cloud task status may be unconfirmed.'
 'Не удалось получить облачные задачи. Проверьте установку Codex, вход и интернет.'='Could not retrieve cloud tasks. Check the Codex installation, sign-in and internet connection.'
 'Показаны не все облачные задачи.'='Not all cloud tasks are shown.'
 'Не удалось сохранить настройку облака.'='Could not save the cloud setting.'
 'Не удалось сохранить настройку. Облако может включиться после перезапуска.'='Could not save the setting. Cloud monitoring may resume after restart.'
 'Проверка'='Checking'
 'Облако: '='Cloud: '
 'Перед подключением обновите все используемые копии Claude Code, в том числе в Claude Desktop, до версии 2.1.101 или новее. Перед подключением или отключением закройте Claude Code, Claude Desktop и другие программы, которые могут изменять настройки Claude Code, включая их фоновые процессы. Приложение не проверяет версии и закрытие программ автоматически. Приложение добавит локальные hooks в настройки Claude Code. Права администратора, токены и вход в аккаунт не нужны. После подключения перезапустите Claude Desktop или Claude Code. Пока отслеживаются только локальные сессии.'='Before connecting, update every copy of Claude Code you use, including in Claude Desktop, to version 2.1.101 or later. Before connecting or disconnecting, close Claude Code, Claude Desktop and other programs that may change Claude Code settings, including their background processes. The app does not automatically check versions or whether these programs are closed. The app adds local hooks to Claude Code settings. No administrator rights, tokens or sign-in are needed. Restart Claude Desktop or Claude Code after connecting. Only local sessions are monitored for now.'
 'Приложение добавит локальный плагин OpenCode. Поддерживаются совместимые версии 1 начиная с 1.18.29 и версия 2. После подключения перезапустите OpenCode.'='The app adds a local OpenCode plugin. Compatible versions 1.18.29 and later within version 1, and version 2, are supported. Restart OpenCode after connecting.'
 'Не удалось подтвердить установку или совместимость OpenCode'='Could not confirm the OpenCode installation or compatibility'
 'Не удалось прочитать подключение OpenCode'='Could not read the OpenCode connection'
 'Для локальных задач Kimi Code CLI 2.5.0, установленного через npm: скопируйте путь, откройте в Kimi меню /plugins и установите плагин через Custom. Затем выполните /reload или откройте новую сессию. Статус задач не подтверждён; завершённые задачи могут оставаться в списке. Отключение выполняется в меню Kimi.'='For local tasks in Kimi Code CLI 2.5.0 installed via npm: copy the path, open /plugins in Kimi and install the plugin through Custom. Then run /reload or open a new session. Task status is unconfirmed; finished tasks may remain listed. Disable the plugin in Kimi.'
 'Скопировать путь'='Copy path'
 'Плагин включён'='Plugin enabled'
 'Плагин отключён'='Plugin disabled'
 'Плагин не установлен'='Plugin not installed'
 'Не удалось проверить плагин Kimi Code.'='Could not check the Kimi Code plugin.'
 'Не удалось скопировать путь.'='Could not copy the path.'
 'Подключение проверено с DeepSeek Harness 0.2.1-rc.5 и pnpm 11.25.0. Приложение добавит локальный плагин в выбранный профиль. После подключения перезапустите DeepSeek Harness.'='Connection has been tested with DeepSeek Harness 0.2.1-rc.5 and pnpm 11.25.0. The app adds a local plugin to the selected profile. Restart DeepSeek Harness after connecting.'
 'Профиль'='Profile'
 'Профиль DeepSeek Harness'='DeepSeek Harness profile'
 'Выберите профиль'='Select a profile'
 'Подключение DeepSeek Harness неполное или его файлы изменены.'='The DeepSeek Harness connection is incomplete or its files were changed.'
 'Версия DeepSeek Harness или pnpm не подтверждена.'='The DeepSeek Harness or pnpm version could not be verified.'
 'Не удалось изменить подключение DeepSeek Harness.'='Could not change the DeepSeek Harness connection.'
 'Не удалось проверить профиль DeepSeek Harness.'='Could not check the DeepSeek Harness profile.'
 'Профиль DeepSeek Desktop пока не поддерживается.'='The DeepSeek Desktop profile is not supported yet.'
 'Профиль Hermes'='Hermes profile'
 'Подготовить'='Prepare'
 'Не подготовлен'='Not prepared'
 'Плагин подготовлен'='Plugin prepared'
 'Включён локально'='Enabled locally'
 'Отключён локально'='Disabled locally'
 'Подготовка'='Preparing'
 'Не удалось подготовить плагин Hermes.'='Could not prepare the Hermes plugin.'
 'Не удалось проверить профиль Hermes.'='Could not check the Hermes profile.'
 'Не удалось скопировать команду.'='Could not copy the command.'
 'Выберите профиль и нажмите «Подготовить». Полностью закройте Hermes и фоновые службы. Выполните команду включения в PowerShell. После запуска или переподключения монитора дождитесь статуса «Включён локально» у выбранного профиля, затем запустите или перезапустите Hermes. Прежние задачи не показываются. Для отключения снова закройте Hermes и фоновые службы и выполните команду отключения в PowerShell. Перед запуском менеджера команда локально проверяет файлы .env, которые могут содержать ключи; сама проверка не сохраняет, не выводит и не передаёт их. Проверено с исходной установкой Hermes Agent v0.22.7.'='Select a profile and choose Prepare. Close Hermes and its background services completely. Run the enable command in PowerShell. After starting or reconnecting the monitor, wait until the selected profile says “Enabled locally”, then start or restart Hermes. Previous tasks are not shown. To disable, close Hermes and its background services again and run the disable command in PowerShell. Before starting the manager, the command checks local .env files, which may contain keys; the check itself does not save, display or transmit them. Tested with a source installation of Hermes Agent v0.22.7.'
 'Включение: '='Enable: '
 'Отключение: '='Disable: '
 'Команда включения Hermes'='Hermes enable command'
 'Команда отключения Hermes'='Hermes disable command'
 'Журнал'='Journal'
 'Срок хранения'='Retention period'
 'Срок хранения журнала'='Journal retention period'
 'Максимальный размер'='Maximum size'
 'Максимальный размер журнала'='Maximum journal size'
 'Хранение Claude Code'='Claude Code storage'
 'Срок хранения событий'='Event retention period'
 'Максимальный размер событий'='Maximum event size'
 'События очищаются автоматически. Резервные копии настроек хранятся 30 дней; последняя сохраняется.'='Events are cleaned automatically. Settings backups are kept for 30 days; the most recent is retained.'
 'Не удалось очистить данные Claude Code'='Could not clean Claude Code data'
 'Настройки хранения Claude Code повреждены'='Claude Code storage settings are invalid'
 'Не удалось сохранить настройки хранения Claude Code'='Could not save Claude Code storage settings'
 'Очистка Claude Code недоступна'='Claude Code cleanup is unavailable'
 'Открыть журнал'='Open journal'
 'Очистить'='Clear'
 'Удалить все события журнала? История Codex и Claude Code не изменится.'='Delete all journal events? Codex and Claude Code history will not change.'
 'Удалить'='Delete'
 'Отмена'='Cancel'
 'Возможный цикл'='Possible loop'
 'Количество ошибок'='Error count'
 'Количество повторных ошибок для предупреждения'='Repeated error threshold'
 'Интервал'='Time window'
 'Интервал для повторных ошибок'='Time window for repeated errors'
 'Предупреждение не останавливает задачу.'='The warning does not stop the task.'
 'О приложении'='About'
 'Отзывы и предложения'='Feedback and suggestions'
 'Адрес для отзывов и предложений'='Feedback email address'
 'Скопировать адрес'='Copy email address'
 'Не удалось скопировать адрес. Выделите его и скопируйте вручную.'='Could not copy the address. Select and copy it manually.'
 'Не удалось открыть почтовое приложение. Напишите на truea.k.a.ru@gmail.com.'='Could not open your email app. Write to truea.k.a.ru@gmail.com.'
 'Назад к настройкам'='Back to settings'
 'AI Task Monitor показывает задачи и доступные сведения об их ходе. Локальные источники: Codex, Claude Code, OpenCode, DeepSeek Harness, Kimi Code и Hermes Agent. Для Codex также доступны облачные задачи с неподтверждённым статусом.'='AI Task Monitor shows tasks and available progress information. Local sources: Codex, Claude Code, OpenCode, DeepSeek Harness, Kimi Code and Hermes Agent. Codex cloud tasks are also available with unconfirmed status.'
 'При нескольких источниках можно переключать задачи по вкладкам. Компактное окно остаётся поверх других и показывает до трёх задач с переключением между ними. Тему можно выбрать вручную или использовать тему Windows. Если источник недоступен, приложение сообщит об этом.'='When multiple sources are available, use tabs to switch between them. The compact window stays on top and lets you switch between up to three tasks. Choose a theme or follow Windows. The app reports unavailable sources.'
 'Если задача публикует план, приложение показывает выполненные, текущий и следующие этапы. В карточке одновременно видны до пяти этапов; остальные можно прокрутить. Без плана отображается текущее действие без списка этапов.'='When a task publishes a plan, the app shows completed, current and upcoming steps. Up to five steps are visible at once; scroll to see the rest. Without a plan, only the current action is shown.'
 'Если источник сообщает общий прогресс задачи, точный процент показывается числом, а приблизительный — со знаком ≈. Если известен только план, показывается текущий этап или число завершённых этапов.'='When a source reports overall task progress, an exact percentage is shown as a number and an estimate is marked ≈. If only a plan is available, the current step or completed step count is shown.'
 'Диагностический журнал хранится локально. В настройках можно выбрать срок и размер хранения, просмотреть события или очистить журнал.'='The diagnostic journal stays on this device. In Settings you can choose its retention period and size, view events or clear the journal.'
 'Приложение может предупредить о возможном цикле при повторных ошибках одной команды. Это предположение, оно не останавливает задачу.'='The app may warn about a possible loop when one command repeatedly fails. This is a warning only and does not stop the task.'
 'Данные задач обрабатываются локально. Для Claude Code после подключения используются локальные hooks. Самому монитору не нужны вход в аккаунт, токены или права администратора.'='Task data is processed locally. Claude Code uses local hooks after connection. The monitor does not require sign-in, tokens or administrator rights.'
 'При запуске и раз в сутки приложение проверяет новые версии на GitHub, не отправляя данные задач. Отзыв можно написать через почтовое приложение; сообщение отправляется только по вашему решению.'='The app checks GitHub for updates at startup and daily without sending task data. Feedback opens in your email app and is sent only if you choose to send it.'
 'Обновления этой версии устанавливаются через Microsoft Store. Отзыв можно написать через почтовое приложение; сообщение отправляется только по вашему решению.'='Updates for this edition are installed through Microsoft Store. Feedback opens in your email app and is sent only if you choose to send it.'
 'Фильтр журнала по задаче'='Filter journal by task'
 'События журнала'='Journal events'
 'Доступна новая версия'='A new version is available'
 'Скачайте приложение, полностью закройте старую версию и переустановите новую.'='Download the app, quit the old version completely, and install the new one.'
 'Не удалось открыть страницу загрузки.'='Could not open the download page.'
 'Позже'='Later'
 'Напомнить при следующем запуске'='Remind me next time'
 'Скачать'='Download'
 'Скачать новую версию'='Download the new version'
 'Нет данных'='No data'
 'Нет данных от '='No data from '
 'Часть данных недоступна'='Some data is unavailable'
 'Список задач Codex может быть неполным'='The Codex task list may be incomplete'
 'Статус не подтверждён. Из журнала: '='Status unconfirmed. From log: '
 'Статус не подтверждён. Последнее: '='Status unconfirmed. Last: '
 'Последнее: '='Last: '
 'Подключён'='Connected'
 'Подключён частично'='Partially connected'
 'Не подключён'='Not connected'
 'Не найден'='Not found'
 'Установка не подтверждена'='Installation unconfirmed'
 'Не удалось подтвердить установку Claude Code'='Could not confirm that Claude Code is installed'
 'Подключить'='Connect'
 'Отключить'='Disconnect'
 'Claude Code не найден на этом компьютере'='Claude Code was not found on this computer'
 'Подключить Claude Code. Claude Code не найден'='Connect Claude Code. Claude Code was not found'
 'Не удалось прочитать настройки Claude Code'='Could not read Claude Code settings'
 'Claude Code: не удалось прочитать настройки'='Claude Code: could not read settings'
 'Подключение неполное. Нажмите, чтобы восстановить.'='Connection is incomplete. Select to repair it.'
 'Статус не подтверждён'='Status unconfirmed'
 'Выполняется'='Working'
 'Выполняет команду'='Running a command'
 'Читает файл'='Reading a file'
 'Изменяет файл'='Editing a file'
 'Выполняет поиск'='Searching'
 'Ожидает подтверждения'='Waiting for confirmation'
 'Задача Claude Code'='Claude Code task'
 'Задача Codex'='Codex task'
 'Обрабатывает новый запрос'='Processing a new request'
 'Выполняет действие'='Running an action'
 'Действие завершено'='Action completed'
 'Ошибка действия'='Action failed'
 'Добавлен этап'='Step added'
 'Завершён этап'='Step completed'
 'Этап завершён'='Step completed'
 'Запущен дополнительный агент'='Subagent started'
 'Дополнительный агент завершён'='Subagent finished'
 'Выполняет: '='Running: '
 'Завершено: '='Completed: '
 'Ошибка: '='Failed: '
 'Добавлен этап: '='Step added: '
 'Завершён этап: '='Step completed: '
 'План задачи'='Task plan'
 'План не подтверждён'='Plan unconfirmed'
 'План не подтверждён; список может быть неполным'='Plan unconfirmed; the list may be incomplete'
 'По известным этапам, возможна неточность'='Based on observed steps; may be inaccurate'
 ' этапов'=' steps'
 'Приблизительная оценка'='Approximate estimate'
 'Скрыть'='Hide'
 'План ещё не опубликован этой задачей'='This task has not published a plan yet'
 'Без названия'='Untitled'
 'Показать задачу: '='Show task: '
 'Активных задач сейчас нет'='No active tasks'
 'Нет отображаемых задач'='No tasks to display'
 'Журнал недоступен'='Journal unavailable'
 'Журнал очищен, но недоступен'='Journal was cleared but is unavailable'
 'Не удалось обновить журнал'='Could not update the journal'
 'Не удалось сохранить настройки журнала'='Could not save journal settings'
 'Не удалось применить очистку журнала'='Could not apply journal cleanup'
 'Не удалось очистить журнал'='Could not clear the journal'
 'Настройка недоступна'='Setting unavailable'
 'Не удалось сохранить настройки предупреждения'='Could not save warning settings'
 'Предупреждение Claude Code недоступно'='Claude Code loop warning unavailable'
 'Все задачи'='All tasks'
 'Задача обнаружена'='Task observed'
 'Работа началась'='Task started'
 'Работа завершена'='Task completed'
 'Работа прервана'='Task interrupted'
 'Источник недоступен'='Source unavailable'
 'Источник восстановлен'='Source restored'
 'Действие началось'='Action started'
 'Нет событий для этой задачи'='No events for this task'
 'Пока нет событий'='No events yet'
 'Не удалось открыть журнал'='Could not open the journal'
 'Все'='All'
 'Не удалось обновить задачи'='Could not refresh tasks'
 'Файл настройки не найден'='Configuration file not found'
 'Ошибка подключения'='Connection error'
 'Выход'='Quit'
 'Не удалось сохранить язык'='Could not save language'
}
function Tr([string]$text){
 if($script:resolvedLanguage -eq 'en' -and $script:translations.ContainsKey($text)){return [string]$script:translations[$text]}
 return $text
}

[xml]$xaml = @"
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
 Title="AI task monitor" Width="590" Height="760" MinWidth="500" MinHeight="500" WindowStartupLocation="CenterScreen" Topmost="True"
 WindowStyle="None" AllowsTransparency="True" Background="Transparent" ResizeMode="CanResize" SnapsToDevicePixels="True"
 TextOptions.TextFormattingMode="Display" TextOptions.TextRenderingMode="ClearType">
 <Window.Resources>
  <SolidColorBrush x:Key="Surface" Color="#202020"/>
  <SolidColorBrush x:Key="SurfaceRaised" Color="#282828"/>
  <SolidColorBrush x:Key="Border" Color="#393939"/>
  <SolidColorBrush x:Key="TextPrimary" Color="#F1F1F1"/>
  <SolidColorBrush x:Key="TextSecondary" Color="#ACACAC"/>
  <SolidColorBrush x:Key="TextMuted" Color="#989898"/>
  <SolidColorBrush x:Key="Accent" Color="$script:accentHex"/>
  <SolidColorBrush x:Key="SurfaceHover" Color="#333333"/>
  <SolidColorBrush x:Key="SurfacePressed" Color="#3B3B3B"/>
  <SolidColorBrush x:Key="Divider" Color="#343434"/>
  <SolidColorBrush x:Key="Track" Color="#3A3A3A"/>
  <SolidColorBrush x:Key="ScrollThumbBrush" Color="#555555"/>
  <SolidColorBrush x:Key="ScrollThumbHoverBrush" Color="#747474"/>
  <SolidColorBrush x:Key="TooltipSurface" Color="#171717"/>
  <SolidColorBrush x:Key="TooltipBorder" Color="#3D3D3D"/>
  <Style TargetType="ToolTip">
   <Setter Property="OverridesDefaultStyle" Value="True"/>
   <Setter Property="Background" Value="Transparent"/>
   <Setter Property="BorderBrush" Value="Transparent"/>
   <Setter Property="BorderThickness" Value="0"/>
   <Setter Property="Padding" Value="0"/>
   <Setter Property="SnapsToDevicePixels" Value="True"/>
   <Setter Property="UseLayoutRounding" Value="True"/>
   <Setter Property="Placement" Value="Bottom"/>
   <Setter Property="VerticalOffset" Value="4"/>
   <Setter Property="MaxWidth" Value="360"/>
   <Setter Property="HasDropShadow" Value="False"/>
   <Setter Property="Template"><Setter.Value><ControlTemplate TargetType="ToolTip">
    <Grid Background="Transparent" SnapsToDevicePixels="True" UseLayoutRounding="True">
     <Border Background="{DynamicResource TooltipSurface}" BorderBrush="{DynamicResource TooltipBorder}" BorderThickness="1" CornerRadius="10" Padding="12,10" SnapsToDevicePixels="True">
      <Border.Effect><DropShadowEffect BlurRadius="18" ShadowDepth="5" Direction="270" Opacity="0.42" Color="#000000" RenderingBias="Quality"/></Border.Effect>
      <TextBlock Text="{TemplateBinding Content}" TextWrapping="Wrap" FontFamily="Segoe UI Variable Text" FontSize="12" LineHeight="17" Foreground="{DynamicResource TextPrimary}"/>
     </Border>
    </Grid>
   </ControlTemplate></Setter.Value></Setter>
  </Style>
  <Thickness x:Key="CursorHintShadowInset">18,18,18,23</Thickness>
  <Style x:Key="CursorHintStyle" TargetType="ToolTip" BasedOn="{StaticResource {x:Type ToolTip}}">
   <Setter Property="MaxWidth" Value="396"/>
   <Setter Property="Template"><Setter.Value><ControlTemplate TargetType="ToolTip">
    <Grid Background="Transparent" SnapsToDevicePixels="True" UseLayoutRounding="True">
     <Border Margin="{StaticResource CursorHintShadowInset}" Background="{DynamicResource TooltipSurface}" BorderBrush="{DynamicResource TooltipBorder}" BorderThickness="1" CornerRadius="10" Padding="12,10" SnapsToDevicePixels="True">
      <Border.Effect><DropShadowEffect BlurRadius="18" ShadowDepth="5" Direction="270" Opacity="0.42" Color="#000000" RenderingBias="Quality"/></Border.Effect>
      <TextBlock Text="{TemplateBinding Content}" TextWrapping="Wrap" FontFamily="Segoe UI Variable Text" FontSize="12" LineHeight="17" Foreground="{DynamicResource TextPrimary}"/>
     </Border>
    </Grid>
   </ControlTemplate></Setter.Value></Setter>
  </Style>
  <Style x:Key="KeyboardFocusStyle">
   <Setter Property="Control.Template"><Setter.Value><ControlTemplate><Border BorderBrush="{DynamicResource Accent}" BorderThickness="1" CornerRadius="6"/></ControlTemplate></Setter.Value></Setter>
  </Style>
  <Style TargetType="Button">
   <Setter Property="FontFamily" Value="Segoe UI Variable Text"/>
   <Setter Property="Cursor" Value="Hand"/>
   <Setter Property="FocusVisualStyle" Value="{StaticResource KeyboardFocusStyle}"/>
  </Style>
  <Style x:Key="TitleButton" TargetType="Button">
   <Setter Property="Width" Value="36"/><Setter Property="Height" Value="34"/>
   <Setter Property="Background" Value="Transparent"/><Setter Property="BorderThickness" Value="0"/>
   <Setter Property="Foreground" Value="{DynamicResource TextSecondary}"/>
   <Setter Property="Template">
    <Setter.Value><ControlTemplate TargetType="Button">
    <Border x:Name="ButtonSurface" Background="{TemplateBinding Background}" BorderBrush="Transparent" BorderThickness="0" CornerRadius="5">
      <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/>
     </Border>
     <ControlTemplate.Triggers>
      <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="ButtonSurface" Property="Background" Value="{DynamicResource SurfaceHover}"/></Trigger>
      <Trigger Property="IsPressed" Value="True"><Setter TargetName="ButtonSurface" Property="Background" Value="{DynamicResource SurfacePressed}"/></Trigger>
     </ControlTemplate.Triggers>
    </ControlTemplate></Setter.Value>
   </Setter>
  </Style>
  <Style x:Key="SettingsOptionStyle" TargetType="Button">
   <Setter Property="Height" Value="34"/><Setter Property="Padding" Value="10,0"/>
   <Setter Property="HorizontalContentAlignment" Value="Left"/><Setter Property="Background" Value="Transparent"/><Setter Property="BorderThickness" Value="0"/>
   <Setter Property="Foreground" Value="{DynamicResource TextPrimary}"/>
   <Setter Property="Template"><Setter.Value><ControlTemplate TargetType="Button">
    <Border x:Name="OptionSurface" Background="{TemplateBinding Background}" BorderBrush="Transparent" BorderThickness="0" CornerRadius="5" Padding="{TemplateBinding Padding}">
     <ContentPresenter HorizontalAlignment="{TemplateBinding HorizontalContentAlignment}" VerticalAlignment="Center"/>
    </Border>
    <ControlTemplate.Triggers>
     <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="OptionSurface" Property="Background" Value="{DynamicResource SurfaceHover}"/></Trigger>
     <Trigger Property="IsPressed" Value="True"><Setter TargetName="OptionSurface" Property="Background" Value="{DynamicResource SurfacePressed}"/></Trigger>
    </ControlTemplate.Triggers>
   </ControlTemplate></Setter.Value></Setter>
  </Style>
  <Style x:Key="FooterNavStyle" TargetType="Button">
   <Setter Property="Height" Value="38"/><Setter Property="Padding" Value="10,0"/>
   <Setter Property="HorizontalContentAlignment" Value="Left"/><Setter Property="Background" Value="Transparent"/><Setter Property="BorderThickness" Value="0"/>
   <Setter Property="Foreground" Value="{DynamicResource TextPrimary}"/><Setter Property="Cursor" Value="Hand"/>
   <Setter Property="Template"><Setter.Value><ControlTemplate TargetType="Button">
    <Border x:Name="FooterSurface" Background="{TemplateBinding Background}" BorderBrush="Transparent" BorderThickness="0" CornerRadius="7" Padding="{TemplateBinding Padding}">
     <ContentPresenter HorizontalAlignment="{TemplateBinding HorizontalContentAlignment}" VerticalAlignment="Center"/>
    </Border>
   </ControlTemplate></Setter.Value></Setter>
  </Style>
  <Style x:Key="CompactDotStyle" TargetType="Button">
   <Setter Property="Width" Value="18"/><Setter Property="Height" Value="18"/><Setter Property="Padding" Value="0"/>
   <Setter Property="Background" Value="Transparent"/><Setter Property="BorderThickness" Value="0"/>
   <Setter Property="Cursor" Value="Hand"/>
   <Setter Property="Template"><Setter.Value><ControlTemplate TargetType="Button">
    <Border x:Name="CompactDotSurface" Background="Transparent" BorderBrush="Transparent" BorderThickness="0" CornerRadius="7"><ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/></Border>
   </ControlTemplate></Setter.Value></Setter>
  </Style>
  <Style x:Key="SourceActionStyle" TargetType="Button">
   <Setter Property="Height" Value="28"/><Setter Property="Padding" Value="10,0"/><Setter Property="Background" Value="{DynamicResource SurfaceHover}"/>
   <Setter Property="Foreground" Value="{DynamicResource TextPrimary}"/><Setter Property="BorderThickness" Value="0"/>
   <Setter Property="Template"><Setter.Value><ControlTemplate TargetType="Button">
    <Border x:Name="SourceActionSurface" Background="{TemplateBinding Background}" BorderBrush="Transparent" BorderThickness="0" CornerRadius="7" Padding="{TemplateBinding Padding}"><ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/></Border>
    <ControlTemplate.Triggers><Trigger Property="IsMouseOver" Value="True"><Setter TargetName="SourceActionSurface" Property="Background" Value="{DynamicResource SurfacePressed}"/></Trigger><Trigger Property="IsEnabled" Value="False"><Setter Property="Opacity" Value="0.45"/></Trigger></ControlTemplate.Triggers>
   </ControlTemplate></Setter.Value></Setter>
  </Style>
  <Style x:Key="UpdateActionStyle" TargetType="Button">
   <Setter Property="Height" Value="34"/><Setter Property="Padding" Value="12,0"/><Setter Property="Cursor" Value="Hand"/>
   <Setter Property="Foreground" Value="{DynamicResource TextPrimary}"/><Setter Property="Background" Value="{DynamicResource SurfaceHover}"/>
   <Setter Property="FocusVisualStyle" Value="{StaticResource KeyboardFocusStyle}"/>
   <Setter Property="Template"><Setter.Value><ControlTemplate TargetType="Button">
    <Border x:Name="ActionSurface" Background="{TemplateBinding Background}" CornerRadius="7" Padding="{TemplateBinding Padding}"><ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/></Border>
    <ControlTemplate.Triggers><Trigger Property="IsMouseOver" Value="True"><Setter TargetName="ActionSurface" Property="Opacity" Value="0.85"/></Trigger></ControlTemplate.Triggers>
   </ControlTemplate></Setter.Value></Setter>
  </Style>
  <Style x:Key="JournalComboItemStyle" TargetType="ComboBoxItem">
   <Setter Property="Height" Value="34"/><Setter Property="Padding" Value="10,0"/><Setter Property="Foreground" Value="{DynamicResource TextPrimary}"/>
   <Setter Property="Template"><Setter.Value><ControlTemplate TargetType="ComboBoxItem">
    <Border x:Name="ItemSurface" Background="Transparent" CornerRadius="5" Padding="{TemplateBinding Padding}"><TextBlock Text="{TemplateBinding Content}" TextTrimming="CharacterEllipsis" VerticalAlignment="Center"/></Border>
    <ControlTemplate.Triggers>
     <Trigger Property="IsHighlighted" Value="True"><Setter TargetName="ItemSurface" Property="Background" Value="{DynamicResource SurfaceHover}"/></Trigger>
     <Trigger Property="IsSelected" Value="True"><Setter TargetName="ItemSurface" Property="Background" Value="{DynamicResource SurfacePressed}"/></Trigger>
    </ControlTemplate.Triggers>
   </ControlTemplate></Setter.Value></Setter>
  </Style>
  <Style x:Key="JournalComboStyle" TargetType="ComboBox">
   <Setter Property="Height" Value="28"/><Setter Property="MinWidth" Value="108"/><Setter Property="FontFamily" Value="Segoe UI Variable Text"/><Setter Property="Cursor" Value="Hand"/>
   <Setter Property="FontSize" Value="12"/><Setter Property="Foreground" Value="{DynamicResource TextPrimary}"/><Setter Property="Background" Value="{DynamicResource SurfaceHover}"/>
   <Setter Property="ItemContainerStyle" Value="{StaticResource JournalComboItemStyle}"/><Setter Property="FocusVisualStyle" Value="{StaticResource KeyboardFocusStyle}"/>
   <Setter Property="Template"><Setter.Value><ControlTemplate TargetType="ComboBox">
    <Grid>
     <ToggleButton x:Name="DropDownToggle" Focusable="False" Background="{TemplateBinding Background}" IsChecked="{Binding IsDropDownOpen,Mode=TwoWay,RelativeSource={RelativeSource TemplatedParent}}">
      <ToggleButton.Template><ControlTemplate TargetType="ToggleButton"><Border x:Name="ToggleSurface" Background="{TemplateBinding Background}" CornerRadius="7"/><ControlTemplate.Triggers><Trigger Property="IsMouseOver" Value="True"><Setter TargetName="ToggleSurface" Property="Background" Value="{DynamicResource SurfacePressed}"/></Trigger></ControlTemplate.Triggers></ControlTemplate></ToggleButton.Template>
     </ToggleButton>
     <TextBlock Text="{TemplateBinding SelectionBoxItem}" TextTrimming="CharacterEllipsis" Margin="10,0,28,0" VerticalAlignment="Center" IsHitTestVisible="False"/>
     <Path Data="M 4,7 L 10,13 L 16,7" Stroke="{DynamicResource TextSecondary}" StrokeThickness="1.3" StrokeStartLineCap="Round" StrokeEndLineCap="Round" StrokeLineJoin="Round" Stretch="Uniform" Width="9" Height="6" HorizontalAlignment="Right" Margin="0,0,10,0" IsHitTestVisible="False"/>
     <Popup x:Name="PART_Popup" Placement="Bottom" IsOpen="{TemplateBinding IsDropDownOpen}" AllowsTransparency="True" Focusable="False" PopupAnimation="None">
      <Border Background="{DynamicResource SurfaceRaised}" BorderBrush="{DynamicResource Border}" BorderThickness="1" CornerRadius="7" Padding="4" MinWidth="{Binding ActualWidth,RelativeSource={RelativeSource TemplatedParent}}" MaxWidth="{Binding ActualWidth,RelativeSource={RelativeSource TemplatedParent}}" MaxHeight="248">
       <ScrollViewer CanContentScroll="True" VerticalScrollBarVisibility="Auto" HorizontalScrollBarVisibility="Disabled"><ItemsPresenter/></ScrollViewer>
      </Border>
     </Popup>
    </Grid>
    <ControlTemplate.Triggers><Trigger Property="IsEnabled" Value="False"><Setter Property="Opacity" Value="0.45"/></Trigger></ControlTemplate.Triggers>
   </ControlTemplate></Setter.Value></Setter>
  </Style>
  <Style x:Key="ProviderTabStyle" TargetType="Button">
   <Setter Property="Height" Value="34"/><Setter Property="Padding" Value="13,0"/><Setter Property="Margin" Value="0,0,4,0"/>
   <Setter Property="Background" Value="Transparent"/><Setter Property="Foreground" Value="{DynamicResource TextPrimary}"/><Setter Property="BorderThickness" Value="0"/><Setter Property="FocusVisualStyle" Value="{StaticResource KeyboardFocusStyle}"/>
   <Setter Property="Template"><Setter.Value><ControlTemplate TargetType="Button">
    <ContentPresenter HorizontalAlignment="Stretch" VerticalAlignment="Stretch"/>
   </ControlTemplate></Setter.Value></Setter>
  </Style>
  <Style x:Key="RefreshButtonStyle" TargetType="Button">
   <Setter Property="Padding" Value="14,8"/><Setter Property="Background" Value="#2C2C2C"/>
   <Setter Property="Foreground" Value="#E7E7E7"/><Setter Property="BorderBrush" Value="#454545"/><Setter Property="BorderThickness" Value="1"/>
   <Setter Property="Template"><Setter.Value><ControlTemplate TargetType="Button">
    <Border x:Name="RefreshSurface" Background="{TemplateBinding Background}" BorderBrush="{TemplateBinding BorderBrush}" BorderThickness="{TemplateBinding BorderThickness}" CornerRadius="6" Padding="{TemplateBinding Padding}">
     <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/>
    </Border>
    <ControlTemplate.Triggers>
     <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="RefreshSurface" Property="Background" Value="#363636"/></Trigger>
    </ControlTemplate.Triggers>
   </ControlTemplate></Setter.Value></Setter>
  </Style>
  <Style TargetType="ProgressBar">
   <Setter Property="Height" Value="3"/><Setter Property="Background" Value="{DynamicResource Track}"/><Setter Property="Foreground" Value="{DynamicResource Accent}"/><Setter Property="BorderThickness" Value="0"/>
   <Setter Property="Template"><Setter.Value><ControlTemplate TargetType="ProgressBar">
    <Grid>
     <Border x:Name="PART_Track" Height="3" VerticalAlignment="Center" Background="{TemplateBinding Background}" CornerRadius="1.5"/>
     <Grid x:Name="PART_Indicator" HorizontalAlignment="Left">
      <Border Height="3" VerticalAlignment="Center" Background="{TemplateBinding Foreground}" CornerRadius="1.5"/>
     </Grid>
    </Grid>
   </ControlTemplate></Setter.Value></Setter>
  </Style>
  <Style x:Key="ScrollRepeat" TargetType="RepeatButton">
   <Setter Property="Focusable" Value="False"/>
   <Setter Property="Template"><Setter.Value><ControlTemplate TargetType="RepeatButton"><Border Background="Transparent"/></ControlTemplate></Setter.Value></Setter>
  </Style>
  <Style x:Key="ScrollThumb" TargetType="Thumb">
   <Setter Property="MinHeight" Value="32"/>
   <Setter Property="Template"><Setter.Value><ControlTemplate TargetType="Thumb">
    <Border x:Name="ThumbSurface" Width="5" Margin="0,2" CornerRadius="2.5" Background="{DynamicResource ScrollThumbBrush}"/>
    <ControlTemplate.Triggers><Trigger Property="IsMouseOver" Value="True"><Setter TargetName="ThumbSurface" Property="Background" Value="{DynamicResource ScrollThumbHoverBrush}"/></Trigger></ControlTemplate.Triggers>
   </ControlTemplate></Setter.Value></Setter>
  </Style>
  <Style TargetType="ScrollBar">
   <Setter Property="Width" Value="7"/><Setter Property="Margin" Value="2,0,0,0"/><Setter Property="Background" Value="Transparent"/>
   <Setter Property="Template"><Setter.Value><ControlTemplate TargetType="ScrollBar">
    <Grid Background="Transparent">
     <Track x:Name="PART_Track" IsDirectionReversed="True">
      <Track.DecreaseRepeatButton><RepeatButton Style="{StaticResource ScrollRepeat}" Command="{x:Static ScrollBar.PageUpCommand}"/></Track.DecreaseRepeatButton>
      <Track.Thumb><Thumb Style="{StaticResource ScrollThumb}"/></Track.Thumb>
      <Track.IncreaseRepeatButton><RepeatButton Style="{StaticResource ScrollRepeat}" Command="{x:Static ScrollBar.PageDownCommand}"/></Track.IncreaseRepeatButton>
     </Track>
    </Grid>
   </ControlTemplate></Setter.Value></Setter>
  </Style>
 </Window.Resources>

 <Grid Background="Transparent">
  <Border x:Name="WindowFrame" Margin="28" Background="{DynamicResource Surface}" BorderThickness="0" SnapsToDevicePixels="True">
   <Border.Effect><DropShadowEffect BlurRadius="26" ShadowDepth="8" Direction="270" Opacity="0.48" Color="#000000"/></Border.Effect>
   <Grid>
   <Grid x:Name="ExpandedView">
    <Grid.RowDefinitions><RowDefinition Height="62"/><RowDefinition Height="Auto"/><RowDefinition Height="*"/><RowDefinition Height="54"/></Grid.RowDefinitions>

    <Grid Grid.Row="0" Margin="18,0,12,0">
     <Grid.ColumnDefinitions><ColumnDefinition Width="*"/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
     <StackPanel Orientation="Horizontal" VerticalAlignment="Center">
      <Image x:Name="ExpandedTitleIcon" Width="16" Height="16" Margin="0,0,16,0" VerticalAlignment="Center" Stretch="Uniform" Visibility="Collapsed" IsHitTestVisible="False" Focusable="False"/>
      <StackPanel VerticalAlignment="Center">
       <TextBlock Text="AI task monitor" FontFamily="Segoe UI Variable Display Semibold" FontSize="14" Foreground="{DynamicResource TextPrimary}"/>
      </StackPanel>
     </StackPanel>
     <StackPanel Grid.Column="1" Orientation="Horizontal" VerticalAlignment="Center">
      <Button x:Name="PinButton" Style="{StaticResource TitleButton}" Visibility="Collapsed" AutomationProperties.Name="Окно всегда поверх других окон">
       <Path x:Name="PinIcon" Data="M 7,3 L 13,3 L 12,8 L 15,11 L 15,12 L 10.7,12 L 10,17 L 9.3,12 L 5,12 L 5,11 L 8,8 Z" Fill="{DynamicResource TextSecondary}" Stretch="Uniform" Width="15" Height="15"/>
      </Button>
      <Button x:Name="TaskbarMinimizeButton" Style="{StaticResource TitleButton}" AutomationProperties.Name="Свернуть в панель задач">
       <Path Data="M 4,10 L 16,10" Stroke="{DynamicResource TextSecondary}" StrokeThickness="1.3" StrokeStartLineCap="Round" StrokeEndLineCap="Round" Stretch="Uniform" Width="13" Height="13"/>
      </Button>
      <Button x:Name="MinimizeButton" Style="{StaticResource TitleButton}" AutomationProperties.Name="Компактный режим">
       <Path Data="M 4,7 L 10,13 L 16,7" Stroke="{DynamicResource TextSecondary}" StrokeThickness="1.3" StrokeStartLineCap="Round" StrokeEndLineCap="Round" StrokeLineJoin="Round" Stretch="Uniform" Width="13" Height="13"/>
      </Button>
      <Button x:Name="CloseButton" Style="{StaticResource TitleButton}" AutomationProperties.Name="Закрыть">
       <Path Data="M 4,4 L 16,16 M 16,4 L 4,16" Stroke="{DynamicResource TextSecondary}" StrokeThickness="1.3" Stretch="Uniform" Width="13" Height="13"/>
      </Button>
     </StackPanel>
    </Grid>

     <Border Grid.Row="1">
     <Grid Margin="20,18,20,0">
      <StackPanel x:Name="TaskHeaderStack">
       <TextBlock Text="Ход выполнения" FontFamily="Segoe UI Variable Display Semibold" FontSize="22" Foreground="{DynamicResource TextPrimary}"/>
       <Grid x:Name="ProviderTabsHost" Visibility="Collapsed" Margin="0,16,0,0" HorizontalAlignment="Stretch" MaxWidth="{Binding ActualWidth, ElementName=TaskHeaderStack}">
        <Path x:Name="ProviderTabsShape" Fill="{DynamicResource Track}" Opacity="0.36"/>
        <Border Padding="4"><ScrollViewer x:Name="ProviderTabsScroll" HorizontalScrollBarVisibility="Hidden" VerticalScrollBarVisibility="Disabled" CanContentScroll="False" PanningMode="HorizontalOnly" Focusable="False"><StackPanel x:Name="ProviderTabsPanel" Orientation="Horizontal"/></ScrollViewer></Border>
       </Grid>
      </StackPanel>
     </Grid>
    </Border>

    <Grid Grid.Row="2">
     <ScrollViewer x:Name="TasksScroll" Margin="20,16,20,18" VerticalScrollBarVisibility="Hidden" HorizontalScrollBarVisibility="Disabled">
      <StackPanel x:Name="TasksPanel"/>
     </ScrollViewer>
     <ScrollBar x:Name="TasksScrollBar" Orientation="Vertical" HorizontalAlignment="Right" Margin="0,16,2,18" Visibility="Hidden"/>
    </Grid>
    <Border Grid.Row="3" BorderBrush="{DynamicResource Divider}" BorderThickness="0,1,0,0" Padding="10,7,10,7">
     <Button x:Name="SettingsFooterButton" Style="{StaticResource FooterNavStyle}" HorizontalAlignment="Left" AutomationProperties.Name="Открыть настройки">
      <StackPanel Orientation="Horizontal">
       <Grid Width="16" Height="16" VerticalAlignment="Center">
        <Path Data="M 5.50,3.67 L 6.37,3.27 L 6.40,1.60 L 9.60,1.60 L 9.63,3.27 L 10.50,3.67 L 11.28,4.23 L 12.75,3.42 L 14.34,6.18 L 12.91,7.05 L 13,8 L 12.91,8.95 L 14.34,9.82 L 12.75,12.58 L 11.28,11.77 L 10.50,12.33 L 9.63,12.73 L 9.60,14.40 L 6.40,14.40 L 6.37,12.73 L 5.50,12.33 L 4.72,11.77 L 3.25,12.58 L 1.66,9.82 L 3.09,8.95 L 3,8 L 3.09,7.05 L 1.66,6.18 L 3.25,3.42 L 4.72,4.23 Z" Stroke="{DynamicResource TextSecondary}" StrokeThickness="1.15" StrokeLineJoin="Round" Fill="Transparent"/>
        <Ellipse Width="5" Height="5" HorizontalAlignment="Center" VerticalAlignment="Center" SnapsToDevicePixels="False" UseLayoutRounding="False" Stroke="{DynamicResource TextSecondary}" StrokeThickness="1.15" Fill="Transparent"/>
       </Grid>
       <TextBlock Text="Настройки" Margin="10,0,0,0" VerticalAlignment="Center" FontSize="13" FontWeight="SemiBold" Foreground="{DynamicResource TextPrimary}"/>
      </StackPanel>
     </Button>
    </Border>
   </Grid>

   <Grid x:Name="CompactView" Visibility="Collapsed">
    <Grid.RowDefinitions><RowDefinition Height="50"/><RowDefinition Height="*"/></Grid.RowDefinitions>
    <Grid Grid.Row="0" Margin="16,0,8,0">
     <Grid.ColumnDefinitions><ColumnDefinition Width="*"/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
     <StackPanel Orientation="Horizontal" VerticalAlignment="Center">
      <Image x:Name="CompactTitleIcon" Width="16" Height="16" Margin="0,0,16,0" VerticalAlignment="Center" Stretch="Uniform" Visibility="Collapsed" IsHitTestVisible="False" Focusable="False"/>
      <TextBlock Text="AI task monitor" FontFamily="Segoe UI Variable Display Semibold" FontSize="14" Foreground="{DynamicResource TextPrimary}"/>
     </StackPanel>
     <StackPanel Grid.Column="1" Orientation="Horizontal" VerticalAlignment="Center">
      <Button x:Name="CompactTaskbarMinimizeButton" Style="{StaticResource TitleButton}" AutomationProperties.Name="Свернуть в панель задач">
       <Path Data="M 4,10 L 16,10" Stroke="{DynamicResource TextSecondary}" StrokeThickness="1.3" StrokeStartLineCap="Round" StrokeEndLineCap="Round" Stretch="Uniform" Width="13" Height="13"/>
      </Button>
      <Button x:Name="ExpandButton" Style="{StaticResource TitleButton}" AutomationProperties.Name="Развернуть">
       <Path Data="M 4,13 L 10,7 L 16,13" Stroke="{DynamicResource TextSecondary}" StrokeThickness="1.3" StrokeStartLineCap="Round" StrokeEndLineCap="Round" StrokeLineJoin="Round" Stretch="Uniform" Width="13" Height="13"/>
      </Button>
      <Button x:Name="CompactCloseButton" Style="{StaticResource TitleButton}" AutomationProperties.Name="Закрыть">
       <Path Data="M 4,4 L 16,16 M 16,4 L 4,16" Stroke="{DynamicResource TextSecondary}" StrokeThickness="1.3" Stretch="Uniform" Width="13" Height="13"/>
      </Button>
     </StackPanel>
    </Grid>
     <Grid Grid.Row="1" Margin="16,10,16,12">
      <Grid.RowDefinitions><RowDefinition Height="*"/><RowDefinition Height="19"/></Grid.RowDefinitions>
      <ScrollViewer x:Name="CompactContentScroll" Grid.Row="0" VerticalScrollBarVisibility="Auto" HorizontalScrollBarVisibility="Disabled" VerticalContentAlignment="Stretch" Focusable="False">
       <StackPanel x:Name="CompactTasksPanel" VerticalAlignment="Bottom"/>
      </ScrollViewer>
      <Grid Grid.Row="1">
       <Grid.ColumnDefinitions><ColumnDefinition Width="*"/><ColumnDefinition Width="Auto"/><ColumnDefinition Width="*"/></Grid.ColumnDefinitions>
       <TextBlock x:Name="CompactMoreText" Visibility="Collapsed" HorizontalAlignment="Left" VerticalAlignment="Center" TextTrimming="CharacterEllipsis" FontFamily="Segoe UI Variable Text" FontSize="11.5" Foreground="{DynamicResource TextMuted}"/>
       <StackPanel x:Name="CompactDotsPanel" Grid.Column="1" Orientation="Horizontal" HorizontalAlignment="Center" Margin="0,1,0,0"/>
      </Grid>
     </Grid>
   </Grid>

   <Grid x:Name="SettingsView" Visibility="Collapsed">
    <Grid.RowDefinitions><RowDefinition Height="62"/><RowDefinition Height="*"/></Grid.RowDefinitions>
    <Grid Grid.Row="0" Margin="12,0,12,0">
     <Grid.ColumnDefinitions><ColumnDefinition Width="*"/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
     <Button x:Name="SettingsBackButton" Width="28" Height="28" HorizontalAlignment="Left" VerticalAlignment="Center" Style="{StaticResource TitleButton}" AutomationProperties.Name="Назад к задачам">
      <TextBlock Text="&#xE72B;" FontFamily="Segoe Fluent Icons" FontSize="13" Foreground="{DynamicResource TextSecondary}" HorizontalAlignment="Center" VerticalAlignment="Center"/>
     </Button>
     <StackPanel Grid.Column="1" Orientation="Horizontal" VerticalAlignment="Center">
      <Button x:Name="SettingsTaskbarMinimizeButton" Style="{StaticResource TitleButton}" AutomationProperties.Name="Свернуть в панель задач">
       <Path Data="M 4,10 L 16,10" Stroke="{DynamicResource TextSecondary}" StrokeThickness="1.3" StrokeStartLineCap="Round" StrokeEndLineCap="Round" Stretch="Uniform" Width="13" Height="13"/>
      </Button>
      <Button x:Name="SettingsCloseButton" Style="{StaticResource TitleButton}" AutomationProperties.Name="Закрыть">
       <Path Data="M 4,4 L 16,16 M 16,4 L 4,16" Stroke="{DynamicResource TextSecondary}" StrokeThickness="1.3" Stretch="Uniform" Width="13" Height="13"/>
      </Button>
     </StackPanel>
    </Grid>

    <Grid Grid.Row="1">
     <ScrollViewer x:Name="SettingsScroll" Margin="20,10,28,20" VerticalScrollBarVisibility="Hidden" HorizontalScrollBarVisibility="Disabled">
      <StackPanel>
      <TextBlock x:Name="SettingsHeading" Text="Настройки" FontFamily="Segoe UI Variable Display Semibold" FontSize="22" Foreground="{DynamicResource TextPrimary}"/>
      <TextBlock Text="Внешний вид" Margin="0,26,0,0" FontFamily="Segoe UI Variable Display Semibold" FontSize="19" Foreground="{DynamicResource TextPrimary}"/>
      <Border Margin="0,12,0,0" Padding="6" Background="{DynamicResource SurfaceRaised}" BorderBrush="{DynamicResource Border}" BorderThickness="1" CornerRadius="10">
       <StackPanel>
        <Button x:Name="SystemThemeButton" Style="{StaticResource SettingsOptionStyle}" Content="Системная"/>
        <Button x:Name="DarkThemeButton" Style="{StaticResource SettingsOptionStyle}" Content="Тёмная"/>
        <Button x:Name="LightThemeButton" Style="{StaticResource SettingsOptionStyle}" Content="Светлая"/>
       </StackPanel>
      </Border>

      <TextBlock x:Name="LanguageHeading" Text="Язык" Margin="0,26,0,0" FontFamily="Segoe UI Variable Display Semibold" FontSize="19" Foreground="{DynamicResource TextPrimary}"/>
      <Border Margin="0,12,0,0" Padding="6" Background="{DynamicResource SurfaceRaised}" BorderBrush="{DynamicResource Border}" BorderThickness="1" CornerRadius="10">
       <StackPanel>
        <Button x:Name="SystemLanguageButton" Style="{StaticResource SettingsOptionStyle}" Content="Системный"/>
        <Button x:Name="RussianLanguageButton" Style="{StaticResource SettingsOptionStyle}" Content="Русский"/>
        <Button x:Name="EnglishLanguageButton" Style="{StaticResource SettingsOptionStyle}" Content="English"/>
       </StackPanel>
      </Border>
      <TextBlock x:Name="LanguageSettingsError" Visibility="Collapsed" Margin="0,6,0,0" Text="Не удалось сохранить язык" FontSize="12" Foreground="{DynamicResource TextSecondary}"/>

      <TextBlock Text="Источники" Margin="0,26,0,0" FontFamily="Segoe UI Variable Display Semibold" FontSize="19" Foreground="{DynamicResource TextPrimary}"/>
      <Border Margin="0,12,0,0" Padding="16,6" Background="{DynamicResource SurfaceRaised}" BorderBrush="{DynamicResource Border}" BorderThickness="1" CornerRadius="10">
       <StackPanel>
        <Grid Height="46">
         <Grid.ColumnDefinitions><ColumnDefinition Width="*"/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
         <TextBlock Text="Codex" VerticalAlignment="Center" FontSize="13" Foreground="{DynamicResource TextPrimary}"/>
         <TextBlock x:Name="CodexSourceStatus" Grid.Column="1" VerticalAlignment="Center" FontSize="12" Foreground="{DynamicResource TextSecondary}"/>
        </Grid>
        <Border Height="1" Background="{DynamicResource Divider}"/>
        <Grid Height="50">
         <Grid.ColumnDefinitions><ColumnDefinition Width="*"/><ColumnDefinition Width="Auto"/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
         <TextBlock Text="Codex Cloud" VerticalAlignment="Center" FontSize="13" Foreground="{DynamicResource TextPrimary}"/>
         <TextBlock x:Name="CodexCloudSourceStatus" Grid.Column="1" Margin="0,0,8,0" VerticalAlignment="Center" FontSize="12" Foreground="{DynamicResource TextSecondary}"/>
         <Button x:Name="CodexCloudSourceAction" Grid.Column="2" Style="{StaticResource SourceActionStyle}"/>
        </Grid>
        <TextBlock Margin="0,0,0,12" Text="Использует установленный Codex, его вход в аккаунт и интернет. Статус облачных задач может быть неподтверждённым." TextWrapping="Wrap" FontSize="11.5" LineHeight="16" Foreground="{DynamicResource TextMuted}"/>
        <TextBlock x:Name="CodexCloudSourceError" Visibility="Collapsed" Margin="0,0,0,12" TextWrapping="Wrap" FontSize="11.5" LineHeight="16" Foreground="{DynamicResource TextMuted}"/>
        <Border Height="1" Background="{DynamicResource Divider}"/>
        <Grid Height="50">
         <Grid.ColumnDefinitions><ColumnDefinition Width="*"/><ColumnDefinition Width="Auto"/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
         <TextBlock Text="Claude Code" VerticalAlignment="Center" FontSize="13" Foreground="{DynamicResource TextPrimary}"/>
         <TextBlock x:Name="ClaudeSourceStatus" Grid.Column="1" Margin="0,0,8,0" VerticalAlignment="Center" FontSize="12" Foreground="{DynamicResource TextSecondary}"/>
         <Button x:Name="ClaudeSourceAction" Grid.Column="2" Style="{StaticResource SourceActionStyle}"/>
        </Grid>
        <TextBlock Margin="0,0,0,12" Text="Перед подключением обновите все используемые копии Claude Code, в том числе в Claude Desktop, до версии 2.1.101 или новее. Перед подключением или отключением закройте Claude Code, Claude Desktop и другие программы, которые могут изменять настройки Claude Code, включая их фоновые процессы. Приложение не проверяет версии и закрытие программ автоматически. Приложение добавит локальные hooks в настройки Claude Code. Права администратора, токены и вход в аккаунт не нужны. После подключения перезапустите Claude Desktop или Claude Code. Пока отслеживаются только локальные сессии." TextWrapping="Wrap" FontSize="11.5" LineHeight="16" Foreground="{DynamicResource TextMuted}"/>
        <Border Height="1" Background="{DynamicResource Divider}"/>
        <Grid Height="50">
         <Grid.ColumnDefinitions><ColumnDefinition Width="*"/><ColumnDefinition Width="Auto"/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
         <TextBlock Text="OpenCode" VerticalAlignment="Center" FontSize="13" Foreground="{DynamicResource TextPrimary}"/>
         <TextBlock x:Name="OpenCodeSourceStatus" Grid.Column="1" Margin="0,0,8,0" VerticalAlignment="Center" FontSize="12" Foreground="{DynamicResource TextSecondary}"/>
         <Button x:Name="OpenCodeSourceAction" Grid.Column="2" Style="{StaticResource SourceActionStyle}"/>
        </Grid>
        <TextBlock Margin="0,0,0,12" Text="Приложение добавит локальный плагин OpenCode. Поддерживаются совместимые версии 1 начиная с 1.18.29 и версия 2. После подключения перезапустите OpenCode." TextWrapping="Wrap" FontSize="11.5" LineHeight="16" Foreground="{DynamicResource TextMuted}"/>
        <Border Height="1" Background="{DynamicResource Divider}"/>
        <Grid Height="50">
         <Grid.ColumnDefinitions><ColumnDefinition Width="*"/><ColumnDefinition Width="Auto"/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
         <TextBlock Text="Kimi Code" VerticalAlignment="Center" FontSize="13" Foreground="{DynamicResource TextPrimary}"/>
         <TextBlock x:Name="KimiSourceStatus" Grid.Column="1" Margin="0,0,8,0" VerticalAlignment="Center" FontSize="12" Foreground="{DynamicResource TextSecondary}"/>
         <Button x:Name="KimiSourceAction" Grid.Column="2" Style="{StaticResource SourceActionStyle}"/>
        </Grid>
        <TextBlock x:Name="KimiSourceError" Visibility="Collapsed" Margin="0,0,0,6" TextWrapping="Wrap" FontSize="11.5" LineHeight="16" Foreground="{DynamicResource TextSecondary}"/>
        <TextBlock Margin="0,0,0,12" Text="Для локальных задач Kimi Code CLI 2.5.0, установленного через npm: скопируйте путь, откройте в Kimi меню /plugins и установите плагин через Custom. Затем выполните /reload или откройте новую сессию. Статус задач не подтверждён; завершённые задачи могут оставаться в списке. Отключение выполняется в меню Kimi." TextWrapping="Wrap" FontSize="11.5" LineHeight="16" Foreground="{DynamicResource TextMuted}"/>
        <Border Height="1" Background="{DynamicResource Divider}"/>
        <Grid Height="50">
         <Grid.ColumnDefinitions><ColumnDefinition Width="*"/><ColumnDefinition Width="Auto"/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
         <TextBlock Text="DeepSeek Harness" VerticalAlignment="Center" FontSize="13" Foreground="{DynamicResource TextPrimary}"/>
         <TextBlock x:Name="DeepSeekSourceStatus" Grid.Column="1" Margin="0,0,8,0" VerticalAlignment="Center" FontSize="12" Foreground="{DynamicResource TextSecondary}"/>
         <Button x:Name="DeepSeekSourceAction" Grid.Column="2" Style="{StaticResource SourceActionStyle}"/>
        </Grid>
        <Grid Height="46">
         <Grid.ColumnDefinitions><ColumnDefinition Width="Auto"/><ColumnDefinition Width="*"/></Grid.ColumnDefinitions>
         <TextBlock Text="Профиль" VerticalAlignment="Center" FontSize="13" Foreground="{DynamicResource TextPrimary}"/>
         <ComboBox x:Name="DeepSeekProfileCombo" Grid.Column="1" Margin="16,0,0,0" HorizontalAlignment="Stretch" VerticalAlignment="Center" Style="{StaticResource JournalComboStyle}" AutomationProperties.Name="Профиль DeepSeek Harness"/>
        </Grid>
        <TextBlock x:Name="DeepSeekSourceError" Visibility="Collapsed" Margin="0,0,0,6" TextWrapping="Wrap" FontSize="11.5" LineHeight="16" Foreground="{DynamicResource TextSecondary}"/>
        <TextBlock Margin="0,0,0,12" Text="Подключение проверено с DeepSeek Harness 0.2.1-rc.5 и pnpm 11.25.0. Приложение добавит локальный плагин в выбранный профиль. После подключения перезапустите DeepSeek Harness." TextWrapping="Wrap" FontSize="11.5" LineHeight="16" Foreground="{DynamicResource TextMuted}"/>
        <Border Height="1" Background="{DynamicResource Divider}"/>
        <Grid Height="50">
         <Grid.ColumnDefinitions><ColumnDefinition Width="*"/><ColumnDefinition Width="Auto"/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
         <TextBlock Text="Hermes Agent" VerticalAlignment="Center" FontSize="13" Foreground="{DynamicResource TextPrimary}"/>
         <TextBlock x:Name="HermesSourceStatus" Grid.Column="1" Margin="0,0,8,0" VerticalAlignment="Center" FontSize="12" Foreground="{DynamicResource TextSecondary}"/>
         <Button x:Name="HermesSourceAction" Grid.Column="2" Style="{StaticResource SourceActionStyle}"/>
        </Grid>
        <Grid Height="46">
         <Grid.ColumnDefinitions><ColumnDefinition Width="Auto"/><ColumnDefinition Width="*"/></Grid.ColumnDefinitions>
         <TextBlock Text="Профиль" VerticalAlignment="Center" FontSize="13" Foreground="{DynamicResource TextPrimary}"/>
         <ComboBox x:Name="HermesProfileCombo" Grid.Column="1" Margin="16,0,0,0" HorizontalAlignment="Stretch" VerticalAlignment="Center" Style="{StaticResource JournalComboStyle}" AutomationProperties.Name="Профиль Hermes"/>
        </Grid>
        <TextBlock x:Name="HermesSourceError" Visibility="Collapsed" Margin="0,0,0,6" TextWrapping="Wrap" FontSize="11.5" LineHeight="16" Foreground="{DynamicResource TextSecondary}"/>
        <TextBlock x:Name="HermesSourceDescription" Margin="0,0,0,6" Text="Выберите профиль и нажмите «Подготовить». Полностью закройте Hermes и фоновые службы. Выполните команду включения в PowerShell. После запуска или переподключения монитора дождитесь статуса «Включён локально» у выбранного профиля, затем запустите или перезапустите Hermes. Прежние задачи не показываются. Для отключения снова закройте Hermes и фоновые службы и выполните команду отключения в PowerShell. Перед запуском менеджера команда локально проверяет файлы .env, которые могут содержать ключи; сама проверка не сохраняет, не выводит и не передаёт их. Проверено с исходной установкой Hermes Agent v0.22.7." TextWrapping="Wrap" FontSize="11.5" LineHeight="16" Foreground="{DynamicResource TextMuted}"/>
        <StackPanel x:Name="HermesSourceCommands" Visibility="Collapsed" Margin="0,0,0,12">
         <Grid>
          <Grid.ColumnDefinitions><ColumnDefinition Width="Auto"/><ColumnDefinition Width="*"/></Grid.ColumnDefinitions>
          <TextBlock xml:space="preserve" Text="Включение: " FontSize="11.5" LineHeight="16" Foreground="{DynamicResource TextMuted}"/>
          <RichTextBox x:Name="HermesEnableCommand" Grid.Column="1" Margin="-5,0,0,0" Padding="0" BorderThickness="0" Background="Transparent" CaretBrush="{DynamicResource TextPrimary}" IsReadOnly="True" IsReadOnlyCaretVisible="True" AcceptsTab="False" ScrollViewer.VerticalScrollBarVisibility="Disabled" ScrollViewer.HorizontalScrollBarVisibility="Disabled" FocusVisualStyle="{StaticResource KeyboardFocusStyle}" AutomationProperties.Name="Команда включения Hermes">
           <FlowDocument PagePadding="0" FontSize="11.5" Foreground="{DynamicResource TextPrimary}"><Paragraph Margin="0" LineHeight="16"><Run x:Name="HermesEnableRun"/></Paragraph></FlowDocument>
          </RichTextBox>
         </Grid>
         <Grid>
          <Grid.ColumnDefinitions><ColumnDefinition Width="Auto"/><ColumnDefinition Width="*"/></Grid.ColumnDefinitions>
          <TextBlock xml:space="preserve" Text="Отключение: " FontSize="11.5" LineHeight="16" Foreground="{DynamicResource TextMuted}"/>
          <RichTextBox x:Name="HermesDisableCommand" Grid.Column="1" Margin="-5,0,0,0" Padding="0" BorderThickness="0" Background="Transparent" CaretBrush="{DynamicResource TextPrimary}" IsReadOnly="True" IsReadOnlyCaretVisible="True" AcceptsTab="False" ScrollViewer.VerticalScrollBarVisibility="Disabled" ScrollViewer.HorizontalScrollBarVisibility="Disabled" FocusVisualStyle="{StaticResource KeyboardFocusStyle}" AutomationProperties.Name="Команда отключения Hermes">
           <FlowDocument PagePadding="0" FontSize="11.5" Foreground="{DynamicResource TextPrimary}"><Paragraph Margin="0" LineHeight="16"><Run x:Name="HermesDisableRun"/></Paragraph></FlowDocument>
          </RichTextBox>
         </Grid>
        </StackPanel>
       </StackPanel>
      </Border>
      <TextBlock Text="Журнал" Margin="0,26,0,0" FontFamily="Segoe UI Variable Display Semibold" FontSize="19" Foreground="{DynamicResource TextPrimary}"/>
      <Border x:Name="JournalSettingsSection" Margin="0,12,0,0" Padding="16,6" Background="{DynamicResource SurfaceRaised}" BorderBrush="{DynamicResource Border}" BorderThickness="1" CornerRadius="10">
       <StackPanel>
        <Grid Height="46">
         <Grid.ColumnDefinitions><ColumnDefinition Width="*"/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
         <TextBlock Text="Срок хранения" VerticalAlignment="Center" FontSize="13" Foreground="{DynamicResource TextPrimary}"/>
         <ComboBox x:Name="JournalDaysCombo" Grid.Column="1" VerticalAlignment="Center" Style="{StaticResource JournalComboStyle}" AutomationProperties.Name="Срок хранения журнала"/>
        </Grid>
        <Border Height="1" Background="{DynamicResource Divider}"/>
        <Grid Height="46">
         <Grid.ColumnDefinitions><ColumnDefinition Width="*"/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
         <TextBlock Text="Максимальный размер" VerticalAlignment="Center" FontSize="13" Foreground="{DynamicResource TextPrimary}"/>
         <ComboBox x:Name="JournalSizeCombo" Grid.Column="1" VerticalAlignment="Center" Style="{StaticResource JournalComboStyle}" AutomationProperties.Name="Максимальный размер журнала"/>
        </Grid>
        <Border Height="1" Background="{DynamicResource Divider}"/>
        <StackPanel Orientation="Horizontal" Margin="0,10,0,6">
         <Button x:Name="JournalOpenButton" Content="Открыть журнал" Style="{StaticResource SourceActionStyle}"/>
         <Button x:Name="JournalClearButton" Content="Очистить" Style="{StaticResource SourceActionStyle}" Margin="8,0,0,0"/>
        </StackPanel>
        <TextBlock x:Name="JournalSettingsError" Visibility="Collapsed" Margin="0,4,0,8" TextWrapping="Wrap" FontSize="12" Foreground="{DynamicResource TextSecondary}"/>
        <StackPanel x:Name="JournalClearConfirmation" Visibility="Collapsed" Margin="0,6,0,8">
         <TextBlock Text="Удалить все события журнала? История Codex и Claude Code не изменится." TextWrapping="Wrap" FontSize="12" Foreground="{DynamicResource TextSecondary}"/>
         <StackPanel Orientation="Horizontal" Margin="0,10,0,0">
          <Button x:Name="JournalConfirmClearButton" Content="Удалить" Style="{StaticResource SourceActionStyle}"/>
          <Button x:Name="JournalCancelClearButton" Content="Отмена" Style="{StaticResource SourceActionStyle}" Margin="8,0,0,0"/>
         </StackPanel>
        </StackPanel>
       </StackPanel>
      </Border>
      <TextBlock Text="Хранение Claude Code" Margin="0,26,0,0" FontFamily="Segoe UI Variable Display Semibold" FontSize="19" Foreground="{DynamicResource TextPrimary}"/>
      <Border x:Name="ClaudeRetentionSection" Margin="0,12,0,0" Padding="16,6" Background="{DynamicResource SurfaceRaised}" BorderBrush="{DynamicResource Border}" BorderThickness="1" CornerRadius="10">
       <StackPanel>
        <Grid Height="46">
         <Grid.ColumnDefinitions><ColumnDefinition Width="*"/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
         <TextBlock Text="Срок хранения событий" VerticalAlignment="Center" FontSize="13" Foreground="{DynamicResource TextPrimary}"/>
         <ComboBox x:Name="ClaudeRetentionDaysCombo" Grid.Column="1" VerticalAlignment="Center" Style="{StaticResource JournalComboStyle}" AutomationProperties.Name="Срок хранения событий"/>
        </Grid>
        <Border Height="1" Background="{DynamicResource Divider}"/>
        <Grid Height="46">
         <Grid.ColumnDefinitions><ColumnDefinition Width="*"/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
         <TextBlock Text="Максимальный размер событий" VerticalAlignment="Center" FontSize="13" Foreground="{DynamicResource TextPrimary}"/>
         <ComboBox x:Name="ClaudeRetentionSizeCombo" Grid.Column="1" VerticalAlignment="Center" Style="{StaticResource JournalComboStyle}" AutomationProperties.Name="Максимальный размер событий"/>
        </Grid>
        <TextBlock Margin="0,0,0,8" Text="События очищаются автоматически. Резервные копии настроек хранятся 30 дней; последняя сохраняется." TextWrapping="Wrap" FontSize="11.5" LineHeight="16" Foreground="{DynamicResource TextMuted}"/>
        <TextBlock x:Name="ClaudeRetentionError" Visibility="Collapsed" Margin="0,4,0,8" TextWrapping="Wrap" FontSize="12" Foreground="{DynamicResource TextSecondary}"/>
       </StackPanel>
      </Border>
      <TextBlock Text="Возможный цикл" Margin="0,26,0,0" FontFamily="Segoe UI Variable Display Semibold" FontSize="19" Foreground="{DynamicResource TextPrimary}"/>
      <Border x:Name="LoopSettingsSection" Margin="0,12,0,0" Padding="16,6" Background="{DynamicResource SurfaceRaised}" BorderBrush="{DynamicResource Border}" BorderThickness="1" CornerRadius="10">
       <StackPanel>
        <Grid Height="46">
         <Grid.ColumnDefinitions><ColumnDefinition Width="*"/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
         <TextBlock Text="Количество ошибок" VerticalAlignment="Center" FontSize="13" Foreground="{DynamicResource TextPrimary}"/>
         <ComboBox x:Name="LoopThresholdCombo" Grid.Column="1" VerticalAlignment="Center" Style="{StaticResource JournalComboStyle}" AutomationProperties.Name="Количество повторных ошибок для предупреждения"/>
        </Grid>
        <Border Height="1" Background="{DynamicResource Divider}"/>
        <Grid Height="46">
         <Grid.ColumnDefinitions><ColumnDefinition Width="*"/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
         <TextBlock Text="Интервал" VerticalAlignment="Center" FontSize="13" Foreground="{DynamicResource TextPrimary}"/>
         <ComboBox x:Name="LoopWindowCombo" Grid.Column="1" VerticalAlignment="Center" Style="{StaticResource JournalComboStyle}" AutomationProperties.Name="Интервал для повторных ошибок"/>
        </Grid>
        <TextBlock Margin="0,0,0,8" Text="Предупреждение не останавливает задачу." TextWrapping="Wrap" FontSize="11.5" LineHeight="16" Foreground="{DynamicResource TextMuted}"/>
        <TextBlock x:Name="LoopSettingsError" Visibility="Collapsed" Margin="0,4,0,8" TextWrapping="Wrap" FontSize="12" Foreground="{DynamicResource TextSecondary}"/>
       </StackPanel>
      </Border>
      <Button x:Name="AboutSettingsButton" Content="О приложении" Margin="-10,22,0,0" HorizontalAlignment="Left" Style="{StaticResource FooterNavStyle}" FontSize="13" AutomationProperties.Name="О приложении"/>
      <TextBlock Text="Отзывы и предложения" Margin="0,26,0,0" FontFamily="Segoe UI Variable Display Semibold" FontSize="19" Foreground="{DynamicResource TextPrimary}"/>
      <Grid Margin="0,8,0,0">
       <Grid.ColumnDefinitions><ColumnDefinition Width="Auto"/><ColumnDefinition Width="Auto"/><ColumnDefinition Width="*"/></Grid.ColumnDefinitions>
       <RichTextBox x:Name="FeedbackEmailBox" Margin="-5,0,0,0" Padding="0" HorizontalAlignment="Left" VerticalAlignment="Center" BorderThickness="0" Background="Transparent" IsReadOnly="True" IsDocumentEnabled="True" ScrollViewer.VerticalScrollBarVisibility="Disabled" ScrollViewer.HorizontalScrollBarVisibility="Disabled" AutomationProperties.Name="Адрес для отзывов и предложений">
        <FlowDocument PagePadding="0" FontFamily="Segoe UI Variable Text" FontSize="13">
         <Paragraph Margin="0"><Hyperlink x:Name="FeedbackEmailLink" Foreground="{DynamicResource Accent}">truea.k.a.ru@gmail.com</Hyperlink></Paragraph>
        </FlowDocument>
       </RichTextBox>
       <Button x:Name="FeedbackCopyButton" Grid.Column="1" Width="28" Height="28" Margin="-5.5,0,0,0" VerticalAlignment="Center" Cursor="Hand" Style="{StaticResource TitleButton}" FocusVisualStyle="{StaticResource KeyboardFocusStyle}" AutomationProperties.Name="Скопировать адрес">
        <TextBlock x:Name="FeedbackCopyGlyph" Text="&#xE8C8;" Width="28" FontFamily="Segoe Fluent Icons" FontSize="13" Foreground="{DynamicResource TextSecondary}" TextAlignment="Center" HorizontalAlignment="Center" VerticalAlignment="Center"/>
       </Button>
      </Grid>
      <TextBlock x:Name="FeedbackError" Visibility="Collapsed" Margin="0,4,0,8" TextWrapping="Wrap" FontSize="12" Foreground="{DynamicResource TextSecondary}" Text="Не удалось открыть почтовое приложение. Напишите на truea.k.a.ru@gmail.com."/>
      </StackPanel>
     </ScrollViewer>
     <ScrollBar x:Name="SettingsScrollBar" Orientation="Vertical" HorizontalAlignment="Right" Margin="0,10,7,20" Visibility="Hidden"/>
    </Grid>
   </Grid>

   <Grid x:Name="AboutView" Visibility="Collapsed">
    <Grid.RowDefinitions><RowDefinition Height="62"/><RowDefinition Height="*"/></Grid.RowDefinitions>
    <Grid Grid.Row="0" Margin="12,0,12,0">
     <Grid.ColumnDefinitions><ColumnDefinition Width="*"/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
     <Button x:Name="AboutBackButton" Width="28" Height="28" HorizontalAlignment="Left" VerticalAlignment="Center" Style="{StaticResource TitleButton}" AutomationProperties.Name="Назад к настройкам">
      <TextBlock Text="&#xE72B;" FontFamily="Segoe Fluent Icons" FontSize="13" Foreground="{DynamicResource TextSecondary}" HorizontalAlignment="Center" VerticalAlignment="Center"/>
     </Button>
     <StackPanel Grid.Column="1" Orientation="Horizontal" VerticalAlignment="Center">
      <Button x:Name="AboutTaskbarMinimizeButton" Style="{StaticResource TitleButton}" AutomationProperties.Name="Свернуть в панель задач">
       <Path Data="M 4,10 L 16,10" Stroke="{DynamicResource TextSecondary}" StrokeThickness="1.3" StrokeStartLineCap="Round" StrokeEndLineCap="Round" Stretch="Uniform" Width="13" Height="13"/>
      </Button>
      <Button x:Name="AboutCloseButton" Style="{StaticResource TitleButton}" AutomationProperties.Name="Закрыть">
       <Path Data="M 4,4 L 16,16 M 16,4 L 4,16" Stroke="{DynamicResource TextSecondary}" StrokeThickness="1.3" Stretch="Uniform" Width="13" Height="13"/>
      </Button>
     </StackPanel>
    </Grid>
    <Grid Grid.Row="1">
     <ScrollViewer x:Name="AboutScroll" Margin="20,10,28,20" VerticalScrollBarVisibility="Hidden" HorizontalScrollBarVisibility="Disabled">
      <StackPanel>
       <TextBlock x:Name="AboutHeading" Text="О приложении" FontFamily="Segoe UI Variable Display Semibold" FontSize="22" Foreground="{DynamicResource TextPrimary}"/>
       <TextBlock x:Name="AboutVersionText" Text="AI task monitor · версия $($script:currentVersion.Replace('-',' '))" Margin="0,18,0,0" FontSize="13" FontWeight="SemiBold" Foreground="{DynamicResource TextPrimary}"/>
       <TextBlock x:Name="AboutProviders" Margin="0,12,0,0" TextWrapping="Wrap" FontSize="12.5" LineHeight="18" Foreground="{DynamicResource TextSecondary}" Text="AI Task Monitor показывает задачи и доступные сведения об их ходе. Локальные источники: Codex, Claude Code, OpenCode, DeepSeek Harness, Kimi Code и Hermes Agent. Для Codex также доступны облачные задачи с неподтверждённым статусом."/>
       <TextBlock Margin="0,12,0,0" TextWrapping="Wrap" FontSize="12.5" LineHeight="18" Foreground="{DynamicResource TextSecondary}" Text="При нескольких источниках можно переключать задачи по вкладкам. Компактное окно остаётся поверх других и показывает до трёх задач с переключением между ними. Тему можно выбрать вручную или использовать тему Windows. Если источник недоступен, приложение сообщит об этом."/>
       <TextBlock Margin="0,12,0,0" TextWrapping="Wrap" FontSize="12.5" LineHeight="18" Foreground="{DynamicResource TextSecondary}" Text="Если задача публикует план, приложение показывает выполненные, текущий и следующие этапы. В карточке одновременно видны до пяти этапов; остальные можно прокрутить. Без плана отображается текущее действие без списка этапов."/>
       <TextBlock Margin="0,12,0,0" TextWrapping="Wrap" FontSize="12.5" LineHeight="18" Foreground="{DynamicResource TextSecondary}" Text="Если источник сообщает общий прогресс задачи, точный процент показывается числом, а приблизительный — со знаком ≈. Если известен только план, показывается текущий этап или число завершённых этапов."/>
       <TextBlock Margin="0,12,0,0" TextWrapping="Wrap" FontSize="12.5" LineHeight="18" Foreground="{DynamicResource TextSecondary}" Text="Диагностический журнал хранится локально. В настройках можно выбрать срок и размер хранения, просмотреть события или очистить журнал."/>
       <TextBlock Margin="0,12,0,0" TextWrapping="Wrap" FontSize="12.5" LineHeight="18" Foreground="{DynamicResource TextSecondary}" Text="Приложение может предупредить о возможном цикле при повторных ошибках одной команды. Это предположение, оно не останавливает задачу."/>
       <TextBlock Margin="0,12,0,8" TextWrapping="Wrap" FontSize="12.5" LineHeight="18" Foreground="{DynamicResource TextSecondary}" Text="Данные задач обрабатываются локально. Для Claude Code после подключения используются локальные hooks. Самому монитору не нужны вход в аккаунт, токены или права администратора."/>
       <TextBlock x:Name="AboutUpdatesText" Margin="0,4,0,8" TextWrapping="Wrap" FontSize="12.5" LineHeight="18" Foreground="{DynamicResource TextSecondary}" Text="При запуске и раз в сутки приложение проверяет новые версии на GitHub, не отправляя данные задач. Отзыв можно написать через почтовое приложение; сообщение отправляется только по вашему решению."/>
      </StackPanel>
     </ScrollViewer>
     <ScrollBar x:Name="AboutScrollBar" Orientation="Vertical" HorizontalAlignment="Right" Margin="0,10,7,20" Visibility="Hidden"/>
    </Grid>
   </Grid>

   <Grid x:Name="JournalView" Visibility="Collapsed">
    <Grid.RowDefinitions><RowDefinition Height="62"/><RowDefinition Height="Auto"/><RowDefinition Height="*"/></Grid.RowDefinitions>
    <Grid Grid.Row="0" Margin="12,0,12,0">
     <Grid.ColumnDefinitions><ColumnDefinition Width="*"/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
     <Button x:Name="JournalBackButton" Width="28" Height="28" HorizontalAlignment="Left" VerticalAlignment="Center" Style="{StaticResource TitleButton}" AutomationProperties.Name="Назад к настройкам">
      <TextBlock Text="&#xE72B;" FontFamily="Segoe Fluent Icons" FontSize="13" Foreground="{DynamicResource TextSecondary}" HorizontalAlignment="Center" VerticalAlignment="Center"/>
     </Button>
     <StackPanel Grid.Column="1" Orientation="Horizontal" VerticalAlignment="Center">
      <Button x:Name="JournalTaskbarMinimizeButton" Style="{StaticResource TitleButton}" AutomationProperties.Name="Свернуть в панель задач"><Path Data="M 4,10 L 16,10" Stroke="{DynamicResource TextSecondary}" StrokeThickness="1.3" StrokeStartLineCap="Round" StrokeEndLineCap="Round" Stretch="Uniform" Width="13" Height="13"/></Button>
      <Button x:Name="JournalCloseButton" Style="{StaticResource TitleButton}" AutomationProperties.Name="Закрыть"><Path Data="M 4,4 L 16,16 M 16,4 L 4,16" Stroke="{DynamicResource TextSecondary}" StrokeThickness="1.3" Stretch="Uniform" Width="13" Height="13"/></Button>
     </StackPanel>
    </Grid>
    <StackPanel Grid.Row="1" Margin="20,18,20,0">
     <TextBlock Text="Журнал" FontFamily="Segoe UI Variable Display Semibold" FontSize="22" Foreground="{DynamicResource TextPrimary}"/>
     <ComboBox x:Name="JournalTaskFilter" Style="{StaticResource JournalComboStyle}" HorizontalAlignment="Stretch" Margin="0,16,0,0" AutomationProperties.Name="Фильтр журнала по задаче"/>
    </StackPanel>
    <Grid Grid.Row="2" Margin="20,16,20,20">
     <ListBox x:Name="JournalEventsList" Background="Transparent" BorderThickness="0" ScrollViewer.CanContentScroll="True" ScrollViewer.VerticalScrollBarVisibility="Auto" ScrollViewer.HorizontalScrollBarVisibility="Disabled" VirtualizingPanel.IsVirtualizing="True" VirtualizingPanel.VirtualizationMode="Recycling" AutomationProperties.Name="События журнала">
      <ListBox.ItemContainerStyle><Style TargetType="ListBoxItem">
       <Setter Property="HorizontalContentAlignment" Value="Stretch"/><Setter Property="FocusVisualStyle" Value="{StaticResource KeyboardFocusStyle}"/>
       <Setter Property="Template"><Setter.Value><ControlTemplate TargetType="ListBoxItem"><Border x:Name="EventSurface" Background="Transparent" BorderBrush="{DynamicResource Divider}" BorderThickness="0,0,0,1" Padding="0,10"><ContentPresenter HorizontalAlignment="Stretch"/></Border><ControlTemplate.Triggers><Trigger Property="IsKeyboardFocusWithin" Value="True"><Setter TargetName="EventSurface" Property="Background" Value="{DynamicResource SurfaceHover}"/></Trigger></ControlTemplate.Triggers></ControlTemplate></Setter.Value></Setter>
      </Style></ListBox.ItemContainerStyle>
      <ListBox.ItemTemplate><DataTemplate>
       <Grid><Grid.ColumnDefinitions><ColumnDefinition Width="100"/><ColumnDefinition Width="95"/><ColumnDefinition Width="*"/></Grid.ColumnDefinitions>
        <TextBlock Text="{Binding TimeLabel}" FontFamily="Segoe UI Variable Text" FontSize="12" Foreground="{DynamicResource TextSecondary}" VerticalAlignment="Center"/>
        <TextBlock Grid.Column="1" Text="{Binding SourceLabel}" FontFamily="Segoe UI Variable Text" FontSize="12" Foreground="{DynamicResource TextSecondary}" VerticalAlignment="Center"/>
        <TextBlock Grid.Column="2" Text="{Binding EventLabel}" FontFamily="Segoe UI Variable Text" FontSize="13" Foreground="{DynamicResource TextPrimary}" TextWrapping="Wrap" VerticalAlignment="Center"/>
       </Grid>
      </DataTemplate></ListBox.ItemTemplate>
     </ListBox>
     <TextBlock x:Name="JournalEmptyText" Visibility="Collapsed" FontSize="14" Foreground="{DynamicResource TextSecondary}" Margin="4,24,0,0" TextWrapping="Wrap"/>
    </Grid>
   </Grid>

   <Grid x:Name="UpdateOverlay" Visibility="Collapsed" Background="#99000000" Panel.ZIndex="19" KeyboardNavigation.TabNavigation="Cycle">
    <Grid x:Name="UpdateDialog" Width="368" HorizontalAlignment="Center" VerticalAlignment="Center">
     <Path x:Name="UpdateDialogShape" Fill="{DynamicResource SurfaceRaised}" Stroke="{DynamicResource Border}" StrokeThickness="1" IsHitTestVisible="False">
      <Path.Effect><DropShadowEffect BlurRadius="26" ShadowDepth="8" Direction="270" Opacity="0.48" Color="#000000"/></Path.Effect>
     </Path>
     <StackPanel Margin="24">
      <TextBlock Text="Доступна новая версия" FontFamily="Segoe UI Variable Display Semibold" FontSize="19" Foreground="{DynamicResource TextPrimary}" TextWrapping="Wrap"/>
      <TextBlock x:Name="UpdateVersionText" Margin="0,14,0,0" FontSize="13" Foreground="{DynamicResource TextPrimary}" TextWrapping="Wrap"/>
      <TextBlock Text="Скачайте приложение, полностью закройте старую версию и переустановите новую." Margin="0,12,0,0" FontSize="13" LineHeight="19" Foreground="{DynamicResource TextPrimary}" TextWrapping="Wrap"/>
      <TextBlock x:Name="UpdateOpenError" Visibility="Collapsed" Text="Не удалось открыть страницу загрузки." Margin="0,10,0,0" FontSize="12" Foreground="{DynamicResource TextSecondary}" TextWrapping="Wrap"/>
      <Grid Margin="0,22,0,0"><Grid.ColumnDefinitions><ColumnDefinition Width="*"/><ColumnDefinition Width="12"/><ColumnDefinition Width="*"/></Grid.ColumnDefinitions>
       <Button x:Name="UpdateLaterButton" Content="Позже" Style="{StaticResource UpdateActionStyle}" AutomationProperties.Name="Напомнить при следующем запуске"/>
       <Button x:Name="UpdateDownloadButton" Grid.Column="2" Content="Скачать" Style="{StaticResource UpdateActionStyle}" Background="{DynamicResource Accent}" Foreground="$script:accentForeground" AutomationProperties.Name="Скачать новую версию"/>
      </Grid>
     </StackPanel>
    </Grid>
   </Grid>
   <Path x:Name="WindowOutline" Stroke="{DynamicResource Border}" StrokeThickness="1" IsHitTestVisible="False" Panel.ZIndex="20"/>
   </Grid>
  </Border>
 </Grid>
</Window>
"@

$script:staticResourceKeys=@{}
$resourceParent=$xaml.SelectSingleNode("//*[local-name()='Window.Resources']")
$namespaceAttribute=$xaml.CreateAttribute('xmlns','sys','http://www.w3.org/2000/xmlns/')
$namespaceAttribute.Value='clr-namespace:System;assembly=mscorlib'
[void]$xaml.DocumentElement.Attributes.Append($namespaceAttribute)
foreach($node in $xaml.SelectNodes('//*')){
 foreach($attribute in @($node.Attributes)){
  if($attribute.LocalName -notin @('Text','Content','ToolTip','AutomationProperties.Name')){continue}
  $original=[string]$attribute.Value
  if(-not $script:translations.ContainsKey($original)){continue}
  if(-not $script:staticResourceKeys.ContainsKey($original)){
   $key='Localized'+$script:staticResourceKeys.Count
   $script:staticResourceKeys[$original]=$key
   $item=$xaml.CreateElement('sys','String','clr-namespace:System;assembly=mscorlib')
   $keyAttribute=$xaml.CreateAttribute('x','Key','http://schemas.microsoft.com/winfx/2006/xaml')
   $keyAttribute.Value=$key;[void]$item.Attributes.Append($keyAttribute)
   $item.InnerText=$original;[void]$resourceParent.AppendChild($item)
  }
  $attribute.Value='{DynamicResource '+$script:staticResourceKeys[$original]+'}'
 }
}

$reader = New-Object System.Xml.XmlNodeReader $xaml
$window = [Windows.Markup.XamlReader]::Load($reader)
$iconPath = Join-Path $PSScriptRoot "assets\app-icon.ico"
$script:applicationIcon = $null
if (Test-Path -LiteralPath $iconPath -PathType Leaf) {
 try {
  $decoder = [Windows.Media.Imaging.BitmapDecoder]::Create([Uri]::new($iconPath, [UriKind]::Absolute), [Windows.Media.Imaging.BitmapCreateOptions]::PreservePixelFormat, [Windows.Media.Imaging.BitmapCacheOption]::OnLoad)
  $window.Icon = @($decoder.Frames | Where-Object { $_.PixelWidth -eq 32 } | Select-Object -First 1)[0]
  foreach($titleIconName in @("ExpandedTitleIcon","CompactTitleIcon")){
   $titleIcon=$window.FindName($titleIconName);$titleIcon.Source=$window.Icon;$titleIcon.Visibility="Visible"
  }
  $script:applicationIcon = [Drawing.Icon]::new($iconPath, 16, 16)
 } catch {
  Write-Warning "Не удалось загрузить иконку AI task monitor: $($_.Exception.Message)"
 }
}
$script:shellIdentityAvailable=$false
try{
 $identitySource=Join-Path $PSScriptRoot "AppShellIdentity.cs"
 if(Test-Path -LiteralPath $identitySource -PathType Leaf){
  if(-not ("AITaskMonitor.Windows.AppShellIdentity" -as [type])){Add-Type -Path $identitySource -ErrorAction Stop}
  $script:shellIdentityAvailable=$true
 }
}catch{Write-Warning "Не удалось настроить значок панели задач: $($_.Exception.Message)"}
$window.Add_SourceInitialized({
 if(-not $script:shellIdentityAvailable){return}
 try{
  $handle=[Windows.Interop.WindowInteropHelper]::new($window).Handle
  [AITaskMonitor.Windows.AppShellIdentity]::Apply($handle,$iconPath,(Join-Path $PSScriptRoot "AI task monitor.exe"))
 }catch{Write-Warning "Не удалось настроить значок панели задач: $($_.Exception.Message)"}
})
$window.Add_Closing({
 if(-not $script:shellIdentityAvailable){return}
 try{
  $handle=[Windows.Interop.WindowInteropHelper]::new($window).Handle
  if($handle -ne [IntPtr]::Zero){[AITaskMonitor.Windows.AppShellIdentity]::Clear($handle)}
 }catch{}
})
$windowFrame = $window.FindName("WindowFrame")
$windowOutline = $window.FindName("WindowOutline")
$expandedView = $window.FindName("ExpandedView")
$compactView = $window.FindName("CompactView")
$settingsView = $window.FindName("SettingsView")
$aboutView = $window.FindName("AboutView")
$journalView = $window.FindName("JournalView")
$updateOverlay = $window.FindName("UpdateOverlay")
$updateDialog = $window.FindName("UpdateDialog")
$updateDialogShape = $window.FindName("UpdateDialogShape")
$updateVersionText = $window.FindName("UpdateVersionText")
$updateOpenError = $window.FindName("UpdateOpenError")
$updateLaterButton = $window.FindName("UpdateLaterButton")
$updateDownloadButton = $window.FindName("UpdateDownloadButton")
$tasksPanel = $window.FindName("TasksPanel")
$tasksScroll = $window.FindName("TasksScroll")
$tasksScrollBar = $window.FindName("TasksScrollBar")
$providerTabsHost = $window.FindName("ProviderTabsHost")
$providerTabsShape = $window.FindName("ProviderTabsShape")
$providerTabsPanel = $window.FindName("ProviderTabsPanel")
$providerTabsScroll = $window.FindName("ProviderTabsScroll")
$pinButton = $window.FindName("PinButton")
$pinIcon = $window.FindName("PinIcon")
$minimizeButton = $window.FindName("MinimizeButton")
$taskbarMinimizeButton = $window.FindName("TaskbarMinimizeButton")
$closeButton = $window.FindName("CloseButton")
$compactTasksPanel = $window.FindName("CompactTasksPanel")
$compactContentScroll = $window.FindName("CompactContentScroll")
$compactDotsPanel = $window.FindName("CompactDotsPanel")
$compactMoreText = $window.FindName("CompactMoreText")
$expandButton = $window.FindName("ExpandButton")
$compactTaskbarMinimizeButton = $window.FindName("CompactTaskbarMinimizeButton")
$compactCloseButton = $window.FindName("CompactCloseButton")
$settingsFooterButton = $window.FindName("SettingsFooterButton")
$settingsBackButton = $window.FindName("SettingsBackButton")
$settingsTaskbarMinimizeButton = $window.FindName("SettingsTaskbarMinimizeButton")
$settingsCloseButton = $window.FindName("SettingsCloseButton")
$settingsScroll = $window.FindName("SettingsScroll")
$settingsScrollBar = $window.FindName("SettingsScrollBar")
$aboutSettingsButton = $window.FindName("AboutSettingsButton")
$feedbackEmailBox = $window.FindName("FeedbackEmailBox")
$feedbackEmailLink = $window.FindName("FeedbackEmailLink")
$feedbackCopyButton = $window.FindName("FeedbackCopyButton")
$feedbackCopyGlyph = $window.FindName("FeedbackCopyGlyph")
$feedbackAddress=[Windows.Documents.TextRange]::new($feedbackEmailLink.ContentStart,$feedbackEmailLink.ContentEnd).Text.Trim()
$feedbackTypeface=[Windows.Media.Typeface]::new($feedbackEmailBox.Document.FontFamily,$feedbackEmailBox.Document.FontStyle,$feedbackEmailBox.Document.FontWeight,$feedbackEmailBox.Document.FontStretch)
$feedbackMetrics=[Windows.Media.FormattedText]::new($feedbackAddress,[Globalization.CultureInfo]::CurrentUICulture,[Windows.FlowDirection]::LeftToRight,$feedbackTypeface,$feedbackEmailBox.Document.FontSize,[Windows.Media.Brushes]::Black,[Windows.Media.VisualTreeHelper]::GetDpi($window).PixelsPerDip)
$feedbackEmailBox.Width=[Math]::Ceiling($feedbackMetrics.WidthIncludingTrailingWhitespace)+20
$feedbackError = $window.FindName("FeedbackError")
$aboutBackButton = $window.FindName("AboutBackButton")
$aboutHeading = $window.FindName("AboutHeading")
$aboutVersionText = $window.FindName("AboutVersionText")
$aboutUpdatesText = $window.FindName("AboutUpdatesText")
if($script:isStoreEdition){$aboutUpdatesText.Text="Обновления этой версии устанавливаются через Microsoft Store. Отзыв можно написать через почтовое приложение; сообщение отправляется только по вашему решению."}
$aboutProviders = $window.FindName("AboutProviders")
$aboutTaskbarMinimizeButton = $window.FindName("AboutTaskbarMinimizeButton")
$aboutCloseButton = $window.FindName("AboutCloseButton")
$aboutScroll = $window.FindName("AboutScroll")
$aboutScrollBar = $window.FindName("AboutScrollBar")
$journalSettingsSection = $window.FindName("JournalSettingsSection")
$claudeRetentionSection = $window.FindName('ClaudeRetentionSection')
$claudeRetentionDaysCombo = $window.FindName('ClaudeRetentionDaysCombo')
$claudeRetentionSizeCombo = $window.FindName('ClaudeRetentionSizeCombo')
$claudeRetentionError = $window.FindName('ClaudeRetentionError')
$loopSettingsSection = $window.FindName("LoopSettingsSection")
$loopThresholdCombo = $window.FindName("LoopThresholdCombo")
$loopWindowCombo = $window.FindName("LoopWindowCombo")
$loopSettingsError = $window.FindName("LoopSettingsError")
$journalDaysCombo = $window.FindName("JournalDaysCombo")
$journalSizeCombo = $window.FindName("JournalSizeCombo")
$journalOpenButton = $window.FindName("JournalOpenButton")
$journalClearButton = $window.FindName("JournalClearButton")
$journalSettingsError = $window.FindName("JournalSettingsError")
$journalClearConfirmation = $window.FindName("JournalClearConfirmation")
$journalConfirmClearButton = $window.FindName("JournalConfirmClearButton")
$journalCancelClearButton = $window.FindName("JournalCancelClearButton")
$journalBackButton = $window.FindName("JournalBackButton")
$journalTaskbarMinimizeButton = $window.FindName("JournalTaskbarMinimizeButton")
$journalCloseButton = $window.FindName("JournalCloseButton")
$journalTaskFilter = $window.FindName("JournalTaskFilter")
$journalEventsList = $window.FindName("JournalEventsList")
$journalEmptyText = $window.FindName("JournalEmptyText")
$systemThemeButton = $window.FindName("SystemThemeButton")
$darkThemeButton = $window.FindName("DarkThemeButton")
$lightThemeButton = $window.FindName("LightThemeButton")
$systemLanguageButton = $window.FindName("SystemLanguageButton")
$russianLanguageButton = $window.FindName("RussianLanguageButton")
$englishLanguageButton = $window.FindName("EnglishLanguageButton")
$languageSettingsError = $window.FindName("LanguageSettingsError")
$codexSourceStatus = $window.FindName("CodexSourceStatus")
$codexCloudSourceStatus = $window.FindName("CodexCloudSourceStatus")
$codexCloudSourceAction = $window.FindName("CodexCloudSourceAction")
$codexCloudSourceError = $window.FindName("CodexCloudSourceError")
$claudeSourceStatus = $window.FindName("ClaudeSourceStatus")
$claudeSourceAction = $window.FindName("ClaudeSourceAction")
$openCodeSourceStatus = $window.FindName("OpenCodeSourceStatus")
$openCodeSourceAction = $window.FindName("OpenCodeSourceAction")
$kimiSourceStatus = $window.FindName("KimiSourceStatus")
$kimiSourceAction = $window.FindName("KimiSourceAction")
$kimiSourceError = $window.FindName("KimiSourceError")
$script:kimiCopyError = ''
$deepSeekSourceStatus = $window.FindName("DeepSeekSourceStatus")
$deepSeekSourceAction = $window.FindName("DeepSeekSourceAction")
$deepSeekProfileCombo = $window.FindName("DeepSeekProfileCombo")
$deepSeekSourceError = $window.FindName("DeepSeekSourceError")
$script:updatingDeepSeekControls = $false
$hermesSourceStatus = $window.FindName("HermesSourceStatus")
$hermesSourceAction = $window.FindName("HermesSourceAction")
$hermesProfileCombo = $window.FindName("HermesProfileCombo")
$hermesSourceError = $window.FindName("HermesSourceError")
$hermesSourceDescription = $window.FindName("HermesSourceDescription")
$hermesSourceCommands = $window.FindName("HermesSourceCommands")
$hermesEnableCommand = $window.FindName("HermesEnableCommand")
$hermesDisableCommand = $window.FindName("HermesDisableCommand")
$hermesEnableRun = $window.FindName("HermesEnableRun")
$hermesDisableRun = $window.FindName("HermesDisableRun")
$script:updatingHermesControls = $false
$script:hermesCopyError = ''
$script:hermesPreviewCopiedCommand = ''
$script:isCompact = $false
$script:showingSettings = $false
$script:showingAbout = $false
$script:showingJournal = $false
$script:updatingJournalControls = $false
$script:updatingClaudeRetentionControls = $false
$script:claudeRetentionUiError = ''
$script:nextClaudeRetention = [DateTime]::MinValue
$script:retentionPolicyInvalidated = $false
$script:updatingLoopControls = $false
$script:loopUiError = ""
$script:previewLoopDismissed = $false
$script:journalFingerprint = ""
$script:journalUiError = ""
$script:navigationByKeyboard = $false
$script:expandedBounds = $null
$script:selectedProvider = $PreviewProvider
$script:providerTabsFingerprint = ""
$script:providerLastSelected = ""
$script:cardRadius = 14.0
$script:planMarkerColumnWidth = 16.0
$script:planTextInset = 7.0
$script:tabPadding = 4.0
$script:providerTabsRadius = 14.0
$script:providerTabRadius = 10.0
$script:providerTabsEqualWidth = $false
$script:previewHintTarget = $null
$providerTabsScroll.Add_PreviewMouseWheel({param($sender,$event) if($sender.ScrollableWidth -gt 0){$sender.ScrollToHorizontalOffset($sender.HorizontalOffset - $event.Delta);$event.Handled=$true}})
$tasksScroll.Add_ScrollChanged({
 $tasksScrollBar.Maximum=$tasksScroll.ScrollableHeight
 $tasksScrollBar.ViewportSize=$tasksScroll.ViewportHeight
 $tasksScrollBar.Value=$tasksScroll.VerticalOffset
 $tasksScrollBar.Visibility=$(if($tasksScroll.ScrollableHeight -gt 0){"Visible"}else{"Hidden"})
})
$tasksScrollBar.Add_ValueChanged({if([Math]::Abs($tasksScroll.VerticalOffset-$tasksScrollBar.Value) -gt 0.5){$tasksScroll.ScrollToVerticalOffset($tasksScrollBar.Value)}})
$settingsScroll.Add_ScrollChanged({
 $settingsScrollBar.Maximum=$settingsScroll.ScrollableHeight
 $settingsScrollBar.ViewportSize=$settingsScroll.ViewportHeight
 $settingsScrollBar.Value=$settingsScroll.VerticalOffset
 $settingsScrollBar.Visibility=$(if($settingsScroll.ScrollableHeight -gt 0){"Visible"}else{"Hidden"})
})
$settingsScrollBar.Add_ValueChanged({if([Math]::Abs($settingsScroll.VerticalOffset-$settingsScrollBar.Value) -gt 0.5){$settingsScroll.ScrollToVerticalOffset($settingsScrollBar.Value)}})
$aboutScroll.Add_ScrollChanged({
 $aboutScrollBar.Maximum=$aboutScroll.ScrollableHeight
 $aboutScrollBar.ViewportSize=$aboutScroll.ViewportHeight
 $aboutScrollBar.Value=$aboutScroll.VerticalOffset
 $aboutScrollBar.Visibility=$(if($aboutScroll.ScrollableHeight -gt 0){"Visible"}else{"Hidden"})
})
$aboutScrollBar.Add_ValueChanged({if([Math]::Abs($aboutScroll.VerticalOffset-$aboutScrollBar.Value) -gt 0.5){$aboutScroll.ScrollToVerticalOffset($aboutScrollBar.Value)}})

function Prop($object, [string]$name, $fallback = $null) {
 if ($null -ne $object -and $null -ne $object.PSObject.Properties[$name]) { return $object.$name }
 return $fallback
}

function Brush([string]$color) { return [Windows.Media.BrushConverter]::new().ConvertFromString($color) }

function Squircle-Geometry([double]$width,[double]$height,[double]$radius,[double]$inset = 0,[double]$curve = 0.72) {
 $left=$inset; $top=$inset; $right=[Math]::Max($left,$width-$inset); $bottom=[Math]::Max($top,$height-$inset)
 $r=[Math]::Min($radius,[Math]::Min(($right-$left)/2,($bottom-$top)/2))
 $k=$r*$curve
 $figure=New-Object Windows.Media.PathFigure
 $figure.StartPoint=[Windows.Point]::new($left+$r,$top)
 $figure.IsClosed=$true
 $figure.Segments.Add([Windows.Media.LineSegment]::new([Windows.Point]::new($right-$r,$top),$true))
 $figure.Segments.Add([Windows.Media.BezierSegment]::new([Windows.Point]::new($right-$r+$k,$top),[Windows.Point]::new($right,$top+$r-$k),[Windows.Point]::new($right,$top+$r),$true))
 $figure.Segments.Add([Windows.Media.LineSegment]::new([Windows.Point]::new($right,$bottom-$r),$true))
 $figure.Segments.Add([Windows.Media.BezierSegment]::new([Windows.Point]::new($right,$bottom-$r+$k),[Windows.Point]::new($right-$r+$k,$bottom),[Windows.Point]::new($right-$r,$bottom),$true))
 $figure.Segments.Add([Windows.Media.LineSegment]::new([Windows.Point]::new($left+$r,$bottom),$true))
 $figure.Segments.Add([Windows.Media.BezierSegment]::new([Windows.Point]::new($left+$r-$k,$bottom),[Windows.Point]::new($left,$bottom-$r+$k),[Windows.Point]::new($left,$bottom-$r),$true))
 $figure.Segments.Add([Windows.Media.LineSegment]::new([Windows.Point]::new($left,$top+$r),$true))
 $figure.Segments.Add([Windows.Media.BezierSegment]::new([Windows.Point]::new($left,$top+$r-$k),[Windows.Point]::new($left+$r-$k,$top),[Windows.Point]::new($left+$r,$top),$true))
 $geometry=New-Object Windows.Media.PathGeometry
 $geometry.Figures.Add($figure)
 return $geometry
}

# The exported SwiftUI continuous corners are available for the current tab
# heights only. Other sizes retain the previous Windows contour.
function Add-ProviderTabCubic($figure,[double]$x1,[double]$y1,[double]$x2,[double]$y2,[double]$x3,[double]$y3) {
 $figure.Segments.Add([Windows.Media.BezierSegment]::new([Windows.Point]::new($x1,$y1),[Windows.Point]::new($x2,$y2),[Windows.Point]::new($x3,$y3),$true))
}
function Provider-TabGeometry([double]$width,[double]$height,[double]$radius,[double]$inset = 0) {
 if($inset -gt 0){
  $innerWidth=[Math]::Max(0,$width-2*$inset);$innerHeight=[Math]::Max(0,$height-2*$inset)
  $geometry=Provider-TabGeometry $innerWidth $innerHeight $radius
  $geometry.Transform=[Windows.Media.TranslateTransform]::new($inset,$inset)
  return $geometry
 }
 if($height -ge 42 -and $radius -eq 14){
  $xl=21.401309251785278;$yl=21.0;$xc1=15.238860130310059;$xc2=12.157698154449463
  $yc1=15.14132285118103;$yc2=12.120952486991882;$n=1.0487596094608307;$f=8.84091579914093
  $dn=2.3668400943279266;$df=5.2195361852645874;$fallback=0.56
 }elseif($height -eq 34 -and $radius -eq 10){
  $xl=15.286649465560913;$yl=15.286649465560913;$xc1=10.884900093078613;$xc2=8.684070110321045
  $yc1=10.884900093078613;$yc2=8.684070110321045;$n=0.7491140067577362;$f=6.314939856529236
  $dn=1.6906000673770905;$df=3.728240132331848;$fallback=0.60
 }else{
  $fallback=if($radius -eq 14){0.56}else{0.60}
  return Squircle-Geometry $width $height $radius 0 $fallback
 }
 if([double]::IsNaN($width) -or [double]::IsInfinity($width) -or $width -lt (2*$xl)){
  return Squircle-Geometry $width $height $radius 0 $fallback
 }
 $figure=New-Object Windows.Media.PathFigure
 $figure.StartPoint=[Windows.Point]::new($width,$height/2);$figure.IsClosed=$true
 $figure.Segments.Add([Windows.Media.LineSegment]::new([Windows.Point]::new($width,($height-$yl)),$true))
 Add-ProviderTabCubic $figure $width ($height-$yc1) $width ($height-$yc2) ($width-$n) ($height-$f)
 Add-ProviderTabCubic $figure ($width-$dn) ($height-$df) ($width-$df) ($height-$dn) ($width-$f) ($height-$n)
 Add-ProviderTabCubic $figure ($width-$xc2) $height ($width-$xc1) $height ($width-$xl) $height
 $figure.Segments.Add([Windows.Media.LineSegment]::new([Windows.Point]::new($xl,$height),$true))
 Add-ProviderTabCubic $figure $xc1 $height $xc2 $height $f ($height-$n)
 Add-ProviderTabCubic $figure $df ($height-$dn) $dn ($height-$df) $n ($height-$f)
 Add-ProviderTabCubic $figure 0 ($height-$yc2) 0 ($height-$yc1) 0 ($height-$yl)
 $figure.Segments.Add([Windows.Media.LineSegment]::new([Windows.Point]::new(0,$yl),$true))
 Add-ProviderTabCubic $figure 0 $yc1 0 $yc2 $n $f
 Add-ProviderTabCubic $figure $dn $df $df $dn $f $n
 Add-ProviderTabCubic $figure $xc2 0 $xc1 0 $xl 0
 $figure.Segments.Add([Windows.Media.LineSegment]::new([Windows.Point]::new(($width-$xl),0),$true))
 Add-ProviderTabCubic $figure ($width-$xc1) 0 ($width-$xc2) 0 ($width-$f) $n
 Add-ProviderTabCubic $figure ($width-$df) $dn ($width-$dn) $df ($width-$n) $f
 Add-ProviderTabCubic $figure $width $yc2 $width $yc1 $width $yl
 $geometry=New-Object Windows.Media.PathGeometry
 $geometry.Figures.Add($figure)
 return $geometry
}

function Update-SquircleGeometry {
 if($windowFrame.ActualWidth -gt 0 -and $windowFrame.ActualHeight -gt 0){
  $windowFrame.Clip=Squircle-Geometry $windowFrame.ActualWidth $windowFrame.ActualHeight 16 0
  $windowOutline.Data=Squircle-Geometry $windowFrame.ActualWidth $windowFrame.ActualHeight 16 0.5
 }
 if($providerTabsHost.ActualWidth -gt 0 -and $providerTabsHost.ActualHeight -gt 0){
  $providerTabsShape.Data=Provider-TabGeometry $providerTabsHost.ActualWidth $providerTabsHost.ActualHeight $script:providerTabsRadius
  $providerTabsHost.Clip=Provider-TabGeometry $providerTabsHost.ActualWidth $providerTabsHost.ActualHeight $script:providerTabsRadius
 }
}

function Windows-Theme {
 try { if((Get-ItemPropertyValue -LiteralPath 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize' -Name AppsUseLightTheme) -eq 1){return "light"} } catch {}
 return "dark"
}

function Resolve-Language([string]$mode,[string]$systemName="") {
 if($mode -in @('ru','en')){return $mode}
 if(-not $systemName){$systemName=[Globalization.CultureInfo]::CurrentUICulture.Name}
 if(($systemName -split '[-_]')[0] -ieq 'ru'){return 'ru'}
 return 'en'
}

function Save-DisplayPreference([string]$name,$value) {
 $temporaryPath=''
 try{
  $folder=Split-Path -Parent $script:settingsPath
  [void][IO.Directory]::CreateDirectory($folder)
  $settings=[PSCustomObject]@{}
  $hadFile=Test-Path -LiteralPath $script:settingsPath -PathType Leaf
  $originalHash=''
  if($hadFile){
   if(([IO.File]::GetAttributes($script:settingsPath) -band [IO.FileAttributes]::ReparsePoint) -ne 0){throw 'Refusing to overwrite linked preferences.'}
   $originalHash=(Get-FileHash -LiteralPath $script:settingsPath -Algorithm SHA256 -ErrorAction Stop).Hash
   $settings=Get-Content -LiteralPath $script:settingsPath -Raw -Encoding UTF8|ConvertFrom-Json -ErrorAction Stop
   if($null -eq $settings -or $settings -isnot [PSCustomObject]){throw 'Unsupported display preferences.'}
  }
  if($null -eq $settings.PSObject.Properties[$name]){$settings|Add-Member -MemberType NoteProperty -Name $name -Value $value}
  else{$settings.$name=$value}
  $temporaryPath=Join-Path $folder ('.display-preferences-'+[Guid]::NewGuid().ToString('N')+'.tmp')
  [IO.File]::WriteAllText($temporaryPath,($settings|ConvertTo-Json -Depth 100),[Text.UTF8Encoding]::new($true))
  if($hadFile){
   if(-not (Test-Path -LiteralPath $script:settingsPath -PathType Leaf) -or (Get-FileHash -LiteralPath $script:settingsPath -Algorithm SHA256 -ErrorAction Stop).Hash -cne $originalHash){throw 'Display preferences changed during the update.'}
   [IO.File]::Replace($temporaryPath,$script:settingsPath,[System.Management.Automation.Language.NullString]::Value)
  }else{[IO.File]::Move($temporaryPath,$script:settingsPath)}
  return $true
 }catch{return $false}
 finally{if($temporaryPath -and [IO.File]::Exists($temporaryPath)){[IO.File]::Delete($temporaryPath)}}
}

function Load-ThemeMode {
 try {
  if(Test-Path -LiteralPath $script:settingsPath){
   $saved=Get-Content -LiteralPath $script:settingsPath -Raw -Encoding UTF8|ConvertFrom-Json
   $mode=[string](Prop $saved "theme" "system")
   if($mode -in @("system","dark","light")){return $mode}
  }
 }catch{}
 return "system"
}

function Save-ThemeMode([string]$mode) {
 if($mode -notin @('system','dark','light')){return $false}
 return (Save-DisplayPreference 'theme' $mode)
}

function Load-LanguageMode {
 try{
  if(Test-Path -LiteralPath $script:settingsPath -PathType Leaf){
   $saved=Get-Content -LiteralPath $script:settingsPath -Raw -Encoding UTF8|ConvertFrom-Json
   $mode=[string](Prop $saved 'language' 'system')
   if($mode -in @('system','ru','en')){return $mode}
  }
 }catch{}
 return 'system'
}

function Save-LanguageMode([string]$mode) {
 if($mode -notin @('system','ru','en')){return $false}
 return (Save-DisplayPreference 'language' $mode)
}

function Load-CodexCloudEnabled {
 try{
  if(Test-Path -LiteralPath $script:settingsPath -PathType Leaf){
   $saved=Get-Content -LiteralPath $script:settingsPath -Raw -Encoding UTF8|ConvertFrom-Json -ErrorAction Stop
   $value=Prop $saved 'codexCloudEnabled' $false
   if($value -is [bool]){return $value}
  }
 }catch{}
 return $false
}

function Load-ClaudeRetentionSettings {
 $days=7;$maximum=10
 try{
  if(Test-Path -LiteralPath $script:settingsPath -PathType Leaf){
   $saved=Get-Content -LiteralPath $script:settingsPath -Raw -Encoding UTF8|ConvertFrom-Json -ErrorAction Stop
   if($null -eq $saved -or $saved -isnot [PSCustomObject]){throw 'Unsupported settings.'}
   if($null -ne $saved.PSObject.Properties['claudeRetentionDays'] -and (-not [int]::TryParse([string]$saved.claudeRetentionDays,[ref]$days) -or $days -lt 1 -or $days -gt 30)){throw 'Invalid retention days.'}
   if($null -ne $saved.PSObject.Properties['claudeMaximumMB'] -and (-not [int]::TryParse([string]$saved.claudeMaximumMB,[ref]$maximum) -or $maximum -lt 1 -or $maximum -gt 100)){throw 'Invalid retention size.'}
  }
  return [PSCustomObject]@{Valid=$true;Days=$days;MaximumMB=$maximum}
 }catch{return [PSCustomObject]@{Valid=$false;Days=$days;MaximumMB=$maximum}}
}

function Save-ClaudeRetentionPreference([string]$name,[int]$value) {
 if($name -eq 'claudeRetentionDays' -and $value -ge 1 -and $value -le 30){return (Save-DisplayPreference $name $value)}
 if($name -eq 'claudeMaximumMB' -and $value -ge 1 -and $value -le 100){return (Save-DisplayPreference $name $value)}
 return $false
}

function Update-ThemeButtons {
 foreach($entry in @(@($systemThemeButton,"system"),@($darkThemeButton,"dark"),@($lightThemeButton,"light"))){
  $entry[0].Background=if($script:themeMode -eq $entry[1]){Brush $script:palette.Pressed}else{[Windows.Media.Brushes]::Transparent}
 }
 Update-LanguageButtons
}

function Update-LanguageButtons {
 foreach($entry in @(@($systemLanguageButton,'system'),@($russianLanguageButton,'ru'),@($englishLanguageButton,'en'))){
  $entry[0].Background=if($script:languageMode -eq $entry[1]){Brush $script:palette.Pressed}else{[Windows.Media.Brushes]::Transparent}
 }
}

function Update-SettingsButtonName {
 $modeName=switch($script:themeMode){"system"{"Системная"};"light"{"Светлая"};default{"Тёмная"}}
 $name=if($script:resolvedLanguage -eq 'en'){"Open settings. Theme: $(Tr $modeName)"}else{"Открыть настройки. Тема: $modeName"}
 [Windows.Automation.AutomationProperties]::SetName($settingsFooterButton,$name)
}

function Apply-Language([string]$mode,[bool]$persist) {
 if($mode -notin @('system','ru','en')){$mode='system'}
 if($persist -and -not (Save-LanguageMode $mode)){$languageSettingsError.Visibility='Visible';return}
 $languageSettingsError.Visibility='Collapsed'
 $script:languageMode=$mode
 $script:resolvedLanguage=Resolve-Language $mode
 if($script:sourceWorkerActive){[void](Send-SourceCommand 'language' '' $script:resolvedLanguage)}
 foreach($original in $script:staticResourceKeys.Keys){$window.Resources[$script:staticResourceKeys[$original]]=Tr $original}
 $window.Language=[Windows.Markup.XmlLanguage]::GetLanguage($(if($script:resolvedLanguage -eq 'ru'){'ru-RU'}else{'en-US'}))
 $aboutVersionText.Text=$(if($script:resolvedLanguage -eq 'en'){'AI task monitor · version '}else{'AI task monitor · версия '})+$script:currentVersion.Replace('-',' ')
 if($feedbackError.Visibility -eq 'Visible' -and $feedbackError.Tag){$feedbackError.Text=Tr ([string]$feedbackError.Tag)}
 if($script:isStoreEdition){$aboutUpdatesText.Text=Tr 'Обновления этой версии устанавливаются через Microsoft Store. Отзыв можно написать через почтовое приложение; сообщение отправляется только по вашему решению.'}
 if($null -ne (Get-Variable -Scope Script -Name trayShowMenu -ErrorAction SilentlyContinue)){$script:trayShowMenu.Text=Tr 'Развернуть';$script:trayExitMenu.Text=Tr 'Выход'}
 Update-LanguageButtons
 Update-SettingsButtonName
 Update-SourceSettings
 $script:updatingJournalControls=$true;$script:updatingLoopControls=$true;$script:updatingClaudeRetentionControls=$true
 try{$journalDaysCombo.Items.Clear();$journalSizeCombo.Items.Clear();$loopThresholdCombo.Items.Clear();$loopWindowCombo.Items.Clear();$claudeRetentionDaysCombo.Items.Clear();$claudeRetentionSizeCombo.Items.Clear()}
 finally{$script:updatingJournalControls=$false;$script:updatingLoopControls=$false;$script:updatingClaudeRetentionControls=$false}
 Update-JournalSettings
 Update-ClaudeRetentionSettings
 Update-LoopSettings
 $script:journalFingerprint='';$script:fingerprint=''
 Update-View
}

function Claude-ConnectionState {
 $path=Join-Path (Join-Path $env:USERPROFILE ".claude") "settings.json"
 try{$attributes=[IO.File]::GetAttributes($path)}
 catch [IO.FileNotFoundException]{return "disconnected"}
 catch [IO.DirectoryNotFoundException]{return "disconnected"}
 if(($attributes -band [IO.FileAttributes]::Directory) -ne 0){throw "Claude Code settings are not a file."}
 $hookPath=Join-Path $PSScriptRoot "ClaudeTaskHook.ps1"
 $legacy='powershell.exe -NoProfile -ExecutionPolicy Bypass -File "'+$hookPath+'"'
 $hookScript="& '"+$hookPath.Replace("'","''")+"'"
 $encoded=[Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes($hookScript))
 $expected='powershell.exe -NoProfile -ExecutionPolicy Bypass -EncodedCommand '+$encoded
 if(Test-Path -LiteralPath (Join-Path $PSScriptRoot 'store-channel.marker') -PathType Leaf){
  . (Join-Path $PSScriptRoot 'StoreClaudeHook.ps1')
  $expected=Get-StoreClaudeHookCommand $PSScriptRoot
 }
 $raw=[IO.File]::ReadAllText($path,[Text.Encoding]::UTF8)
 if(-not $raw.Trim()){return "disconnected"}
 $settings=$raw|ConvertFrom-Json -ErrorAction Stop
 if($null -eq $settings -or $settings -is [array] -or $settings -is [string] -or $settings -is [ValueType]){throw "Claude Code settings are not a JSON object."}
 $hooksProperty=$settings.PSObject.Properties["hooks"]
 if($null -eq $hooksProperty){return "disconnected"}
 if($hooksProperty.Value -isnot [PSCustomObject]){throw "Claude Code hooks are not a JSON object."}
 $knownEvents=@("UserPromptSubmit","PreToolUse","PostToolUse","PostToolUseFailure","TaskCreated","TaskCompleted","SubagentStart","SubagentStop","Stop","StopFailure","SessionEnd")
 $connectedEvents=New-Object 'Collections.Generic.HashSet[string]' ([StringComparer]::OrdinalIgnoreCase)
 foreach($eventProperty in $hooksProperty.Value.PSObject.Properties){
  if($eventProperty.Name -notin $knownEvents){continue}
  if($eventProperty.Value -isnot [array]){throw "Claude Code hook groups are not an array."}
  foreach($entry in $eventProperty.Value){
   if($entry -isnot [PSCustomObject]){throw "A Claude Code hook group is not an object."}
   $entryHooks=$entry.PSObject.Properties["hooks"]
   if($null -eq $entryHooks){continue}
   if($entryHooks.Value -isnot [array]){throw "Claude Code commands are not an array."}
   foreach($hook in $entryHooks.Value){
    if($hook -isnot [PSCustomObject]){throw "A Claude Code hook is not an object."}
    if($null -eq $hook.PSObject.Properties["type"] -or [string]$hook.type -ne "command" -or $null -eq $hook.PSObject.Properties["command"] -or $null -ne $hook.PSObject.Properties["args"]){continue}
    $hasExtraProperties=$false
    foreach($propertyName in $hook.PSObject.Properties.Name){if($propertyName -notin @("type","command","timeout")){$hasExtraProperties=$true;break}}
    if($hasExtraProperties){continue}
    $command=([string]$hook.command).Trim()
    if([string]::Equals($command,$expected,[StringComparison]::Ordinal) -or [string]::Equals($command,$legacy,[StringComparison]::OrdinalIgnoreCase)){[void]$connectedEvents.Add($eventProperty.Name)}
   }
  }
 }
 if($connectedEvents.Count -eq $knownEvents.Count){return "connected"}
 if($connectedEvents.Count -gt 0){return "partial"}
 return "disconnected"
}

function Claude-HookConnected {
 try{return (Claude-ConnectionState) -eq "connected"}catch{return $false}
}

function Claude-InstallationState([string]$profile,[string]$appData,[string]$localData,[string]$pathValue) {
 $directories=New-Object 'Collections.Generic.List[string]'
 $desktopExecutable=if($localData){Join-Path $localData 'Programs\Claude\Claude.exe'}else{''}
 if($profile){$directories.Add((Join-Path $profile '.local\bin'))}
 if($appData){$directories.Add((Join-Path $appData 'npm'))}
 foreach($part in ($pathValue -split ';')){
  $directory=$part.Trim().Trim('"')
  if($directory){$directories.Add($directory)}
 }
 foreach($directory in $directories){
  foreach($name in @('claude.exe','claude.cmd','claude.bat')){
   try{
    $candidate=Join-Path $directory $name
    if($desktopExecutable -and [string]::Equals([IO.Path]::GetFullPath($candidate),[IO.Path]::GetFullPath($desktopExecutable),[StringComparison]::OrdinalIgnoreCase)){continue}
    if(Test-Path -LiteralPath $candidate -PathType Leaf -ErrorAction Stop){return 'available'}
   }catch{}
  }
 }
 if($desktopExecutable -and (Test-Path -LiteralPath $desktopExecutable -PathType Leaf)){return 'unconfirmed'}
 if($profile -and (Test-Path -LiteralPath (Join-Path $profile '.claude') -PathType Container)){return 'unconfirmed'}
 return 'not-found'
}

function Update-SourceSettings {
 $codexSourceStatus.Text=Tr $(if($script:sourcePartialData -contains "Codex"){"Часть данных недоступна"}elseif($script:sourceErrors -contains "Codex"){"Нет данных"}elseif(Test-Path -LiteralPath $sessionIndex){"Подключён"}else{"Не найден"})
 Update-CodexCloudSourceSettings
 Update-OpenCodeSourceSettings
 Update-KimiSourceSettings
 Update-DeepSeekSourceSettings
 Update-HermesSourceSettings
 $installation=Claude-InstallationState $env:USERPROFILE $env:APPDATA $env:LOCALAPPDATA $env:PATH
 try{$connectionState=Claude-ConnectionState;$connected=$connectionState -eq "connected"}
 catch{
  $claudeSourceStatus.Text=Tr "Нет данных"
  $claudeSourceAction.Visibility="Visible";$claudeSourceAction.IsEnabled=$false;$claudeSourceAction.Content=Tr "Подключить";$claudeSourceAction.Tag=""
  $claudeSourceAction.ToolTip=Tr "Не удалось прочитать настройки Claude Code"
  [Windows.Automation.AutomationProperties]::SetName($claudeSourceAction,(Tr "Claude Code: не удалось прочитать настройки"))
  return
 }
 if($installation -eq 'not-found' -and $connectionState -eq 'disconnected'){
  $claudeSourceStatus.Text=Tr 'Не найден'
  $claudeSourceAction.Visibility="Visible";$claudeSourceAction.IsEnabled=$false;$claudeSourceAction.Content=Tr "Подключить";$claudeSourceAction.Tag=""
  $claudeSourceAction.ToolTip=Tr 'Claude Code не найден на этом компьютере'
  [Windows.Automation.AutomationProperties]::SetName($claudeSourceAction,([string]$claudeSourceAction.ToolTip))
  return
 }
 $claudeSourceStatus.Text=Tr $(if($connectionState -eq "partial"){"Подключён частично"}elseif($connected -and $script:sourceErrors -contains "Claude Code"){"Нет данных"}elseif($connected){"Подключён"}elseif($installation -eq 'unconfirmed'){"Установка не подтверждена"}else{"Не подключён"})
 $claudeSourceAction.Visibility="Visible";$claudeSourceAction.IsEnabled=$true;$claudeSourceAction.ToolTip=$null
 $claudeSourceAction.Content=Tr $(if($connected){"Отключить"}else{"Подключить"})
 $claudeSourceAction.Tag=$(if($connected){"Remove"}else{"Install"})
 if($connectionState -eq "partial"){$claudeSourceAction.ToolTip=Tr "Подключение неполное. Нажмите, чтобы восстановить."}
 elseif($installation -eq 'unconfirmed' -and -not $connected){$claudeSourceAction.ToolTip=Tr 'Не удалось подтвердить установку Claude Code'}
 [Windows.Automation.AutomationProperties]::SetName($claudeSourceAction,$claudeSourceAction.Content+" Claude Code")
}

function Update-CodexCloudSourceSettings {
 $codexCloudSourceAction.Visibility='Visible';$codexCloudSourceAction.IsEnabled=$script:codexCloudModulesAvailable
 $codexCloudSourceAction.ToolTip=$null;$codexCloudSourceError.Visibility='Collapsed'
 $controller=$script:codexCloudController
 $enabled=$null -ne $controller -and $controller.Enabled
 $codexCloudSourceAction.Content=Tr $(if($enabled){'Отключить'}else{'Подключить'})
 $codexCloudSourceAction.Tag=if($enabled){'Remove'}else{'Install'}
 $codexCloudSourceStatus.Text=Tr $(if(-not $script:codexCloudModulesAvailable){'Нет данных'}elseif(-not $enabled){'Не подключён'}elseif($controller.LastError){'Нет данных'}elseif(-not $controller.Scanned){'Проверка'}else{'Подключён'})
 $message=if($script:codexCloudPreferenceError){$script:codexCloudPreferenceError}
  elseif(-not $script:codexCloudModulesAvailable -or ($enabled -and $controller.LastError)){'Не удалось получить облачные задачи. Проверьте установку Codex, вход и интернет.'}
  elseif($enabled -and $controller.Partial){'Показаны не все облачные задачи.'}else{''}
 if($message){$codexCloudSourceError.Text=Tr $message;$codexCloudSourceError.Visibility='Visible'}
 [Windows.Automation.AutomationProperties]::SetName($codexCloudSourceAction,$codexCloudSourceAction.Content+' Codex Cloud')
}

function Update-OpenCodeSourceSettings {
 $openCodeSourceAction.Visibility='Visible';$openCodeSourceAction.IsEnabled=$false
 $openCodeSourceAction.Content=Tr 'Подключить';$openCodeSourceAction.Tag='';$openCodeSourceAction.ToolTip=$null
 try {
  if(-not $script:externalProviderModulesAvailable){throw 'Provider runtime unavailable.'}
  $state=Get-OpenCodeConnectionState -AppRoot $PSScriptRoot
  if($state -in @('connected','partial')){
   $openCodeSourceStatus.Text=Tr $(if($state -eq 'partial'){'Подключён частично'}elseif($script:sourceErrors -contains 'OpenCode'){'Нет данных'}else{'Подключён'})
   $openCodeSourceAction.IsEnabled=$true;$openCodeSourceAction.Content=Tr 'Отключить';$openCodeSourceAction.Tag='Remove'
  }else{
   $installed=Test-OpenCodePotentialInstallation
   $openCodeSourceStatus.Text=Tr $(if($installed){'Не подключён'}else{'Установка не подтверждена'})
   $openCodeSourceAction.IsEnabled=$installed
   if($installed){$openCodeSourceAction.Tag='Install'}else{$openCodeSourceAction.ToolTip=Tr 'Не удалось подтвердить установку или совместимость OpenCode'}
  }
 }catch{
  $openCodeSourceStatus.Text=Tr 'Нет данных'
  $openCodeSourceAction.ToolTip=Tr 'Не удалось прочитать подключение OpenCode'
 }
 [Windows.Automation.AutomationProperties]::SetName($openCodeSourceAction,$openCodeSourceAction.Content+' OpenCode')
}

function Update-KimiSourceSettings {
 $kimiSourceAction.Content=Tr 'Скопировать путь'
 [Windows.Automation.AutomationProperties]::SetName($kimiSourceAction,((Tr 'Скопировать путь')+' Kimi Code'))
 $kimiSourceAction.IsEnabled=$false
 $kimiSourceStatus.Text=Tr 'Установка не подтверждена'
 $kimiSourceError.Visibility='Collapsed';$kimiSourceError.Text=''
 if(-not $script:kimiModulesAvailable -or $null -eq $script:kimiController){return}
 $controller=$script:kimiController
 if($controller.LastError -and $controller.LastError -ne 'installation-unconfirmed'){
  $kimiSourceStatus.Text=Tr 'Нет данных'
  $kimiSourceError.Text=Tr 'Не удалось проверить плагин Kimi Code.';$kimiSourceError.Visibility='Visible'
 }elseif($controller.Scanned -and -not $controller.LastError){
  $kimiSourceStatus.Text=Tr $(switch($controller.State){'connected'{'Плагин включён'} 'disabled'{'Плагин отключён'} default{'Плагин не установлен'}})
  $kimiSourceAction.IsEnabled=[IO.Directory]::Exists((Join-Path $PSScriptRoot 'integrations\kimi-plugin'))
 }
 if($script:kimiCopyError){$kimiSourceError.Text=Tr $script:kimiCopyError;$kimiSourceError.Visibility='Visible'}
}

function Get-DeepSeekErrorMessage([string]$code,[bool]$profileScan=$false) {
 $message=switch($code){
  'unsupported-desktop'{'Профиль DeepSeek Desktop пока не поддерживается.';break}
  {$_ -in @('unverified-dsh','unverified-pnpm')}{'Версия DeepSeek Harness или pnpm не подтверждена.';break}
  {$_ -in @('linked-path','modified-bundle','partial-connection','scope-changed') -or $_ -like 'bundle-conflict*'}{'Подключение DeepSeek Harness неполное или его файлы изменены.';break}
  default{if($profileScan){'Не удалось проверить профиль DeepSeek Harness.'}else{'Не удалось изменить подключение DeepSeek Harness.'}}
 }
 return (Tr $message)
}

function Update-DeepSeekSourceSettings {
 $deepSeekSourceAction.Visibility='Visible';$deepSeekSourceAction.IsEnabled=$false
 $deepSeekSourceAction.Content=Tr 'Подключить';$deepSeekSourceAction.Tag=''
 [Windows.Automation.AutomationProperties]::SetName($deepSeekSourceAction,$deepSeekSourceAction.Content+' DeepSeek Harness')
 $deepSeekSourceStatus.Text=Tr 'Установка не подтверждена'
 $deepSeekSourceError.Visibility='Collapsed';$deepSeekSourceError.Text=''
 if(-not $script:deepSeekModulesAvailable -or $null -eq $script:deepSeekController){$deepSeekProfileCombo.IsEnabled=$false;return}
 $controller=$script:deepSeekController
 $names=@($controller.Profiles | ForEach-Object {[string]$_.Name})
 $selected=[string]$deepSeekProfileCombo.SelectedItem
 $changed=($names.Count -ne $deepSeekProfileCombo.Items.Count)
 if(-not $changed){for($index=0;$index -lt $names.Count;$index++){if([string]$deepSeekProfileCombo.Items[$index] -cne $names[$index]){$changed=$true;break}}}
 if($changed){
  $script:updatingDeepSeekControls=$true
  try{
   $deepSeekProfileCombo.Items.Clear()
   foreach($name in $names){[void]$deepSeekProfileCombo.Items.Add($name)}
   if($selected -and $names -ccontains $selected){$deepSeekProfileCombo.SelectedItem=$selected}else{$deepSeekProfileCombo.SelectedIndex=-1;$selected=''}
  }finally{$script:updatingDeepSeekControls=$false}
 }
 $changing=$null -ne $controller.Request -and $controller.Request.Action -ne 'list'
 $deepSeekProfileCombo.IsEnabled=$names.Count -gt 0 -and -not $changing
 $errorCode=if($controller.ActionError){[string]$controller.ActionError}else{[string]$controller.LastError}
 if($errorCode -and $errorCode -ne 'installation-unconfirmed'){
  $deepSeekSourceError.Text=Get-DeepSeekErrorMessage $errorCode;$deepSeekSourceError.Visibility='Visible'
 }
 if($controller.LastError -or -not $controller.Scanned){return}
 if(-not $selected){$deepSeekSourceStatus.Text=Tr 'Выберите профиль';return}
 $profile=@($controller.Profiles | Where-Object {$_.Name -ceq $selected})
 if($profile.Count -ne 1){return}
 $state=[string]$profile[0].State
 $deepSeekSourceStatus.Text=Tr $(if($state -eq 'connected'){'Подключён'}elseif($state -eq 'partial'){'Подключён частично'}elseif($state -eq 'error'){'Нет данных'}else{'Не подключён'})
 if($state -eq 'error'){
  $profileError=if($null -ne $profile[0].PSObject.Properties['Error']){[string]$profile[0].Error}else{'operation-failed'}
  $deepSeekSourceError.Text=Get-DeepSeekErrorMessage $profileError $true;$deepSeekSourceError.Visibility='Visible'
 }elseif($null -eq $controller.Request){
  $deepSeekSourceAction.IsEnabled=$true
  if($state -in @('connected','partial')){$deepSeekSourceAction.Content=Tr 'Отключить';$deepSeekSourceAction.Tag='Remove'}else{$deepSeekSourceAction.Tag='Install'}
 }
 [Windows.Automation.AutomationProperties]::SetName($deepSeekSourceAction,$deepSeekSourceAction.Content+' DeepSeek Harness')
}

function Test-HermesUiProfile($profile) {
 if($null -eq $profile){return $false}
 foreach($property in @('Id','Name','State')){
  if($null -eq $profile.PSObject.Properties[$property]){return $false}
 }
 $name=[string]$profile.Name;$id=[string]$profile.Id
 if($name -cnotmatch '^[a-z0-9][a-z0-9_-]{0,63}$'){return $false}
 if($id -ceq 'root'){return $name -ceq 'default'}
 if($name -in @('default','hermes','test','tmp','root','sudo')){return $false}
 return $id -ceq ('profile:'+$name)
}

function ConvertTo-HermesPowerShellLiteral([string]$value) {
 if([string]::IsNullOrWhiteSpace($value)){return $null}
 $builder=New-Object Text.StringBuilder
 $quotes=@([char]0x0027,[char]0x2018,[char]0x2019,[char]0x201A,[char]0x201B)
 foreach($character in $value.ToCharArray()){
  if([char]::IsControl($character) -or [char]::GetUnicodeCategory($character) -in @([Globalization.UnicodeCategory]::Format,[Globalization.UnicodeCategory]::LineSeparator,[Globalization.UnicodeCategory]::ParagraphSeparator)){return $null}
  [void]$builder.Append($character)
  if($quotes -contains $character){[void]$builder.Append($character)}
 }
 return "'"+$builder.ToString()+"'"
}

function Get-HermesManualCommand($context,$profile,[string]$action) {
 if($null -eq $context -or -not (Test-HermesUiProfile $profile) -or $action -cnotin @('enable','disable')){return $null}
 $paths=@{}
 foreach($property in @('Python','Assets','Home','Project')){
  $entry=$context.PSObject.Properties[$property]
  if($null -eq $entry -or $entry.Value -isnot [string] -or [string]::IsNullOrWhiteSpace($entry.Value) -or
     $entry.Value -notmatch '^(?:[A-Za-z]:[\\/]|[\\/]{2}[^\\/.?][^\\/]*[\\/][^\\/]+(?:[\\/]|$))'){return $null}
  $paths[$property]=[string]$entry.Value
 }
 if($paths.Python.EndsWith('\') -or $paths.Python.EndsWith('/')){return $null}
 # Windows PowerShell 5.1 can corrupt a native argument ending in a slash.
 # A final "." denotes the same directory without a trailing separator.
 foreach($property in @('Home','Project')){
  if($paths[$property].EndsWith('\') -or $paths[$property].EndsWith('/')){$paths[$property]+='.'}
 }
 try{$helper=[IO.Path]::Combine($paths.Assets,'hermes-manager.py')}catch{return $null}
 $literals=@(foreach($value in @($paths.Python,$helper,$paths.Home,$paths.Project,[string]$profile.Name,$action)){
  $literal=ConvertTo-HermesPowerShellLiteral $value
  if($null -eq $literal){return $null}
  $literal
 })
 if($literals.Count -ne 6){return $null}
 return '& '+$literals[0]+' -I -B '+$literals[1]+' '+$literals[2]+' '+$literals[3]+' '+$literals[4]+' '+$literals[5]
}

function Hide-HermesSourceCommands {
 if($hermesSourceCommands.Visibility -ne 'Collapsed'){$hermesSourceCommands.Visibility='Collapsed'}
 if($hermesEnableRun.Text){$hermesEnableRun.Text=''}
 if($hermesDisableRun.Text){$hermesDisableRun.Text=''}
}

function Update-HermesSourceSettings {
 $hermesSourceAction.Content=Tr 'Подготовить';$hermesSourceAction.IsEnabled=$false
 [Windows.Automation.AutomationProperties]::SetName($hermesSourceAction,((Tr 'Подготовить')+' Hermes Agent'))
 $hermesSourceStatus.Text=Tr 'Установка не подтверждена'
 $hermesSourceError.Visibility='Collapsed';$hermesSourceError.Text=''
 if(-not $script:hermesModulesAvailable -or $null -eq $script:hermesController){$hermesProfileCombo.IsEnabled=$false;Hide-HermesSourceCommands;return}
 $controller=$script:hermesController
 $profiles=@($controller.Profiles | Where-Object {Test-HermesUiProfile $_})
 $names=@($profiles | ForEach-Object {[string]$_.Name})
 $selected=[string]$hermesProfileCombo.SelectedItem
 $changed=$names.Count -ne $hermesProfileCombo.Items.Count
 if(-not $changed){for($index=0;$index -lt $names.Count;$index++){if([string]$hermesProfileCombo.Items[$index] -cne $names[$index]){$changed=$true;break}}}
 if($changed){
  $script:updatingHermesControls=$true
  try{
   $hermesProfileCombo.Items.Clear()
   foreach($name in $names){[void]$hermesProfileCombo.Items.Add($name)}
   if($selected -and $names -ccontains $selected){$hermesProfileCombo.SelectedItem=$selected}else{$hermesProfileCombo.SelectedIndex=-1;$selected=''}
  }finally{$script:updatingHermesControls=$false}
 }
 $changing=$null -ne $controller.Request -and ($null -eq $controller.Request.PSObject.Properties['Action'] -or $controller.Request.Action -ne 'list')
 $hermesProfileCombo.IsEnabled=$names.Count -gt 0 -and -not $changing -and -not $controller.LastError
 $errorCode=if($controller.ActionError){[string]$controller.ActionError}else{[string]$controller.LastError}
 if($errorCode -and $errorCode -ne 'installation-unconfirmed'){
  if($controller.LastError){$hermesSourceStatus.Text=Tr 'Нет данных'}
  $hermesSourceError.Text=Tr $(if($controller.ActionError){'Не удалось подготовить плагин Hermes.'}else{'Не удалось проверить профиль Hermes.'})
  $hermesSourceError.Visibility='Visible'
 }elseif($script:hermesCopyError){
  $hermesSourceError.Text=Tr $script:hermesCopyError;$hermesSourceError.Visibility='Visible'
 }
 if($controller.LastError -or -not $controller.Scanned){Hide-HermesSourceCommands;return}
 if(-not $selected){$hermesSourceStatus.Text=Tr 'Выберите профиль';Hide-HermesSourceCommands;return}
 $match=@($profiles | Where-Object {[string]$_.Name -ceq $selected})
 if($match.Count -ne 1){$hermesSourceStatus.Text=Tr 'Нет данных';Hide-HermesSourceCommands;return}
 $profile=$match[0];$name=[string]$profile.Name
 if($changing){$hermesSourceStatus.Text=Tr 'Подготовка';Hide-HermesSourceCommands;return}
 if($profile.State -in @('prepared','absent')){
  $enable=Get-HermesManualCommand $controller.Context $profile 'enable'
  $disable=Get-HermesManualCommand $controller.Context $profile 'disable'
  if(-not $enable -or -not $disable){
   $hermesSourceStatus.Text=Tr 'Нет данных';$hermesSourceError.Text=Tr 'Не удалось проверить профиль Hermes.';$hermesSourceError.Visibility='Visible';Hide-HermesSourceCommands;return
  }
 }
 switch([string]$profile.State){
  'prepared' {
   if($null -eq $profile.PSObject.Properties['Enabled'] -or $profile.Enabled -isnot [bool]){
    $hermesSourceStatus.Text=Tr 'Нет данных';$hermesSourceError.Text=Tr 'Не удалось проверить профиль Hermes.';$hermesSourceError.Visibility='Visible';Hide-HermesSourceCommands;return
   }
   $hermesSourceStatus.Text=Tr $(if($profile.Enabled){'Включён локально'}else{'Отключён локально'})
   if($hermesEnableRun.Text -cne $enable){$hermesEnableRun.Text=$enable}
   if($hermesDisableRun.Text -cne $disable){$hermesDisableRun.Text=$disable}
   if($hermesSourceCommands.Visibility -ne 'Visible'){$hermesSourceCommands.Visibility='Visible'}
  }
  'absent' {$hermesSourceStatus.Text=Tr 'Не подготовлен';$hermesSourceAction.IsEnabled=$null -eq $controller.Request;Hide-HermesSourceCommands}
  default {$hermesSourceStatus.Text=Tr 'Нет данных';$hermesSourceError.Text=Tr 'Не удалось проверить профиль Hermes.';$hermesSourceError.Visibility='Visible';Hide-HermesSourceCommands}
 }
}

function Apply-Theme([string]$mode,[bool]$persist) {
 $resolved=if($mode -eq "system"){Windows-Theme}else{$mode}
 $script:themeMode=$mode; $script:resolvedTheme=$resolved
 if($resolved -eq "light"){
  $script:palette=@{Surface="#F6F6F6";Raised="#FFFFFF";TooltipSurface="#ECECEC";TooltipBorder="#CDCDCD";Border="#D7D7D7";Primary="#1F1F1F";Secondary="#575757";Muted="#707070";Hover="#EAEAEA";Pressed="#DFDFDF";Divider="#E2E2E2";Track="#D8D8D8";Scroll="#B3B3B3";ScrollHover="#8F8F8F";CardBorder="#DADADA";Activity="#707070";Done="#707070";Pending="#4F4F4F";Critical="#C42B1C"}
 }else{
  $script:palette=@{Surface="#202020";Raised="#282828";TooltipSurface="#171717";TooltipBorder="#3D3D3D";Border="#414141";Primary="#F1F1F1";Secondary="#ACACAC";Muted="#989898";Hover="#333333";Pressed="#3B3B3B";Divider="#343434";Track="#3A3A3A";Scroll="#555555";ScrollHover="#747474";CardBorder="#474747";Activity="#989898";Done="#989898";Pending="#B8B8B8";Critical="#FF99A4"}
 }
 $resources=@{Surface=$script:palette.Surface;SurfaceRaised=$script:palette.Raised;TooltipSurface=$script:palette.TooltipSurface;TooltipBorder=$script:palette.TooltipBorder;Border=$script:palette.Border;TextPrimary=$script:palette.Primary;TextSecondary=$script:palette.Secondary;TextMuted=$script:palette.Muted;SurfaceHover=$script:palette.Hover;SurfacePressed=$script:palette.Pressed;Divider=$script:palette.Divider;Track=$script:palette.Track;ScrollThumbBrush=$script:palette.Scroll;ScrollThumbHoverBrush=$script:palette.ScrollHover}
 foreach($key in $resources.Keys){$window.Resources[$key]=Brush $resources[$key]}
 if($persist){[void](Save-ThemeMode $mode)}
 Update-ThemeButtons
 Update-SettingsButtonName
 $script:fingerprint=""
}

function Refresh-SystemTheme {
 if($script:themeMode -eq "system"){
  $resolved=Windows-Theme
  if($resolved -ne $script:resolvedTheme){Apply-Theme "system" $false}
 }
}

function Lock-State([string]$path) {
 try {
  # Only inspect the directory entry. Opening this file without write sharing
  # can prevent Codex from acquiring its writer lock.
  $attributes=[IO.File]::GetAttributes($path)
  if(($attributes -band ([IO.FileAttributes]::Directory -bor [IO.FileAttributes]::ReparsePoint)) -ne 0){return "unavailable"}
  return "present"
 } catch {
  $exception=$_.Exception
  while($null -ne $exception.InnerException){$exception=$exception.InnerException}
  if($exception -is [IO.FileNotFoundException] -or $exception -is [IO.DirectoryNotFoundException]){return "missing"}
  return "unavailable"
 }
}

function Find-PriorLifecycle([string]$path,[string]$id='') {
 $stream=[IO.File]::Open($path,[IO.FileMode]::Open,[IO.FileAccess]::Read,([IO.FileShare]::ReadWrite -bor [IO.FileShare]::Delete))
 try {
  $position=$stream.Length;$buffer=New-Object byte[] 262144;$carry='';$discardPartial=$false
  $minimum=[Math]::Max([long]0,$position-[long]8388608)
  $terminals=New-Object 'Collections.Generic.List[object]'
  while($position -gt $minimum){
   $count=[int][Math]::Min([long]$buffer.Length,$position-$minimum);$position-=$count
   [void]$stream.Seek($position,[IO.SeekOrigin]::Begin)
   $read=0
   while($read -lt $count){$n=$stream.Read($buffer,$read,$count-$read);if($n -le 0){throw 'Unable to read Codex session history.'};$read+=$n}
   $text=[Text.Encoding]::UTF8.GetString($buffer,0,$read)
   if(-not $discardPartial){$text+=$carry}
   $lines=$text.Split([char]10)
   if($lines.Length -eq 1 -and $position -gt 0){
    if($discardPartial){$carry=''}elseif($text.Length -gt 1048576){$carry='';$discardPartial=$true}else{$carry=$text}
    continue
   }
   $last=$lines.Length-1
   if($discardPartial){$last--;$discardPartial=$false}
   $first=if($position -eq 0){0}else{1}
   for($i=$last;$i -ge $first;$i--){
    $line=$lines[$i]
    if($line.Length -gt 1048576 -or $line -notmatch '"event_msg"' -or $line -notmatch '"(task_started|turn_started|task_complete|turn_complete|turn_aborted)"'){continue}
    try{$record=$line|ConvertFrom-Json -ErrorAction Stop}catch{continue}
    if($null -eq $record.PSObject.Properties['type'] -or [string]$record.type -ne 'event_msg' -or $null -eq $record.PSObject.Properties['payload']){continue}
    $payload=$record.payload
    if($null -eq $payload -or $null -eq $payload.PSObject.Properties['type']){continue}
    $type=[string]$payload.type
    if($type -notin @('task_started','turn_started','task_complete','turn_complete','turn_aborted')){continue}
    $eventThread=if($null -ne $payload.PSObject.Properties['thread_id']){[string]$payload.thread_id}else{''}
    if($eventThread -and $id -and -not [string]::Equals($eventThread,$id,[StringComparison]::OrdinalIgnoreCase)){return $null}
    $turn=if($null -ne $payload.PSObject.Properties['turn_id']){[string]$payload.turn_id}else{''}
    if($type -in @('task_started','turn_started')){
     $raw=if($null -ne $record.PSObject.Properties['timestamp']){[string]$record.timestamp}else{''}
     $timestamp=[DateTime]::MinValue
     if($null -ne $record.PSObject.Properties['timestamp']){
      $value=$record.timestamp
      if($value -is [DateTime]){$timestamp=$value.ToUniversalTime()}
      elseif($value -is [DateTimeOffset]){$timestamp=$value.UtcDateTime}
      elseif($null -ne $value -and [DateTime]::TryParse([string]$value,[Globalization.CultureInfo]::InvariantCulture,[Globalization.DateTimeStyles]::RoundtripKind,[ref]$timestamp)){$timestamp=$timestamp.ToUniversalTime()}
     }
     $lifecycle='task_started'
     foreach($terminal in $terminals){
      if(-not $turn -or -not $terminal.TurnId){return $null}
      if($turn -eq $terminal.TurnId){$lifecycle=$terminal.Lifecycle;break}
     }
     $key=if($turn){'turn:'+$turn}elseif($raw){'time:'+$raw}else{''}
     return [PSCustomObject]@{Lifecycle=$lifecycle;TurnId=$turn;LastEventUtc=$timestamp;StartKey=$key;StartedUtc=$timestamp}
    }
    if($terminals.Count -ge 1024){return $null}
    $terminals.Add([PSCustomObject]@{Lifecycle=$(if($type -eq 'turn_aborted'){'turn_aborted'}else{'task_complete'});TurnId=$turn})
   }
   if($position -gt 0){
    $carry=$lines[0]
    if($carry.Length -gt 1048576){$carry='';$discardPartial=$true}
   }
  }
  # A terminal without its matching start cannot establish the current turn.
  return $null
 } finally {$stream.Dispose()}
}

function Thread-State([string]$id,[bool]$AllowPriorWithoutLock=$false,[bool]$DeferPriorScan=$false) {
 if($id -notmatch '^[A-Za-z0-9_-]{1,128}$'){return [PSCustomObject]@{State="unknown";HasStartMarker=$false;UpdatedUtc=[DateTime]::MinValue;StartKey="";StartedUtc=[DateTime]::MinValue}}
 $path = Session-File $id
 if (-not $path -or -not (Test-Path -LiteralPath $path)) { return [PSCustomObject]@{State="unknown";HasStartMarker=$false;UpdatedUtc=[DateTime]::MinValue;StartKey="";StartedUtc=[DateTime]::MinValue} }
 $file=Get-Item -LiteralPath $path
 $cached=if($script:lifecycleState.ContainsKey($path)){$script:lifecycleState[$path]}else{$null}
 if($null -ne $cached -and [long]$cached.Length -eq [long]$file.Length -and [long]$cached.Stamp -eq $file.LastWriteTimeUtc.Ticks){
  $lifecycle=[string]$cached.Lifecycle
  $lastEventUtc=[DateTime]$cached.LastEventUtc
  $startKey=if($null -ne $cached.PSObject.Properties["StartKey"]){[string]$cached.StartKey}else{""}
  $startedUtc=if($null -ne $cached.PSObject.Properties["StartedUtc"]){[DateTime]$cached.StartedUtc}else{[DateTime]::MinValue}
   $completedStartKeys=if($null -ne $cached.PSObject.Properties['CompletedStartKeys']){@($cached.CompletedStartKeys)}else{@()}
   $startObservedInTail=$null -ne $cached.PSObject.Properties['StartObservedInTail'] -and [bool]$cached.StartObservedInTail
 }else{
  $tailLimit=2097152
  $tail=Read-TailText $path $tailLimit $true
  $seed=$null
  if($null -ne $cached -and $cached.Lifecycle -in @('task_started','task_complete','turn_aborted') -and
     $null -ne $cached.PSObject.Properties['TurnId'] -and [long]$file.Length -ge [long]$cached.Length -and
     ([long]$file.Length-[long]$cached.Length) -le $tailLimit -and $file.LastWriteTimeUtc.Ticks -ge [long]$cached.Stamp){$seed=$cached}
  $scannedPrior=($null -ne $cached -and $null -ne $cached.PSObject.Properties['PriorScanComplete'] -and $cached.PriorScanComplete -and
   [long]$file.Length -ge [long]$cached.Length -and ([long]$file.Length-[long]$cached.Length) -le $tailLimit -and
   $file.LastWriteTimeUtc.Ticks -ge [long]$cached.Stamp)
  $parseTail={param($text,$initial)
   $lifecycle=if($initial){[string]$initial.Lifecycle}else{''}
   $turnId=if($initial){[string]$initial.TurnId}else{''}
   $startKey=if($initial){[string]$initial.StartKey}else{''}
   $startedUtc=if($initial){[DateTime]$initial.StartedUtc}else{[DateTime]::MinValue}
   $lastEventUtc=if($initial){[DateTime]$initial.LastEventUtc}else{[DateTime]::MinValue}
    $completedStartKeys=New-Object 'Collections.Generic.List[string]';$seenCompleted=@{}
    if($initial -and $null -ne $initial.PSObject.Properties['CompletedStartKeys']){
     foreach($key in @($initial.CompletedStartKeys)){if($key -and -not $seenCompleted.ContainsKey([string]$key)){$completedStartKeys.Add([string]$key);$seenCompleted[[string]$key]=$true}}
    }
   $latestTailEventUtc=[DateTime]::MinValue;$sawStart=$false
   foreach($line in ($text -split "`r?`n")){
   if($line.Length -gt 1048576 -or $line -notmatch '"event_msg"'){continue}
   try{$record=$line|ConvertFrom-Json -ErrorAction Stop}catch{continue}
   if($null -eq $record.PSObject.Properties["type"] -or [string]$record.type -ne "event_msg" -or $null -eq $record.PSObject.Properties["payload"]){continue}
   $payload=$record.payload
   if($null -eq $payload -or $null -eq $payload.PSObject.Properties["type"]){continue}
   $eventType=[string]$payload.type
   $eventThread=if($null -ne $payload.PSObject.Properties['thread_id']){[string]$payload.thread_id}else{''}
   if($eventThread -and -not [string]::Equals($eventThread,$id,[StringComparison]::OrdinalIgnoreCase)){
    if($eventType -in @('task_started','turn_started','task_complete','turn_complete','turn_aborted')){
     # An explicitly foreign boundary cannot start or close this session.
     # Drop the cached turn until a later, locally owned start is observed.
     $lifecycle='uncertain_terminal';$turnId='';$startKey='';$startedUtc=[DateTime]::MinValue
     $lastEventUtc=[DateTime]::MinValue;$sawStart=$true
      $completedStartKeys.Clear();$seenCompleted.Clear()
    }
    continue
   }
   $eventTurn=if($null -ne $payload.PSObject.Properties["turn_id"]){[string]$payload.turn_id}else{""}
   $timestampValue=if($null -ne $record.PSObject.Properties["timestamp"]){$record.timestamp}else{$null}
   $timestamp=[DateTime]::MinValue
   if($timestampValue -is [DateTime]){$timestamp=$timestampValue.ToUniversalTime()}
   elseif($timestampValue -is [DateTimeOffset]){$timestamp=$timestampValue.UtcDateTime}
   elseif($null -ne $timestampValue -and [DateTime]::TryParse([string]$timestampValue,[Globalization.CultureInfo]::InvariantCulture,[Globalization.DateTimeStyles]::RoundtripKind,[ref]$timestamp)){$timestamp=$timestamp.ToUniversalTime()}
   if($timestamp -gt $latestTailEventUtc){$latestTailEventUtc=$timestamp}
   if($eventType -in @("task_started","turn_started")){
    $sawStart=$true
    $lifecycle="task_started";$turnId=$eventTurn;$lastEventUtc=[DateTime]::MinValue
    $rawStart=if($null -ne $record.PSObject.Properties["timestamp"]){[string]$record.timestamp}else{""}
    $startKey=if($eventTurn){"turn:"+$eventTurn}elseif($rawStart){"time:"+$rawStart}else{""}
   }
   elseif($eventType -notin @("task_complete","turn_complete","turn_aborted") -and $lifecycle -ne "task_started"){continue}
   if($turnId -and $eventTurn -and $eventTurn -ne $turnId){continue}
   if($eventType -in @("task_complete","turn_complete","turn_aborted")){
    # A terminal without a matching turn ID cannot close an observed turn.
    if(-not $turnId -or -not $eventTurn){$lifecycle="uncertain_terminal";continue}
     if($lifecycle -eq "task_started"){
      if($startKey -and -not $seenCompleted.ContainsKey($startKey) -and $completedStartKeys.Count -lt 1024){$completedStartKeys.Add($startKey);$seenCompleted[$startKey]=$true}
      $lifecycle=if($eventType -eq "turn_aborted"){"turn_aborted"}else{"task_complete"}
     }
    continue
   }
   if($eventType -in @("task_started","turn_started")){$startedUtc=$timestamp}
   if($timestamp -gt $lastEventUtc){$lastEventUtc=$timestamp}
   }
   return [PSCustomObject]@{Lifecycle=$lifecycle;TurnId=$turnId;LastEventUtc=$lastEventUtc;StartKey=$startKey;StartedUtc=$startedUtc;CompletedStartKeys=$completedStartKeys.ToArray();LatestTailEventUtc=$latestTailEventUtc;SawStart=$sawStart}
  }
  $parsed=& $parseTail $tail $seed
  if(-not $DeferPriorScan -and $null -eq $seed -and -not $scannedPrior -and -not $parsed.SawStart -and [long]$file.Length -gt $tailLimit){
   $priorLock=Lock-State (Join-Path $lockDirectory "$id.lock")
   if($priorLock -eq 'unavailable'){throw 'Codex session lock cannot be checked.'}
   if($priorLock -eq 'present' -or $AllowPriorWithoutLock){
    $prior=Find-PriorLifecycle $path $id
    $scannedPrior=$true
    if($null -ne $prior){$parsed=& $parseTail $tail $prior}
   }
  }
  $lifecycle=[string]$parsed.Lifecycle;$turnId=[string]$parsed.TurnId;$lastEventUtc=[DateTime]$parsed.LastEventUtc
   $startKey=[string]$parsed.StartKey;$startedUtc=[DateTime]$parsed.StartedUtc;$completedStartKeys=@($parsed.CompletedStartKeys);$startObservedInTail=[bool]$parsed.SawStart
   $script:lifecycleState[$path]=[PSCustomObject]@{Length=[long]$file.Length;Stamp=$file.LastWriteTimeUtc.Ticks;Lifecycle=$lifecycle;TurnId=$turnId;LastEventUtc=$lastEventUtc;StartKey=$startKey;StartedUtc=$startedUtc;CompletedStartKeys=$completedStartKeys;StartObservedInTail=$startObservedInTail;PriorScanComplete=$scannedPrior}
 }
 $hasStart=$lifecycle -eq "task_started"
 $lock=if($hasStart){Lock-State (Join-Path $lockDirectory "$id.lock")}else{"missing"}
 if($lock -eq "unavailable"){throw "Codex session lock cannot be checked."}
 $state=if($lifecycle -eq "task_complete"){"completed"}elseif($lifecycle -eq "turn_aborted"){"interrupted"}else{"unknown"}
  return [PSCustomObject]@{State=$state;HasStartMarker=$hasStart;AmbiguousTerminal=($lifecycle -eq 'uncertain_terminal');UpdatedUtc=$file.LastWriteTimeUtc;ObservedLength=[long]$file.Length;ObservedStamp=[long]$file.LastWriteTimeUtc.Ticks;StartKey=$startKey;StartedUtc=$startedUtc;CompletedStartKeys=$completedStartKeys;StartObservedInTail=$startObservedInTail;LockState=$lock}
}

function Codex-Uncertain([string]$id,$threadState) {
 if($threadState.State -eq "active"){$script:observedCodex[$id]=$true}
 elseif($threadState.State -in @("completed","interrupted")){[void]$script:observedCodex.Remove($id)}
 elseif($threadState.State -eq "unknown" -and $threadState.HasStartMarker -and
   (($null -ne $threadState.PSObject.Properties['LockState'] -and $threadState.LockState -eq 'present') -or $threadState.UpdatedUtc -ge $script:monitorStartedUtc)){$script:observedCodex[$id]=$true}
 return ($threadState.State -eq "unknown" -and $script:observedCodex.ContainsKey($id))
}

function Update-CodexRolloutPaths($snapshot,$sessions) {
 $next=@{};$paths=Prop $snapshot 'Paths'
 if($null -ne $paths){foreach($session in $sessions){
  $id=[string](Prop $session 'id' '')
  if($id -and $paths.ContainsKey($id)){$next[$id]=[string]$paths[$id]}
 }}
 foreach($id in @($next.Keys)){
  $new=[string]$next[$id];$old=if($script:codexRolloutPaths.ContainsKey($id)){[string]$script:codexRolloutPaths[$id]}else{''}
  if([string]::Equals($old,$new,[StringComparison]::OrdinalIgnoreCase)){continue}
  $cache=$script:sessionDiscovery
  [Threading.Monitor]::Enter($cache.Gate)
  try{
   $cached=if($cache.Files.ContainsKey($id)){[string]$cache.Files[$id]}else{''}
   if($cached -and -not [string]::Equals($cached,$new,[StringComparison]::OrdinalIgnoreCase)){
    [void]$cache.Files.Remove($id);[void]$cache.DatedMisses.Remove($id);[void]$cache.RolloutMisses.Remove($id)
    [void]$script:lifecycleState.Remove($cached);[void]$script:planCache.Remove($cached)
   }
  }finally{[Threading.Monitor]::Exit($cache.Gate)}
  if($script:unindexedPaths.ContainsKey($id) -and -not [string]::Equals([string]$script:unindexedPaths[$id],$new,[StringComparison]::OrdinalIgnoreCase)){
   $prior=[string]$script:unindexedPaths[$id];[void]$script:unindexedPaths.Remove($id)
   [void]$script:lifecycleState.Remove($prior);[void]$script:planCache.Remove($prior)
  }
  $watches=Get-Variable -Scope Script -Name unindexedWatch -ErrorAction SilentlyContinue
  if($null -ne $watches -and $null -ne $watches.Value -and $watches.Value.ContainsKey($id) -and
     -not [string]::Equals([string]$watches.Value[$id].Path,$new,[StringComparison]::OrdinalIgnoreCase)){
   [void]$watches.Value.Remove($id)
  }
  if($old -and -not [string]::Equals($old,$new,[StringComparison]::OrdinalIgnoreCase)){
   [void]$script:lifecycleState.Remove($old);[void]$script:planCache.Remove($old)
  }
  if($script:codexObservedStarts.ContainsKey($id) -and
     -not [string]::Equals([string]$script:codexObservedStarts[$id].Path,$new,[StringComparison]::OrdinalIgnoreCase)){
   [void]$script:codexObservedStarts.Remove($id);[void]$script:codexTerminalChecks.Remove($id)
   [void]$script:observedCodex.Remove($id);[void]$script:planConfirmations.Remove($id)
  }
 }
 $script:codexRolloutPaths=$next;$script:codexRolloutSnapshot=$snapshot
}

# A proof covers a sampled complete prefix. Permit a later suffix only when
# it consists entirely of verified token-count events, which cannot change the
# task turn, terminal state or the most recent user-facing activity.
function Test-CodexBenignTokenSuffix([string]$path,[string]$id,[string]$identity,$proof) {
 $first=$null;$second=$null;$extra=$null;$extraCheck=$null
 try{
  $start=[long](Prop $proof 'FileLength' -1);$digest=[string](Prop $proof 'AnchorDigest' '')
  $tailLength=[long](Prop $proof 'TailLength' 0);$tailDigest=[string](Prop $proof 'TailDigest' '')
  $turn=[string](Prop $proof 'TurnId' '')
  if($start -le 0 -or -not $turn -or $digest -cnotmatch '^[0-9A-F]{64}$' -or
     $tailLength -ne [Math]::Min([long]8388608,$start) -or $tailDigest -cnotmatch '^[0-9A-F]{64}$' -or
     [AITaskMonitor.CodexObservation.CodexRecentEventObserver]::CaptureHeaderIdentity($path,$id) -cne $identity){return $false}
  $sharing=[IO.FileShare]::ReadWrite -bor [IO.FileShare]::Delete
  $stream=[IO.File]::Open($path,[IO.FileMode]::Open,[IO.FileAccess]::Read,$sharing)
  try{
   $end=[long]$stream.Length
   if($end -lt $start -or $end-$start -gt 2097152){return $false}
   $anchor=[byte[]]::new([int][Math]::Min([long]256,$start))
   [void]$stream.Seek($start-$anchor.Length,[IO.SeekOrigin]::Begin);$read=0
   while($read -lt $anchor.Length){$n=$stream.Read($anchor,$read,$anchor.Length-$read);if($n -le 0){return $false};$read+=$n}
   $hash=[Security.Cryptography.SHA256]::Create()
   try{if([BitConverter]::ToString($hash.ComputeHash($anchor)).Replace('-','') -cne $digest){return $false}}finally{$hash.Dispose()}
   # Recheck the entire proven tail on both sides of the suffix read. Hash
   # incrementally so this check does not allocate another pair of 8 MiB buffers.
   $tailMatches={
    $tailHash=[Security.Cryptography.SHA256]::Create();$block=[byte[]]::new(65536)
    try{
     [void]$stream.Seek($start-$tailLength,[IO.SeekOrigin]::Begin);$remaining=$tailLength
     while($remaining -gt 0){
      $n=$stream.Read($block,0,[int][Math]::Min([long]$block.Length,$remaining));if($n -le 0){return $false}
      [void]$tailHash.TransformBlock($block,0,$n,$block,0);$remaining-=$n
     }
     [void]$tailHash.TransformFinalBlock([byte[]]::new(0),0,0)
     return [BitConverter]::ToString($tailHash.Hash).Replace('-','') -ceq $tailDigest
    }finally{[Array]::Clear($block,0,$block.Length);$tailHash.Dispose()}
   }
   if(-not (& $tailMatches)){return $false}
   $first=[byte[]]::new([int]($end-$start));$second=[byte[]]::new($first.Length)
   foreach($buffer in @($first,$second)){
    [void]$stream.Seek($start,[IO.SeekOrigin]::Begin);$read=0
    while($read -lt $buffer.Length){$n=$stream.Read($buffer,$read,$buffer.Length-$read);if($n -le 0){return $false};$read+=$n}
   }
   $hash=[Security.Cryptography.SHA256]::Create()
   try{
    if([Convert]::ToBase64String($hash.ComputeHash($first)) -cne [Convert]::ToBase64String($hash.ComputeHash($second))){return $false}
   }finally{$hash.Dispose()}
   $tokensOnly={
    param([byte[]]$bytes)
    if($bytes.Length -eq 0){return $true}
    if($bytes[$bytes.Length-1] -ne 10){return $false}
    $text=[Text.UTF8Encoding]::new($false,$true).GetString($bytes)
    $lines=@($text -split "`n")
    for($index=0;$index -lt $lines.Count-1;$index++){
     $line=$lines[$index].TrimEnd([char]13);if(-not $line){return $false}
     if(-not [AITaskMonitor.CodexObservation.CodexRecentEventObserver]::IsUnambiguousJsonObject($line)){return $false}
     $event=ConvertFrom-Json -InputObject $line -ErrorAction Stop;$payload=Prop $event 'payload'
     if([string](Prop $event 'type' '') -cne 'event_msg' -or [string](Prop $payload 'type' '') -cne 'token_count'){return $false}
     if(($null -ne $payload.PSObject.Properties['thread_id'] -and (Prop $payload 'thread_id') -isnot [string]) -or
        ($null -ne $payload.PSObject.Properties['turn_id'] -and (Prop $payload 'turn_id') -isnot [string])){return $false}
     $thread=[string](Prop $payload 'thread_id' '');$eventTurn=[string](Prop $payload 'turn_id' '')
     if(($thread -and $thread -cne $id) -or ($eventTurn -and $eventTurn -cne $turn)){return $false}
    }
    return $true
   }
   if(-not (& $tokensOnly $first) -or -not (& $tailMatches)){return $false}
   # The writer may append while the proven tail is being hashed. Reconcile
   # a bounded number of complete token-only suffixes without restarting the
   # expensive tail check on every normal token update.
   for($pass=0;$pass -lt 4;$pass++){
    $latest=[long]$stream.Length
    if($latest -lt $end -or $latest-$start -gt 2097152){return $false}
    if($latest -eq $end){
     if([AITaskMonitor.CodexObservation.CodexRecentEventObserver]::CaptureHeaderIdentity($path,$id) -cne $identity){return $false}
     if([long]$stream.Length -ne $end){continue}
     return $true
    }
    $extra=[byte[]]::new([int]($latest-$end));$extraCheck=[byte[]]::new($extra.Length)
    foreach($buffer in @($extra,$extraCheck)){
     [void]$stream.Seek($end,[IO.SeekOrigin]::Begin);$read=0
     while($read -lt $buffer.Length){$n=$stream.Read($buffer,$read,$buffer.Length-$read);if($n -le 0){return $false};$read+=$n}
    }
    $hash=[Security.Cryptography.SHA256]::Create()
    try{
     if([Convert]::ToBase64String($hash.ComputeHash($extra)) -cne [Convert]::ToBase64String($hash.ComputeHash($extraCheck))){return $false}
    }finally{$hash.Dispose()}
    if(-not (& $tokensOnly $extra)){return $false}
    [Array]::Clear($extra,0,$extra.Length);[Array]::Clear($extraCheck,0,$extraCheck.Length)
    $extra=$null;$extraCheck=$null;$end=$latest
   }
   return $false
  }finally{$stream.Dispose()}
 }catch{return $false}
 finally{
  if($null -ne $first){[Array]::Clear($first,0,$first.Length)}
  if($null -ne $second){[Array]::Clear($second,0,$second.Length)}
  if($null -ne $extra){[Array]::Clear($extra,0,$extra.Length)}
  if($null -ne $extraCheck){[Array]::Clear($extraCheck,0,$extraCheck.Length)}
 }
}

function Confirm-CodexTerminal([string]$id,$state,[string]$path,[string]$identity='',[bool]$AllowCompletedSequence=$false) {
 if([string](Prop $state 'State' '') -notin @('completed','interrupted')){return $false}
 $reader=Get-Variable -Scope Script -Name codexRolloutReader -ErrorAction SilentlyContinue
 if($null -eq $reader){return $true}
 if($null -eq $reader.Value -or -not $script:codexRolloutPaths.ContainsKey($id) -or
    -not [string]::Equals([string]$script:codexRolloutPaths[$id],$path,[StringComparison]::OrdinalIgnoreCase) -or
    -not $state.StartKey -or -not $identity){return $false}
 $confirmedTerminalSuffix={
  if(-not ([string]$state.StartKey).StartsWith('turn:',[StringComparison]::Ordinal)){return $false}
  $observer=Get-Variable -Scope Script -Name codexRecentEventObserver -ErrorAction SilentlyContinue
  if($null -eq $observer -or $null -eq $observer.Value){return $false}
  try{
   $prior=$observer.Value.LongLifecycle($id,$path,$identity)
   if(-not [bool](Prop $prior 'Ready' $false)){return $false}
   $advanced=$observer.Value.AdvanceLongSnapshot($id,$path,$identity,$prior)
   $expected=if([string](Prop $state 'State' '') -ceq 'interrupted'){'turn_aborted'}else{'task_complete'}
   if(-not [bool](Prop $advanced 'Ready' $false) -or [string](Prop $advanced 'IdentityToken' '') -cne $identity -or
      [string](Prop $advanced 'Lifecycle' '') -cne $expected -or
      ('turn:'+[string](Prop $advanced 'TurnId' '')) -cne [string]$state.StartKey){return $false}
   return (Test-CodexBenignTokenSuffix $path $id $identity $advanced)
  }catch{return $false}
 }
 try{
  if([AITaskMonitor.CodexObservation.CodexRecentEventObserver]::CaptureHeaderIdentity($path,$id) -cne $identity){return $false}
  $current=Get-Item -LiteralPath $path -ErrorAction Stop
  if([long]$current.Length -ne [long](Prop $state 'ObservedLength' -1) -or
     [long]$current.LastWriteTimeUtc.Ticks -ne [long](Prop $state 'ObservedStamp' 0)){
   if(-not (& $confirmedTerminalSuffix)){return $false}
  }
 }catch{return $false}
 if($script:codexObservedStarts.ContainsKey($id)){
  $start=$script:codexObservedStarts[$id]
  if(-not [string]::Equals([string]$start.Path,$path,[StringComparison]::OrdinalIgnoreCase) -or
     [string](Prop $start 'Identity' '') -cne $identity){return $false}
  if([string]$start.StartKey -cne [string]$state.StartKey){
   # A skipped turn can be advanced only when the journal proves the old end
   # and an immutable observed prefix connects it to this newer terminal.
   if(-not $AllowCompletedSequence -or -not [string]$start.StartKey -or
      @((Prop $state 'CompletedStartKeys' @())) -cnotcontains [string]$start.StartKey -or
      -not [bool](Prop $start 'HasLiveObservation' $false)){return $false}
   $digest=[string](Prop $start 'PrefixDigest' '');$length=[long](Prop $start 'PrefixLength' 0)
   $prefixReader=Get-Variable -Scope Script -Name codexRecentEventObserver -ErrorAction SilentlyContinue
   if($length -le 0 -or $null -eq $prefixReader -or $null -eq $prefixReader.Value){return $false}
   try{
    if(-not $digest){
     $baseline=$prefixReader.Value.LifecyclePrefix($id,$path,$identity,$length,
      [long](Prop $start 'PrefixVersionLength' -1),[long](Prop $start 'PrefixVersionStamp' 0),$true)
     if(-not [bool](Prop $baseline 'Ready' $false) -or -not [string](Prop $baseline 'Digest' '')){return $false}
     $digest=[string]$baseline.Digest;$start.PrefixDigest=$digest
    }
    $currentLength=[long](Prop $state 'ObservedLength' -1);$currentStamp=[long](Prop $state 'ObservedStamp' 0)
    if([string](Prop $start 'TerminalProofKey' '') -cne [string]$state.StartKey){
     $start.TerminalProofKey=[string]$state.StartKey;$start.TerminalVersionLength=$currentLength;$start.TerminalVersionStamp=$currentStamp
    }
    $verifiedPrefix=$prefixReader.Value.LifecyclePrefix($id,$path,$identity,$length,
     [long]$start.TerminalVersionLength,[long]$start.TerminalVersionStamp,$true)
    if([bool](Prop $verifiedPrefix 'Invalid' $false) -and
       ($currentLength -ne [long]$start.TerminalVersionLength -or $currentStamp -ne [long]$start.TerminalVersionStamp)){
     $start.TerminalVersionLength=$currentLength;$start.TerminalVersionStamp=$currentStamp
     $verifiedPrefix=$prefixReader.Value.LifecyclePrefix($id,$path,$identity,$length,$currentLength,$currentStamp,$true)
    }
    if(-not [bool](Prop $verifiedPrefix 'Ready' $false) -or [string](Prop $verifiedPrefix 'Digest' '') -cne $digest){return $false}
    if([long](Prop $verifiedPrefix 'ValidatedLength' -1) -ne $currentLength -or
       [long](Prop $verifiedPrefix 'ValidatedWriteTicks' 0) -ne $currentStamp){
     $start.TerminalVersionLength=$currentLength;$start.TerminalVersionStamp=$currentStamp
     [void]$prefixReader.Value.LifecyclePrefix($id,$path,$identity,$length,$currentLength,$currentStamp,$true)
     return $false
    }
   }catch{return $false}
   $script:codexObservedStarts[$id]=[PSCustomObject]@{Path=$path;StartKey=[string]$state.StartKey;Identity=$identity;
    HasLiveObservation=[bool](Prop $start 'HasLiveObservation' $false);PrefixLength=[long](Prop $start 'PrefixLength' 0);PrefixDigest=[string](Prop $start 'PrefixDigest' '');
    PrefixVersionLength=[long](Prop $start 'PrefixVersionLength' 0);PrefixVersionStamp=[long](Prop $start 'PrefixVersionStamp' 0);
    TerminalProofKey='';TerminalVersionLength=[long]0;TerminalVersionStamp=[long]0}
   [void]$script:codexTerminalChecks.Remove($id)
  }
 }else{
  # On a cold start the matching start and terminal may already be in the
  # verified rollout. A subsequent database lookup is still required below.
  $script:codexObservedStarts[$id]=[PSCustomObject]@{Path=$path;StartKey=[string]$state.StartKey;Identity=$identity}
 }
 $check=if($script:codexTerminalChecks.ContainsKey($id)){$script:codexTerminalChecks[$id]}else{$null}
 if($null -eq $check -or -not [string]::Equals([string]$check.Path,$path,[StringComparison]::OrdinalIgnoreCase) -or
    [string]$check.StartKey -cne [string]$state.StartKey){
  $check=[PSCustomObject]@{Path=$path;StartKey=[string]$state.StartKey;After=[Diagnostics.Stopwatch]::GetTimestamp()}
  $script:codexTerminalChecks[$id]=$check
 }
 $checked=Prop $script:codexRolloutSnapshot 'CheckedTicks'
 if($null -ne $checked -and $checked.ContainsKey($id) -and [long]$checked[$id] -gt [long]$check.After){
  try{
   $current=Get-Item -LiteralPath $path -ErrorAction Stop
   if([long]$current.Length -eq [long](Prop $state 'ObservedLength' -1) -and [long]$current.LastWriteTimeUtc.Ticks -eq [long](Prop $state 'ObservedStamp' 0) -and
      [AITaskMonitor.CodexObservation.CodexRecentEventObserver]::CaptureHeaderIdentity($path,$id) -ceq $identity){
    $settled=[IO.FileInfo]::new($path)
    if([long]$settled.Length -eq [long]$current.Length -and $settled.LastWriteTimeUtc.Ticks -eq $current.LastWriteTimeUtc.Ticks){return $true}
   }
  }catch{}
  if(& $confirmedTerminalSuffix){return $true}
  return $false
 }
 $reader.Value.RefreshSoon($id)
 return $false
}

function Session-File([string]$id) {
 $rollouts=Get-Variable -Scope Script -Name codexRolloutPaths -ErrorAction SilentlyContinue
 if($null -ne $rollouts -and $null -ne $rollouts.Value -and $rollouts.Value.ContainsKey($id)){
  return [string]$rollouts.Value[$id]
 }
 $cache=$script:sessionDiscovery
 [Threading.Monitor]::Enter($cache.Gate)
 try {
  $markActivity={
   $cache.RetrySeconds=5
   $cache.HotUntilTicks=[Diagnostics.Stopwatch]::GetTimestamp()+([long][Diagnostics.Stopwatch]::Frequency * 30)
  }
  $fileAvailable={param([string]$candidate)
   try {
    $attributes=[IO.File]::GetAttributes($candidate)
    if (($attributes -band [IO.FileAttributes]::Directory) -ne 0) { throw 'Not a session file.' }
    return $true
   } catch {
    $exception=$_.Exception
    while($null -ne $exception.InnerException){$exception=$exception.InnerException}
    if($exception -is [IO.FileNotFoundException] -or $exception -is [IO.DirectoryNotFoundException]){return $false}
    throw 'Codex session file cannot be read.'
   }
  }
  $unindexed=Get-Variable -Scope Script -Name 'unindexedPaths' -ErrorAction SilentlyContinue
  if($null -ne $unindexed -and $null -ne $unindexed.Value -and $unindexed.Value.ContainsKey($id)){
   $candidate=[string]$unindexed.Value[$id]
   try{
    $attributes=[IO.File]::GetAttributes($candidate)
    if(($attributes -band ([IO.FileAttributes]::Directory -bor [IO.FileAttributes]::ReparsePoint)) -ne 0){throw 'Invalid unindexed session file.'}
    return $candidate
   }catch{
    $exception=$_.Exception
    while($null -ne $exception.InnerException){$exception=$exception.InnerException}
    if($exception -is [IO.FileNotFoundException] -or $exception -is [IO.DirectoryNotFoundException]){return ''}
    throw 'Codex session file cannot be read.'
   }
  }
  if ($cache.Files.ContainsKey($id)) {
   $cached=[string]$cache.Files[$id]
   if ($cached -and (& $fileAvailable $cached)) { return $cached }
   [void]$cache.Files.Remove($id)
   [void]$cache.DatedMisses.Remove($id)
   & $markActivity
  }
  if ($script:sessionDates.ContainsKey($id)) {
   $folder = $script:sessionDates[$id]
   $skipDated=$false
   if ($cache.DatedMisses.ContainsKey($id)) {
    $miss=$cache.DatedMisses[$id]
    $age=[Diagnostics.Stopwatch]::GetTimestamp()-[long]$miss.Tick
    if ([string]::Equals([string]$miss.Folder,[string]$folder,[StringComparison]::OrdinalIgnoreCase) -and
        $age -ge 0 -and $age -lt [Diagnostics.Stopwatch]::Frequency) { $skipDated=$true }
    else { [void]$cache.DatedMisses.Remove($id) }
   }
   if (-not $skipDated) {
    try {
     if (Test-Path -LiteralPath $folder -PathType Container -ErrorAction Stop) {
      $datedFile = Get-ChildItem -LiteralPath $folder -File -Filter ("*" + $id + ".jsonl") -ErrorAction Stop | Select-Object -First 1
      if ($null -ne $datedFile) {
       [void]$cache.DatedMisses.Remove($id)
       $cache.Files[$id] = $datedFile.FullName
       & $markActivity
       return $datedFile.FullName
      }
     }
     $cache.DatedMisses[$id]=[PSCustomObject]@{Folder=$folder;Tick=[Diagnostics.Stopwatch]::GetTimestamp()}
    } catch {
     [void]$cache.DatedMisses.Remove($id)
     throw 'Codex session files cannot be read.'
    }
   }
  }
  try {
   $rootAttributes=[IO.File]::GetAttributes($sessionsDirectory)
   if (($rootAttributes -band [IO.FileAttributes]::Directory) -eq 0) { throw 'Not a session directory.' }
  } catch {
   throw 'Codex session files cannot be read.'
  }
  $now=[Diagnostics.Stopwatch]::GetTimestamp()
  if ($cache.Attempted -and $now -lt $cache.LastScanTicks) { $cache.LastScanTicks=$now; $cache.RetrySeconds=5 }
  $interval=[long][Diagnostics.Stopwatch]::Frequency * [Math]::Max(5,[int]$cache.RetrySeconds)
  if (-not $cache.Attempted -or ($now - $cache.LastScanTicks) -ge $interval) {
   $previousAttempt=[bool]$cache.Attempted
   $previousFailure=[bool]$cache.ScanFailed
   $cache.RolloutMisses.Clear()
   try {
    $cache.Rollouts = @([IO.Directory]::EnumerateFiles($sessionsDirectory, "*.jsonl", [IO.SearchOption]::AllDirectories))
    $cache.ScanFailed = $false
    if ($previousFailure) { & $markActivity }
   } catch {
    $cache.Rollouts = $null
    $cache.ScanFailed = $true
   } finally {
    $cache.LastScanTicks = [Diagnostics.Stopwatch]::GetTimestamp()
    $cache.Attempted = $true
    if ($previousAttempt -and $cache.LastScanTicks -ge $cache.HotUntilTicks) {
     $cache.RetrySeconds = [Math]::Min(60,[int]$cache.RetrySeconds * 2)
    }
   }
  }
  if ($cache.ScanFailed) { throw 'Codex session files cannot be read.' }
  if ($cache.RolloutMisses.ContainsKey($id)) { return "" }
  $matched=$false
  foreach ($file in $cache.Rollouts) {
   if ($file.EndsWith($id + ".jsonl", [StringComparison]::OrdinalIgnoreCase)) {
    $matched=$true
    if (& $fileAvailable $file) {
     $path = [string]$file
     $cache.Files[$id] = $path
     & $markActivity
     return $path
    }
   }
  }
  if (-not $matched) { $cache.RolloutMisses[$id]=$true }
  return ""
 } finally {
  [Threading.Monitor]::Exit($cache.Gate)
 }
}

function Session-Workspace([string]$id) {
 $path = Session-File $id
 if (-not $path) { return "" }
 try {
  $sharing=[IO.FileShare]::ReadWrite -bor [IO.FileShare]::Delete
  $stream=[IO.File]::Open($path,[IO.FileMode]::Open,[IO.FileAccess]::Read,$sharing)
  try{
   # Codex normally writes session_meta as the first complete line. Avoid
   # copying the first MiB of every candidate on the UI thread in that case.
   $headCount=[int][Math]::Min([long]65536,[long]$stream.Length)
   $head=[byte[]]::new($headCount);$headRead=0
   while($headRead -lt $headCount){$read=$stream.Read($head,$headRead,$headCount-$headRead);if($read -le 0){throw 'The session changed while reading.'};$headRead+=$read}
   $lfEnd=[Array]::IndexOf($head,[byte]10);$crEnd=[Array]::IndexOf($head,[byte]13)
   $lineEnd=if($lfEnd -lt 0){$crEnd}elseif($crEnd -lt 0){$lfEnd}else{[Math]::Min($lfEnd,$crEnd)}
   if($lineEnd -ge 0){
    $line=[Text.Encoding]::UTF8.GetString($head,0,$lineEnd).TrimStart([char]0xFEFF)
    if($line -match '"type":"session_meta"'){
     $record=$line|ConvertFrom-Json -ErrorAction Stop
     return [string](Prop $record.payload 'cwd' '')
    }
   }
   [void]$stream.Seek(0,[IO.SeekOrigin]::Begin)
   $count=[int][Math]::Min([long]1048576,[long]$stream.Length);$bytes=[byte[]]::new($count);$offset=0
   while($offset -lt $count){$read=$stream.Read($bytes,$offset,$count-$offset);if($read -le 0){throw 'The session changed while reading.'};$offset+=$read}
  }finally{$stream.Dispose()}
  $memory=[IO.MemoryStream]::new($bytes,$false)
  try{
   $reader=[IO.StreamReader]::new($memory,[Text.Encoding]::UTF8,$true,4096,$true)
   try{
    for($i=0;$i -lt 12 -and $null -ne ($line=$reader.ReadLine());$i++){
     if($line -notmatch '"type":"session_meta"'){continue}
     $record=$line|ConvertFrom-Json -ErrorAction Stop
     return [string](Prop $record.payload 'cwd' '')
    }
   }finally{$reader.Dispose()}
  }finally{$memory.Dispose()}
 } catch {}
 return ""
}

function Progress-Files($sessions) {
 $paths = New-Object Collections.Generic.List[string]
 if ($ProgressFile -and (Test-Path -LiteralPath $ProgressFile)) { $paths.Add((Resolve-Path -LiteralPath $ProgressFile).Path) }
 foreach ($session in $sessions) {
  $workspace = Session-Workspace ([string]$session.id)
  if (-not $workspace) { continue }
  foreach ($name in @("task-progress.json", "task-progress-v2.json")) {
   $candidate = Join-Path $workspace $name
   if ((Test-Path -LiteralPath $candidate) -and -not $paths.Contains($candidate)) { $paths.Add($candidate) }
  }
 }
 return @($paths)
}

function Manual-Tasks($sessions) {
 $map = @{}
 foreach ($path in @(Progress-Files $sessions)) {
  try {
   $data = Get-Content -LiteralPath $path -Raw -Encoding UTF8 | ConvertFrom-Json
   $all = if ($null -ne $data.PSObject.Properties["tasks"]) { @($data.tasks) } else { @($data) }
   foreach ($item in $all) {
    if ($null -eq $item) { continue }
    $id = [string](Prop $item "threadId" ""); $title = [string](Prop $item "title" "")
    if ($id) { $map[$id] = $item } elseif ($title) { $map["title:$title"] = $item }
   }
  } catch {}
 }
 return $map
}

function Read-TailText([string]$path,[long]$maxBytes,[bool]$allowDelete=$false) {
 $sharing=[IO.FileShare]::ReadWrite
 if($allowDelete){$sharing=$sharing -bor [IO.FileShare]::Delete}
 $stream=[IO.File]::Open($path,[IO.FileMode]::Open,[IO.FileAccess]::Read,$sharing)
 try {
  if($maxBytes -lt 0 -or $maxBytes -gt [int]::MaxValue){throw 'Invalid bounded tail size.'}
  $length=[long]$stream.Length;$count=[int][Math]::Min($maxBytes,$length)
  $bytes=[byte[]]::new($count);[void]$stream.Seek($length-$count,[IO.SeekOrigin]::Begin)
  $offset=0
  while($offset -lt $count){$read=$stream.Read($bytes,$offset,$count-$offset);if($read -le 0){throw 'The session changed while reading.'};$offset+=$read}
 }finally{$stream.Dispose()}
 $memory=[IO.MemoryStream]::new($bytes,$false)
 try{
  $reader=[IO.StreamReader]::new($memory,[Text.Encoding]::UTF8,$true,4096,$true)
  try{return $reader.ReadToEnd()}finally{$reader.Dispose()}
 }finally{$memory.Dispose()}
}

function Codex-Plan([string]$id) {
 $path = Session-File $id
 if (-not $path) { return @() }
 if($null -eq (Get-Variable -Scope Script -Name planConfirmations -ErrorAction SilentlyContinue)){$script:planConfirmations=@{}}
 $file=Get-Item -LiteralPath $path -ErrorAction Stop
 $stamp=$file.LastWriteTimeUtc.Ticks
 $cached=if($script:planCache.ContainsKey($path)){$script:planCache[$path]}else{$null}
 if($null -ne $cached -and $cached.Stamp -eq $stamp -and $cached.Length -eq $file.Length){
  $script:planConfirmations[$id]=[bool]$cached.Confirmed
  return @($cached.Steps)
 }
 $latest=@();$confirmed=$false;$currentTurn='';$offset=[long]0
 $sharing=[IO.FileShare]::ReadWrite -bor [IO.FileShare]::Delete
 $stream=[IO.File]::Open($path,[IO.FileMode]::Open,[IO.FileAccess]::Read,$sharing)
 try{
  $length=[long]$stream.Length
  $readAnchor={param([IO.Stream]$inputStream,[long]$position)
   $count=[int][Math]::Min([long]128,$position)
   if($count -eq 0){return ''}
   $data=New-Object byte[] $count
   [void]$inputStream.Seek($position-$count,[IO.SeekOrigin]::Begin)
   $read=0
   while($read -lt $count){$n=$inputStream.Read($data,$read,$count-$read);if($n -le 0){throw 'Unable to verify Codex plan history.'};$read+=$n}
   return [Convert]::ToBase64String($data)
  }
  $safeEnd=[long]0;$position=$length;$buffer=New-Object byte[] 65536
  $minimumEnd=[Math]::Max([long]0,$length-[long]8388608)
  while($position -gt $minimumEnd -and $safeEnd -eq 0){
   $count=[int][Math]::Min([long]$buffer.Length,$position-$minimumEnd);$position-=$count
   [void]$stream.Seek($position,[IO.SeekOrigin]::Begin)
   $read=0
   while($read -lt $count){$n=$stream.Read($buffer,$read,$count-$read);if($n -le 0){throw 'Unable to read Codex plan history.'};$read+=$n}
   for($i=$read-1;$i -ge 0;$i--){if($buffer[$i] -eq 10){$safeEnd=$position+$i+1;break}}
  }
  if($null -ne $cached -and $length -gt [long]$cached.Length -and $safeEnd -ge [long]$cached.Offset){
   $anchor=& $readAnchor $stream ([long]$cached.Offset)
   if($anchor -ceq [string]$cached.Anchor){$offset=[long]$cached.Offset;$latest=@($cached.Steps);$confirmed=[bool]$cached.Confirmed;$currentTurn=[string]$cached.CurrentTurn}
  }
  if($safeEnd -gt $offset){
   $partialPlan=($safeEnd-$offset) -gt 8388608
   if($partialPlan){$offset=$safeEnd-8388608;$latest=@();$confirmed=$false;$currentTurn=''}
   [void]$stream.Seek($offset,[IO.SeekOrigin]::Begin)
   $count=[int]($safeEnd-$offset);$data=[byte[]]::new($count);$read=0
   while($read -lt $count){$n=$stream.Read($data,$read,$count-$read);if($n -le 0){throw 'Unable to read Codex plan history.'};$read+=$n}
   $memory=[IO.MemoryStream]::new($data,$false)
   $reader=[IO.StreamReader]::new($memory,[Text.Encoding]::UTF8,($offset -eq 0),4096,$true)
   try{
    if($partialPlan){[void]$reader.ReadLine()}
    while($null -ne ($line=$reader.ReadLine())){
     if($line -notmatch 'update_plan|task_started|turn_started'){continue}
     try{$record=$line|ConvertFrom-Json -ErrorAction Stop}catch{continue}
     $payload=Prop $record "payload"
     if($null -eq $payload){continue}
     $eventType=[string](Prop $payload "type" "")
     if([string](Prop $record "type" "") -eq 'event_msg' -and $eventType -in @('task_started','turn_started')){
      $eventTurn=[string](Prop $payload 'turn_id' '')
      if(-not $eventTurn -or -not $currentTurn -or $eventTurn -cne $currentTurn){if($latest.Count -gt 0){$confirmed=$false}}
      $currentTurn=$eventTurn
      continue
     }
     if($eventType -notin @('custom_tool_call','function_call')){continue}
     $eventTurn=[string](Prop $payload 'turn_id' '')
     if($currentTurn -and $eventTurn -and $eventTurn -cne $currentTurn){continue}
     $name=[string](Prop $payload 'name' '')
     $inputText=[string](Prop $payload 'input' (Prop $payload 'arguments' ''))
     if(-not $inputText){continue}
     $isDirectPlan=$name -eq 'update_plan'
     if(-not $isDirectPlan -and $inputText -notmatch 'update_plan\s*\('){continue}
     $candidate=New-Object Collections.Generic.List[object]
     if($isDirectPlan){
      try{$parsed=$inputText|ConvertFrom-Json -ErrorAction Stop}catch{$parsed=$null}
      if($null -ne $parsed -and $null -ne $parsed.PSObject.Properties['plan'] -and $parsed.plan -is [array]){
       foreach($step in $parsed.plan){
        $label=[string](Prop $step 'step' '');$status=[string](Prop $step 'status' '')
        if(-not $label -or $status -notin @('completed','in_progress','pending')){continue}
        $state=switch($status){'completed'{'done'} 'in_progress'{'active'} default{'pending'}}
        $candidate.Add([PSCustomObject]@{title=$label;status=$state})
       }
       $latest=$candidate.ToArray()
       $confirmed=($candidate.Count -eq $parsed.plan.Count -and -not [string]::IsNullOrWhiteSpace($currentTurn))
       continue
      }
     }
     $matches=[regex]::Matches($inputText, 'step\s*:\s*"(?<step>(?:\\.|[^"\\])*)"\s*,\s*status\s*:\s*"(?<status>completed|in_progress|pending)"')
     if($matches.Count -eq 0){continue}
     foreach($match in $matches){
      $state=switch($match.Groups['status'].Value){'completed'{'done'} 'in_progress'{'active'} default{'pending'}}
      $candidate.Add([PSCustomObject]@{title=[regex]::Unescape($match.Groups['step'].Value);status=$state})
     }
     $latest=$candidate.ToArray();$confirmed=$false
    }
   }finally{$reader.Dispose();$memory.Dispose()}
   if($partialPlan){$confirmed=$false}
  }
  $anchor=& $readAnchor $stream $safeEnd
 }finally{$stream.Dispose()}
 if($script:planCache.Count -ge 100){$script:planCache.Clear()}
 $script:planCache[$path]=[PSCustomObject]@{Length=$length;Stamp=$stamp;Offset=$safeEnd;Anchor=$anchor;Steps=@($latest);Confirmed=$confirmed;CurrentTurn=$currentTurn}
 $script:planConfirmations[$id]=[bool]$confirmed
 return @($latest)
}

function Codex-TurnStartIndex([string[]]$lines,[string]$turnId,[string]$id='') {
 if(-not $turnId){return -1}
 $reader=if($id){'AITaskMonitor.CodexObservation.CodexRecentEventObserver' -as [type]}else{$null}
 if($id -and $null -eq $reader){return -2}
 for($index=$lines.Count-1;$index -ge 0;$index--){
  $line=$lines[$index]
  if($line -notmatch '"(task_started|turn_started)"'){continue}
  if([Text.Encoding]::UTF8.GetByteCount($line) -gt 1048576){if($id){return -2};continue}
  if($id -and -not $reader::IsUnambiguousJsonObject($line)){return -2}
  try{$boundary=ConvertFrom-Json -InputObject $line -ErrorAction Stop}catch{if($id){return -2};continue}
  $boundaryPayload=Prop $boundary 'payload'
  if([string](Prop $boundary 'type' '') -ceq 'event_msg' -and [string](Prop $boundaryPayload 'type' '') -in @('task_started','turn_started')){
   if($id -and $null -ne $boundaryPayload.PSObject.Properties['thread_id']){
    $boundaryThread=Prop $boundaryPayload 'thread_id'
    if($boundaryThread -isnot [string]){return -2}
    if($boundaryThread -and $boundaryThread -cne $id){continue}
   }
   if([string](Prop $boundaryPayload 'turn_id' '') -ceq $turnId){return $index}
   # A newer start contradicts any proof for the requested turn. Distinguish
   # it from an absent boundary in a deliberately bounded long-turn tail.
   return -3
  }
 }
 return -1
}

function Codex-ContainsIdentifier([string]$line,[string]$id) {
 if($line.Contains($id)){return $true}
 if(-not $line.Contains('\u')){return $false}
 $decoded=[regex]::Replace($line,'\\u([0-9a-fA-F]{4})',{
  param($match) return [string][char][Convert]::ToInt32($match.Groups[1].Value,16)
 })
 return $decoded.Contains($id)
}

function Codex-CurrentToolActivity([string[]]$lines,[string]$turnId) {
 if(-not $turnId){return ''}
 $startIndex=Codex-TurnStartIndex $lines $turnId
 if($startIndex -lt 0){return ''}
 # Keep this UI-thread check bounded even for a very long current turn.
 # A call that started outside this window falls back to the observed summary.
 $windowStart=[Math]::Max($startIndex,$lines.Count-512)
 $currentLines=@($lines[$windowStart..($lines.Count-1)])
 if(-not ($currentLines -match '"mcp__cua_repl"')){return ''}
 $seen=New-Object 'Collections.Generic.HashSet[string]' ([StringComparer]::Ordinal)
 $active=New-Object 'Collections.Generic.Dictionary[string,object]' ([StringComparer]::Ordinal)
 $order=0;$insideTurn=($windowStart -gt $startIndex);$reliable=$true
 foreach($line in $currentLines){
  if([string]::IsNullOrWhiteSpace($line)){continue}
  if([Text.Encoding]::UTF8.GetByteCount($line) -gt 1048576){if($insideTurn){$active.Clear();$reliable=$false};continue}
  $relevant=$line -match '"(function_call|function_call_output|task_started|turn_started|task_complete|turn_complete|turn_aborted)"'
  if(-not $relevant -and (-not $insideTurn -or -not $reliable)){continue}
  try{$record=ConvertFrom-Json -InputObject $line -ErrorAction Stop}catch{
   if($insideTurn){$active.Clear();$reliable=$false}
   continue
  }
  $payload=Prop $record 'payload'
  if($insideTurn -and ($null -eq $payload -or $payload -isnot [PSCustomObject])){$active.Clear();$reliable=$false;continue}
  $recordType=[string](Prop $record 'type' '');$kind=[string](Prop $payload 'type' '')
  $eventTurn=[string](Prop $payload 'turn_id' '')
  if($recordType -eq 'event_msg' -and $kind -in @('task_started','turn_started')){
   $insideTurn=$eventTurn -ceq $turnId;$active.Clear();$seen.Clear();$order=0;$reliable=$true
   continue
  }
  if(-not $insideTurn -or ($eventTurn -and $eventTurn -cne $turnId)){continue}
  if($recordType -eq 'event_msg' -and $kind -in @('task_complete','turn_complete','turn_aborted')){
   $insideTurn=$false;$active.Clear();$seen.Clear()
   continue
  }
  if(-not $reliable -or $recordType -ne 'response_item'){continue}
  $callId=[string](Prop $payload 'call_id' '')
  if($kind -eq 'function_call_output'){
   if(-not $callId -or [Text.Encoding]::UTF8.GetByteCount($callId) -gt 256){$active.Clear();$reliable=$false;continue}
   [void]$active.Remove($callId);[void]$seen.Add($callId)
   if($seen.Count -gt 4096){$active.Clear();$reliable=$false}
   continue
  }
  if($kind -ne 'function_call' -or $callId -cnotmatch '^[A-Za-z0-9_-]{1,256}$' -or $seen.Contains($callId) -or
     [string](Prop $payload 'namespace' '') -cne 'mcp__cua_repl' -or [string](Prop $payload 'name' '') -cne 'js'){continue}
  [void]$seen.Add($callId)
  if($seen.Count -gt 4096){$active.Clear();$reliable=$false;continue}
  $arguments=Prop $payload 'arguments'
  if($arguments -isnot [string] -or [Text.Encoding]::UTF8.GetByteCount($arguments) -gt 1048576){continue}
  try{$inputObject=$arguments|ConvertFrom-Json -ErrorAction Stop}catch{continue}
  $title=Prop $inputObject 'title'
  if($title -is [string] -and $title.Length -le 4096 -and -not [string]::IsNullOrWhiteSpace($title)){
   $order++;$active[$callId]=[PSCustomObject]@{Title=[regex]::Replace($title.Trim(),'\s+',' ');Order=$order}
  }
 }
 if($insideTurn -and $reliable -and $active.Count -gt 16){return ''}
 if($insideTurn -and $reliable -and $windowStart -gt $startIndex -and $active.Count){
  foreach($id in @($active.Keys)){
   for($index=$startIndex+1;$index -lt $windowStart;$index++){
    if(Codex-ContainsIdentifier $lines[$index] $id){[void]$active.Remove($id);break}
   }
  }
 }
 if($insideTurn -and $reliable -and $active.Count){
  $current=@($active.Values|Sort-Object Order -Descending|Select-Object -First 1)
  if($current.Count){return [string]$current[0].Title}
 }
 return ''
}

function Codex-FigmaCompleted($payload,[string]$id,[string]$turnId) {
 if(-not $turnId -or [string](Prop $payload 'type' '') -cne 'item_completed' -or
    [string](Prop $payload 'thread_id' '') -cne $id -or [string](Prop $payload 'turn_id' '') -cne $turnId){return $null}
 $item=Prop $payload 'item'
 $itemId=[string](Prop $item 'id' '')
 if([string](Prop $item 'type' '') -cne 'McpToolCall' -or [string](Prop $item 'server' '') -cne 'codex_apps' -or
    [string](Prop $item 'tool' '') -cne 'figma.use_figma' -or [string](Prop $item 'status' '') -cne 'completed' -or
    $itemId -cnotmatch '^[A-Za-z0-9_-]{1,256}$' -or $null -ne (Prop $item 'error') -or
    [bool](Prop (Prop $item 'result') 'isError' $false)){return $null}
 $arguments=Prop $item 'arguments';$description=Prop $arguments 'description'
 if($arguments -isnot [PSCustomObject] -or $description -isnot [string] -or
    $description.Length -gt 4096 -or [string]::IsNullOrWhiteSpace($description)){return $null}
 return [PSCustomObject]@{Id=$itemId;Description=[regex]::Replace($description.Trim(),'\s+',' ')}
}

function Codex-FirstFigmaCompletion([string[]]$lines,[int]$startIndex,[int]$candidateIndex,$candidate) {
 if($startIndex -lt 0 -or $null -eq $candidate -or $candidateIndex -le $startIndex -or $candidateIndex -ge $lines.Count){return $false}
 if(($lines.Count-1-$candidateIndex) -gt 512){return $false}
 for($index=$startIndex+1;$index -lt $candidateIndex;$index++){
  if(Codex-ContainsIdentifier $lines[$index] ([string]$candidate.Id)){return $false}
 }
 for($index=$candidateIndex+1;$index -lt $lines.Count;$index++){
  $line=$lines[$index]
  if([string]::IsNullOrWhiteSpace($line)){continue}
  if([Text.Encoding]::UTF8.GetByteCount($line) -gt 1048576){return $false}
  try{$record=ConvertFrom-Json -InputObject $line -ErrorAction Stop}catch{return $false}
  if($record -isnot [PSCustomObject] -or (Prop $record 'payload') -isnot [PSCustomObject]){return $false}
 }
 return $true
}

function Codex-Activity([string]$id) {
 # Persisted call records cannot prove that an operation is currently executing.
 return ''
}

function Read-ObservedCodexTail([string]$path,[string]$id,[int]$maxBytes=2097152,[bool]$requireComplete=$false,[long]$checkpointLength=-1,[string]$checkpointDigest='',[long]$checkpointTailLength=0,[string]$checkpointTailDigest='') {
 if($maxBytes -lt 1 -or $maxBytes -gt 8388608){return ''}
 $anchored=$checkpointLength -ge 0
 if($anchored -and ($checkpointLength -le 0 -or $checkpointDigest -cnotmatch '^[0-9A-F]{64}$')){return ''}
 if(($checkpointTailLength -ne 0 -or $checkpointTailDigest) -and
    (-not $anchored -or $checkpointTailLength -ne [Math]::Min([long]8388608,$checkpointLength) -or $checkpointTailDigest -cnotmatch '^[0-9A-F]{64}$')){return ''}
 $sharing=[IO.FileShare]::ReadWrite -bor [IO.FileShare]::Delete
 $stream=[IO.File]::Open($path,[IO.FileMode]::Open,[IO.FileAccess]::Read,$sharing)
 try{
  $length=if($anchored){$checkpointLength}else{[long]$stream.Length}
  if($stream.Length -lt $length){return ''}
  $headCount=[int][Math]::Min([long]65536,$length)
  $offset=[Math]::Max([long]0,$length-[long]$maxBytes)
  $tailStart=if($offset -gt 0){$offset-1}else{[long]0}
  $tailCount=[int]($length-$tailStart)
  $readRange={param([long]$position,[int]$count)
   $data=[byte[]]::new($count);[void]$stream.Seek($position,[IO.SeekOrigin]::Begin);$read=0
   while($read -lt $count){$n=$stream.Read($data,$read,$count-$read);if($n -le 0){throw 'Codex journal changed while reading.'};$read+=$n}
   return ,$data
  }
  $head=& $readRange 0 $headCount;$tail=& $readRange $tailStart $tailCount
  $anchor=if($anchored){& $readRange ([Math]::Max([long]0,$length-256)) ([int][Math]::Min([long]256,$length))}else{$null}
  $headAgain=& $readRange 0 $headCount;$tailAgain=& $readRange $tailStart $tailCount
  if($stream.Length -lt $length -or (-not $anchored -and $requireComplete -and $stream.Length -ne $length)){throw 'Codex journal changed while reading.'}
  $hash=[Security.Cryptography.SHA256]::Create()
  try{
   if($anchored -and [BitConverter]::ToString($hash.ComputeHash($anchor)).Replace('-','') -cne $checkpointDigest){return ''}
   if($checkpointTailLength -gt 0){
    $verifiedStart=$length-$checkpointTailLength;$relative=$verifiedStart-$tailStart
    if($relative -ge 0 -and $relative+$checkpointTailLength -le $tail.Length){
     $verifiedTail=[byte[]]::new([int]$checkpointTailLength)
     [Array]::Copy($tail,[int]$relative,$verifiedTail,0,[int]$checkpointTailLength)
    }else{
     $verifiedTail=& $readRange $verifiedStart ([int]$checkpointTailLength)
     $verifiedAgain=& $readRange $verifiedStart ([int]$checkpointTailLength)
     if([Convert]::ToBase64String($hash.ComputeHash($verifiedTail)) -cne [Convert]::ToBase64String($hash.ComputeHash($verifiedAgain))){return ''}
    }
    if([BitConverter]::ToString($hash.ComputeHash($verifiedTail)).Replace('-','') -cne $checkpointTailDigest){return ''}
   }
   if([Convert]::ToBase64String($hash.ComputeHash($head)) -cne [Convert]::ToBase64String($hash.ComputeHash($headAgain)) -or
      [Convert]::ToBase64String($hash.ComputeHash($tail)) -cne [Convert]::ToBase64String($hash.ComputeHash($tailAgain))){throw 'Codex journal changed while reading.'}
  }finally{$hash.Dispose()}
 }finally{$stream.Dispose()}
 $lineEnd=0;while($lineEnd -lt $head.Length -and $head[$lineEnd] -ne 10){$lineEnd++}
 if($lineEnd -ge $head.Length){return ''}
 $encoding=[Text.UTF8Encoding]::new($false,$true)
 $first=$encoding.GetString($head,0,$lineEnd).TrimStart([char]0xFEFF).TrimEnd([char]13)
 try{$meta=$first|ConvertFrom-Json -ErrorAction Stop}catch{return ''}
 if([string](Prop $meta 'type' '') -ne 'session_meta' -or [string](Prop (Prop $meta 'payload') 'id' '') -ne $id){return ''}
 $start=0
 if($offset -gt 0){
  $start=1
  if($tail[0] -ne 10){while($start -lt $tail.Length -and $tail[$start] -ne 10){$start++};if($start -lt $tail.Length){$start++}}
 }
 $end=$tail.Length
 if($requireComplete -and $end -gt 0 -and $tail[$end-1] -ne 10){return ''}
 if($end -gt $start -and $tail[$end-1] -ne 10){while($end -gt $start -and $tail[$end-1] -ne 10){$end--}}
 if($end -le $start){return ''}
 return $encoding.GetString($tail,$start,$end-$start)
}

function Codex-ObservedActivity([string]$id,[string]$startKey) {
 # A retained observation is not a live execution signal.
 return ''
}

function Codex-SafeLastText($text,[bool]$requireHeading=$false) {
 if($text -isnot [string] -or [string]::IsNullOrWhiteSpace($text) -or $text.Length -gt 4096){return ''}
 # Only user-facing commentary, a concise reasoning summary heading, or the
 # whitelisted Figma description can reach this filter. Never use tool output,
 # raw reasoning, source code, or arbitrary tool arguments as a label.
 if($text -match '(?i)(api[ _-]?key|access[ _-]?token|refresh[ _-]?token|password|secret|private[ _-]?key|authorization|bearer\s+\S|-----BEGIN|[?&](token|code|key)=|\b(sk|ghp|gho|github_pat|xoxb|xoxp)[-_][a-z0-9_-]{12,}|\b[a-f0-9]{40,}\b)'){return ''}
 $first=@($text -split "`r?`n" | Where-Object {$_.Trim()} | Select-Object -First 1)
 if(-not $first.Count){return ''}
 $value=$first[0].Trim()
 if($requireHeading){if($value -notmatch '^\*\*(?<heading>[^*\r\n]{1,240})\*\*'){return ''};$value=$Matches.heading}
 elseif($value -match '^\*\*(?<heading>[^*\r\n]{1,240})\*\*'){$value=$Matches.heading}
 if($value.Length -gt 512){return ''}
 return [regex]::Replace($value,'\s+',' ')
}

function Codex-ParseLastAgentActivity([string[]]$lines,[string]$id,[string]$turn,[bool]$verifiedLongTurn=$false,[bool]$requireActiveTurn=$false) {
 if(-not $id -or -not $turn){return ''}
 try{
  $reader='AITaskMonitor.CodexObservation.CodexRecentEventObserver' -as [type]
  if($null -eq $reader){return ''}
  $start=Codex-TurnStartIndex $lines $turn $id
  if($start -lt -1 -or ($start -lt 0 -and -not $verifiedLongTurn)){return ''}
  $end=$lines.Count
  for($index=$start+1;$index -lt $lines.Count;$index++){
   $line=$lines[$index];if($line -notmatch '"(task_complete|turn_complete|turn_aborted)"'){continue}
   if($line.Length -gt 1048576 -or -not $reader::IsUnambiguousJsonObject($line)){return ''}
   try{$boundary=ConvertFrom-Json -InputObject $line -ErrorAction Stop}catch{return ''}
   $boundaryPayload=Prop $boundary 'payload'
   if([string](Prop $boundary 'type' '') -cne 'event_msg' -or
      [string](Prop $boundaryPayload 'type' '') -notin @('task_complete','turn_complete','turn_aborted')){continue}
   if($null -ne $boundaryPayload.PSObject.Properties['thread_id']){
    $boundaryThread=Prop $boundaryPayload 'thread_id'
    if($boundaryThread -isnot [string]){return ''}
    if($boundaryThread -and $boundaryThread -cne $id){continue}
   }
   $boundaryTurn=Prop $boundaryPayload 'turn_id' ''
   if($boundaryTurn -isnot [string]){return ''}
   if(-not $boundaryTurn -or $boundaryTurn -ceq $turn){
    if($requireActiveTurn){return ''}
    $end=$index;break
   }
  }
  for($index=$end-1;$index -gt $start;$index--){
   $line=$lines[$index]
   if($line -notmatch '"(item_completed|agent_message|message|reasoning)"'){continue}
   if($line.Length -gt 1048576){return ''}
   if(-not $reader::IsUnambiguousJsonObject($line)){return ''}
   try{$record=ConvertFrom-Json -InputObject $line -ErrorAction Stop}catch{return ''}
   $payload=Prop $record 'payload'
   $recordType=[string](Prop $record 'type' '');$kind=[string](Prop $payload 'type' '');$text='';$headingOnly=$false
   if($recordType -ceq 'response_item'){
    $responseThread=[string](Prop $payload 'thread_id' '');$responseTurn=[string](Prop $payload 'turn_id' '')
    if(($responseThread -and $responseThread -cne $id) -or ($responseTurn -and $responseTurn -cne $turn)){continue}
    if($kind -ceq 'reasoning'){
     # Legacy rollouts persist only the user-facing summary here. Never read
     # raw reasoning, content, encrypted data, or an ambiguous JSON record.
     $headingOnly=$true
     foreach($part in @(Prop $payload 'summary' @())){
      if([string](Prop $part 'type' '') -ceq 'summary_text'){
       $candidate=Prop $part 'text';if($candidate -isnot [string]){return ''}
       if(-not [string]::IsNullOrWhiteSpace($candidate)){$text=$candidate}
      }
     }
     if($text -is [string] -and [string]::IsNullOrWhiteSpace($text)){continue}
    }elseif($kind -ceq 'message' -and [string](Prop $payload 'role' '') -ceq 'assistant' -and [string](Prop $payload 'phase' '') -ceq 'commentary'){
     foreach($part in @(Prop $payload 'content' @())){
      if([string](Prop $part 'type' '') -ceq 'output_text'){
       $candidate=Prop $part 'text';if($candidate -isnot [string]){return ''}
       if(-not [string]::IsNullOrWhiteSpace($candidate)){$text=$candidate}
      }
     }
    }else{continue}
   }elseif($recordType -cne 'event_msg' -or
      [string](Prop $payload 'thread_id' '') -cne $id -or [string](Prop $payload 'turn_id' '') -cne $turn){continue}
   elseif($kind -ceq 'item_completed'){
    $item=Prop $payload 'item';$itemType=[string](Prop $item 'type' '')
    if($itemType -ceq 'Reasoning'){
     $headingOnly=$true;foreach($part in @(Prop $item 'summary_text' @())){if($part -is [string] -and $part.Trim()){$text=$part}}
     if(-not $text){continue}
    }elseif($itemType -ceq 'AgentMessage' -and [string](Prop $item 'phase' '') -ceq 'commentary'){
     foreach($part in @(Prop $item 'content' @())){
      if([string](Prop $part 'type' '') -cin @('Text','text','output_text')){
       $candidate=Prop $part 'text';if($candidate -isnot [string]){return ''}
       if(-not [string]::IsNullOrWhiteSpace($candidate)){$text=$candidate}
      }
     }
    }elseif($itemType -ceq 'McpToolCall'){
     $figma=Codex-FigmaCompleted $payload $id $turn;if($null -ne $figma){$text=[string]$figma.Description}
    }
   }elseif($kind -ceq 'agent_message' -and [string](Prop $payload 'phase' '') -ceq 'commentary'){
    $text=Prop $payload 'message';if($text -isnot [string]){return ''}
   }
   $safe=Codex-SafeLastText $text $headingOnly;if($safe){return $safe}
   # A newer unsafe observation must not make an older message look fresh.
   if($headingOnly -or ($text -is [string] -and -not [string]::IsNullOrWhiteSpace($text))){return ''}
  }
 }catch{}
 return ''
}

function Codex-LastAgentActivity([string]$id,[string]$startKey,[string]$expectedPath,[string]$identity,$version,$longProof=$null) {
 if(-not $startKey.StartsWith('turn:',[StringComparison]::Ordinal) -or -not $expectedPath -or -not $identity){return ''}
 $turn=$startKey.Substring(5);if(-not $turn){return ''}
 $path=Session-File $id
 if(-not [string]::Equals($path,$expectedPath,[StringComparison]::OrdinalIgnoreCase)){return ''}
 try{
  if([AITaskMonitor.CodexObservation.CodexRecentEventObserver]::CaptureHeaderIdentity($path,$id) -cne $identity){return ''}
  $before=Get-Item -LiteralPath $path -ErrorAction Stop
  $observer=Get-Variable -Scope Script -Name codexRecentEventObserver -ErrorAction SilentlyContinue
  if($null -eq $longProof -and [long]$before.Length -gt 8388608){
   if($null -ne $observer -and $null -ne $observer.Value){
    try{
     $candidate=$observer.Value.LongLifecycle($id,$path,$identity)
     if([bool](Prop $candidate 'Ready' $false)){$longProof=$candidate}
    }catch{}
   }
  }
  if($null -ne $longProof){
   # A file version alone is not proof. Always validate the observer-issued
   # prefix and its complete delta, even when size and mtime happen to match.
   if($null -eq $observer -or $null -eq $observer.Value){return ''}
   $advanced=$observer.Value.AdvanceLongSnapshot($id,$path,$identity,$longProof)
   if(-not [bool](Prop $advanced 'Ready' $false) -or [string](Prop $advanced 'IdentityToken' '') -cne $identity -or
      [string](Prop $advanced 'Lifecycle' '') -cne 'task_started' -or [string](Prop $advanced 'TurnId' '') -cne $turn){return ''}
   $proofLength=[long](Prop $advanced 'FileLength' -1);$proofDigest=[string](Prop $advanced 'AnchorDigest' '')
   $proofTailLength=[long](Prop $advanced 'TailLength' 0);$proofTailDigest=[string](Prop $advanced 'TailDigest' '')
   if($proofLength -le 0 -or $proofDigest -cnotmatch '^[0-9A-F]{64}$' -or
      $proofTailLength -ne [Math]::Min([long]8388608,$proofLength) -or $proofTailDigest -cnotmatch '^[0-9A-F]{64}$'){return ''}
   $tail=Read-ObservedCodexTail $path $id 8388608 $true $proofLength $proofDigest $proofTailLength $proofTailDigest
   if(-not $tail){return ''}
   $last=Codex-ParseLastAgentActivity ($tail -split "`r?`n") $id $turn $true $true
   if(-not (Test-CodexBenignTokenSuffix $path $id $identity $advanced)){return ''}
   return $last
  }else{
   $tail=Read-ObservedCodexTail $path $id 2097152 $true
   if(-not $tail){return ''}
   $lines=$tail -split "`r?`n"
   if((Codex-TurnStartIndex $lines $turn $id) -lt 0){
    # Retry within the same eight MiB bound as lifecycle recovery; never use
    # a summary unless its own turn boundary is present in the verified read.
    $tail=Read-ObservedCodexTail $path $id 8388608 $true
    if(-not $tail){return ''}
    $lines=$tail -split "`r?`n"
   }
   $last=Codex-ParseLastAgentActivity $lines $id $turn $false $true
  }
  $after=Get-Item -LiteralPath $path -ErrorAction Stop
  if([long]$before.Length -ne [long]$after.Length -or $before.LastWriteTimeUtc.Ticks -ne $after.LastWriteTimeUtc.Ticks){return ''}
  if([AITaskMonitor.CodexObservation.CodexRecentEventObserver]::CaptureHeaderIdentity($path,$id) -cne $identity){return ''}
  return $last
 }catch{return ''}
}

function Plan-Progress($steps, [int]$fallback) {
 $all = @($steps)
 if ($all.Count -eq 0) { return $fallback }
 $done = @($all | Where-Object { [string](Prop $_ "status" "pending") -eq "done" }).Count
 return [int][Math]::Round(($done / $all.Count) * 100)
}

function Codex-IndexCandidates {
 $sessionMap=@{}
 $needed=New-Object 'Collections.Generic.HashSet[string]' ([StringComparer]::OrdinalIgnoreCase)
 foreach($id in @($script:observedCodex.Keys)){
  if([string]$id -match '^[A-Za-z0-9_-]{1,128}$'){[void]$needed.Add([string]$id)}
 }
 $priorTasks=Get-Variable -Scope Script -Name lastCodexTasks -ErrorAction SilentlyContinue
 if($null -ne $priorTasks){
  foreach($task in @($priorTasks.Value)){
   $id=[string](Prop $task 'Id' '')
   if([string](Prop $task 'AgentNickname' '') -and $id -match '^[A-Za-z0-9_-]{1,128}$'){[void]$needed.Add($id)}
  }
 }
 if(Test-Path -LiteralPath $lockDirectory -PathType Container -ErrorAction Stop){
  foreach($lock in Get-ChildItem -LiteralPath $lockDirectory -File -Filter '*.lock' -ErrorAction Stop){
   $id=[IO.Path]::GetFileNameWithoutExtension($lock.Name)
   if($id -notmatch '^[A-Za-z0-9_-]{1,128}$'){continue}
   $lockState=Lock-State $lock.FullName
   if($lockState -eq 'unavailable'){throw 'Codex session lock metadata is unavailable.'}
   if($lockState -eq 'present'){[void]$needed.Add($id)}
   if($needed.Count -gt 256){throw 'Too many Codex session lock entries to inspect safely.'}
  }
 }
 if($needed.Count -gt 256){throw 'Too many observed Codex sessions to inspect safely.'}
 # Read one bounded snapshot. Do not read a growing index to EOF or expose a
 # partial snapshot as a complete list when the file changes during the read.
 $sharing=[IO.FileShare]::ReadWrite -bor [IO.FileShare]::Delete
 $stream=[IO.File]::Open($sessionIndex,[IO.FileMode]::Open,[IO.FileAccess]::Read,$sharing)
 try{
  $length=[long]$stream.Length
  if($length -gt 16777216){throw 'Codex session index exceeds the safe read budget.'}
  $bytes=[byte[]]::new([int]$length)
  $offset=0
  while($offset -lt $bytes.Length){$read=$stream.Read($bytes,$offset,$bytes.Length-$offset);if($read -le 0){throw 'Codex session index changed during reading.'};$offset+=$read}
  if($stream.Length -ne $length){throw 'Codex session index changed during reading.'}
 }finally{$stream.Dispose()}
 $memory=[IO.MemoryStream]::new($bytes,$false)
 try{
  $reader=[IO.StreamReader]::new($memory,[Text.UTF8Encoding]::new($false,$true),$true,4096,$true)
  try{$text=$reader.ReadToEnd()}finally{$reader.Dispose()}
 }finally{$memory.Dispose()}
 if($text.Length -gt 0 -and -not $text.EndsWith("`n",[StringComparison]::Ordinal)){throw 'Codex session index has an incomplete final record.'}
 $recent=New-Object 'Collections.Generic.Queue[string]'
 $filter=if($needed.Count){'"(?:'+((@($needed)|ForEach-Object {[regex]::Escape($_)}) -join '|')+')"'}else{''}
 foreach($line in ($text -split "`r?`n")){
  if(-not $line){continue}
  if($line.Length -gt 1048576){throw 'Codex session index contains an oversized line.'}
  if($recent.Count -eq 50){[void]$recent.Dequeue()};$recent.Enqueue($line)
  if($filter -and $line -match $filter){
   try{$session=$line|ConvertFrom-Json -ErrorAction Stop;$id=[string](Prop $session 'id' '');if($needed.Contains($id)){$sessionMap[$id]=$session}}catch{}
  }
 }
 foreach($line in $recent){
  try{$session=$line|ConvertFrom-Json -ErrorAction Stop;$id=[string](Prop $session 'id' '');if($id -match '^[A-Za-z0-9_-]{1,128}$'){$sessionMap[$id]=$session}}catch{}
 }
 foreach($session in $sessionMap.Values){
  try{
   $id=[string](Prop $session "id" "")
   $updated=[DateTime]$session.updated_at
   $yearFolder=Join-Path $sessionsDirectory ([string]$updated.Year)
   $monthFolder=Join-Path $yearFolder $updated.Month.ToString("00")
   $script:sessionDates[$id]=Join-Path $monthFolder $updated.Day.ToString("00")
  }catch{}
 }
 return @($sessionMap.Values)
}

function Codex-SubagentMetadata($payload) {
 $spawn=Prop (Prop (Prop $payload 'source') 'subagent') 'thread_spawn'
 if($null -eq $spawn){return $null}
 $parent=[string](Prop $payload 'parent_thread_id' '')
 $name=[string](Prop $payload 'agent_nickname' '')
 $path=[string](Prop $payload 'agent_path' '')
 $uuid='^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$'
 if($parent -notmatch $uuid -or [string](Prop $payload 'id' '') -notmatch $uuid -or
    $parent -cne [string](Prop $spawn 'parent_thread_id' '') -or
    [string]::IsNullOrWhiteSpace($name) -or $name.Length -gt 256 -or $name -match '[\x00-\x1f\x7f]' -or
    $name -cne [string](Prop $spawn 'agent_nickname' '') -or
    $path -cnotmatch '^/root/[A-Za-z0-9_-]+(?:/[A-Za-z0-9_-]+)*$' -or [Text.Encoding]::UTF8.GetByteCount($path) -gt 1024 -or
    $path -cne [string](Prop $spawn 'agent_path' '') -or
    [string]::Equals($parent,[string](Prop $payload 'id' ''),[StringComparison]::OrdinalIgnoreCase)){return $null}
 return [PSCustomObject]@{ParentThreadId=$parent;AgentNickname=$name.Trim()}
}

function Codex-ReadSubagentMetadata([string]$id) {
 try{
  $path=Session-File $id
  if(-not $path){return $null}
  $attributes=[IO.File]::GetAttributes($path)
  if(($attributes -band ([IO.FileAttributes]::Directory -bor [IO.FileAttributes]::ReparsePoint)) -ne 0){return $null}
  $stream=[IO.File]::Open($path,[IO.FileMode]::Open,[IO.FileAccess]::Read,([IO.FileShare]::ReadWrite -bor [IO.FileShare]::Delete))
  try{
   $count=[int][Math]::Min([long]65536,[long]$stream.Length);$bytes=[byte[]]::new($count);$offset=0
   while($offset -lt $count){$read=$stream.Read($bytes,$offset,$count-$offset);if($read -le 0){return $null};$offset+=$read}
  }finally{$stream.Dispose()}
  $end=[Array]::IndexOf($bytes,[byte]10);if($end -lt 0){return $null}
  $line=[Text.UTF8Encoding]::new($false,$true).GetString($bytes,0,$end).TrimStart([char]0xFEFF).TrimEnd([char]13)
  $record=$line|ConvertFrom-Json -ErrorAction Stop;$payload=Prop $record 'payload'
  if([string](Prop $record 'type' '') -cne 'session_meta' -or
     -not [string]::Equals([string](Prop $payload 'id' ''),$id,[StringComparison]::OrdinalIgnoreCase)){return $null}
  $checker='AITaskMonitor.CodexObservation.CodexRecentEventObserver' -as [type]
  if($null -eq $checker -or -not $checker::HeaderHasUniqueKeys($line)){return $null}
  return Codex-SubagentMetadata $payload
 }catch{return $null}
}

function Codex-UnindexedCandidates([bool]$HasIndexedHistory=$false) {
 # A rollout is evidence of a session, never evidence that its writer is live.
 # Keep a resumable directory cursor so a full page cannot hide later files.
 $now=[Diagnostics.Stopwatch]::GetTimestamp()
 $cached=Get-Variable -Scope Script -Name unindexedScan -ErrorAction SilentlyContinue
 $cachedRootSafe=$false
 try{
  $cachedAttributes=[IO.File]::GetAttributes($sessionsDirectory)
  $cachedRootSafe=(($cachedAttributes -band [IO.FileAttributes]::Directory) -ne 0 -and ($cachedAttributes -band [IO.FileAttributes]::ReparsePoint) -eq 0)
 }catch{}
 if($cachedRootSafe -and $null -ne $cached -and $null -ne $cached.Value -and
    [string]::Equals([string]$cached.Value.Root,[string]$sessionsDirectory,[StringComparison]::OrdinalIgnoreCase) -and -not [bool]$cached.Value.RootMissing -and
    ($now-[long]$cached.Value.Tick) -ge 0 -and ($now-[long]$cached.Value.Tick) -lt ([long][Diagnostics.Stopwatch]::Frequency*5)){
  $script:codexDiscoveryFailed=[bool]$cached.Value.Failed
  return @($cached.Value.Items)
 }
 $found=@{};$ambiguous=New-Object 'Collections.Generic.HashSet[string]' ([StringComparer]::OrdinalIgnoreCase)
 $count=0;$bytesRead=[long]0;$failed=$false;$completedRound=$false;$rootMissing=$false
 $uuid='[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}'
 $cursorVariable=Get-Variable -Scope Script -Name unindexedCursor -ErrorAction SilentlyContinue
 $cursor=if($null -ne $cursorVariable){$cursorVariable.Value}else{$null}
 $today=[DateTime]::UtcNow.Date
 $localToday=[DateTime]::Now.Date
 if($null -ne $cursor -and (-not [string]::Equals([string]$cursor.Root,[string]$sessionsDirectory,[StringComparison]::OrdinalIgnoreCase) -or $cursor.Day -ne $today -or $cursor.LocalDay -ne $localToday)){
  if($null -ne $cursor.Enumerator){try{$cursor.Enumerator.Dispose()}catch{}}
  $cursor=$null
 }
 try{
  $rootAttributes=[IO.File]::GetAttributes($sessionsDirectory)
  if(($rootAttributes -band [IO.FileAttributes]::Directory) -eq 0 -or ($rootAttributes -band [IO.FileAttributes]::ReparsePoint) -ne 0){throw 'Unavailable sessions directory.'}
  if($null -eq $cursor){
   $visited=New-Object 'Collections.Generic.HashSet[string]' ([StringComparer]::OrdinalIgnoreCase)
   $days=New-Object 'Collections.Generic.List[object]'
   for($offset=0;$offset -lt 7;$offset++){
    foreach($date in @($today.AddDays(-$offset),$localToday.AddDays(-$offset))){
     $year=Join-Path $sessionsDirectory $date.ToString('yyyy',[Globalization.CultureInfo]::InvariantCulture)
     $month=Join-Path $year $date.ToString('MM',[Globalization.CultureInfo]::InvariantCulture)
     $day=Join-Path $month $date.ToString('dd',[Globalization.CultureInfo]::InvariantCulture)
     if($visited.Add($day)){$days.Add([PSCustomObject]@{Year=$year;Month=$month;Day=$day})}
    }
   }
   $cursor=[PSCustomObject]@{Root=$sessionsDirectory;Day=$today;LocalDay=$localToday;Days=$days.ToArray();Index=0;Enumerator=$null;Pending='';PassFailed=$false;ReportFailed=$false}
   $script:unindexedCursor=$cursor
  }
  while($count -lt 256 -and $bytesRead -lt 4194304){
   if($null -eq $cursor.Enumerator){
    if($cursor.Index -ge $cursor.Days.Count){$cursor.Index=0;$completedRound=$true;break}
    $entry=$cursor.Days[$cursor.Index]
    try{
     foreach($directory in @($entry.Year,$entry.Month,$entry.Day)){
      $attributes=[IO.File]::GetAttributes($directory)
      if(($attributes -band [IO.FileAttributes]::Directory) -eq 0 -or ($attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0){throw 'Unavailable dated directory.'}
     }
     $cursor.Enumerator=([IO.Directory]::EnumerateFiles($entry.Day,'rollout-*.jsonl',[IO.SearchOption]::TopDirectoryOnly)).GetEnumerator()
    }catch{
     $exception=$_.Exception
     while($null -ne $exception.InnerException){$exception=$exception.InnerException}
     if($exception -isnot [IO.FileNotFoundException] -and $exception -isnot [IO.DirectoryNotFoundException]){$failed=$true}
     $cursor.Index++;continue
    }
   }
   if($cursor.Pending){$path=[string]$cursor.Pending;$cursor.Pending=''}
   else{
    try{$hasNext=$cursor.Enumerator.MoveNext()}
    catch{$failed=$true;try{$cursor.Enumerator.Dispose()}catch{};$cursor.Enumerator=$null;$cursor.Index++;continue}
    if(-not $hasNext){try{$cursor.Enumerator.Dispose()}catch{};$cursor.Enumerator=$null;$cursor.Index++;continue}
    $path=[string]$cursor.Enumerator.Current
   }
   $count++
   $name=[IO.Path]::GetFileName($path)
   if($name -notmatch ('^rollout-\d{4}-\d{2}-\d{2}T\d{2}-\d{2}-\d{2}-(?<thread>'+ $uuid +')(?:_'+$uuid+')?\.jsonl$')){continue}
   $id=[string]$Matches.thread
   if($ambiguous.Contains($id)){continue}
   try{
    $attributes=[IO.File]::GetAttributes($path)
    if(($attributes -band ([IO.FileAttributes]::Directory -bor [IO.FileAttributes]::ReparsePoint)) -ne 0){$failed=$true;continue}
    $stream=[IO.File]::Open($path,[IO.FileMode]::Open,[IO.FileAccess]::Read,([IO.FileShare]::ReadWrite -bor [IO.FileShare]::Delete))
    try{
     $length=[int][Math]::Min([long]65536,[long]$stream.Length)
     if(($bytesRead+$length) -gt 4194304){$cursor.Pending=$path;break}
     $bytes=[byte[]]::new($length);$offset=0
     while($offset -lt $length){$read=$stream.Read($bytes,$offset,$length-$offset);if($read -le 0){throw 'Rollout changed.'};$offset+=$read;$bytesRead+=$read}
    }finally{$stream.Dispose()}
    $end=[Array]::IndexOf($bytes,[byte]10)
    if($end -lt 0){continue}
    $first=[Text.UTF8Encoding]::new($false,$true).GetString($bytes,0,$end).TrimStart([char]0xFEFF).TrimEnd([char]13)
    $record=$first|ConvertFrom-Json -ErrorAction Stop
    if([string](Prop $record 'type' '') -ne 'session_meta' -or
       -not [string]::Equals([string](Prop (Prop $record 'payload') 'id' ''),$id,[StringComparison]::OrdinalIgnoreCase)){continue}
    if($found.ContainsKey($id)){$found.Remove($id);[void]$ambiguous.Add($id);continue}
    $subagent=Codex-SubagentMetadata (Prop $record 'payload')
    if($null -ne $subagent){
     $checker='AITaskMonitor.CodexObservation.CodexRecentEventObserver' -as [type]
     if($null -eq $checker -or -not $checker::HeaderHasUniqueKeys($first)){$subagent=$null}
    }
    $found[$id]=[PSCustomObject]@{id=$id;thread_name='Задача Codex';titleGenerated=$true;unindexed=$true;path=$path;updated_at=[IO.File]::GetLastWriteTimeUtc($path).ToString('o');parentThreadId=[string](Prop $subagent 'ParentThreadId' '');agentNickname=[string](Prop $subagent 'AgentNickname' '')}
   }catch{
    $exception=$_.Exception
    while($null -ne $exception.InnerException){$exception=$exception.InnerException}
    if($exception -isnot [IO.FileNotFoundException] -and $exception -isnot [IO.DirectoryNotFoundException]){$failed=$true}
   }
  }
 }catch{
  $exception=$_.Exception
  while($null -ne $exception.InnerException){$exception=$exception.InnerException}
  $rootMissing=($exception -is [IO.FileNotFoundException] -or $exception -is [IO.DirectoryNotFoundException])
  if($rootMissing){
   $previous=Get-Variable -Scope Script -Name lastCodexTasks -ErrorAction SilentlyContinue
   $failed=$HasIndexedHistory -or ($null -ne $previous -and @($previous.Value|Where-Object {$null -ne $_}).Count -gt 0)
  }else{$failed=$true}
  if($null -ne $cursor -and $null -ne $cursor.Enumerator){try{$cursor.Enumerator.Dispose()}catch{};$cursor.Enumerator=$null}
  if($rootMissing){$cursor=$null;$script:unindexedCursor=$null}
 }
 if($null -ne $cursor){
  $cursor.PassFailed=[bool]$cursor.PassFailed -or $failed
  if($completedRound){$cursor.ReportFailed=[bool]$cursor.PassFailed;$cursor.PassFailed=$false}
  $failed=$failed -or [bool]$cursor.PassFailed -or [bool]$cursor.ReportFailed
 }
 $items=@($found.Values)
 $script:codexDiscoveryFailed=$failed
 $script:unindexedScan=[PSCustomObject]@{Root=$sessionsDirectory;Tick=$now;Items=$items;AmbiguousIDs=@($ambiguous);CheckedFiles=$count;BytesRead=$bytesRead;Failed=$failed;RootMissing=$rootMissing}
 return $items
}

function Group-CodexTasks($tasks,$links,$titles,$confirmedTerminations=@{}) {
 $uuid='^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$'
 $local=@{};$other=New-Object 'Collections.Generic.List[object]'
 foreach($task in @($tasks)){
  $id=[string](Prop $task 'Id' '')
  if([string](Prop $task 'Provider' '') -cne 'codex' -or [string](Prop $task 'Source' '') -ceq 'Codex Cloud' -or $id -notmatch $uuid){$other.Add($task);continue}
  if([bool](Prop $task 'AgentClosed' $false)){continue}
  if(-not $local.ContainsKey($id)){$local[$id]=$task}
 }
 $groups=@{};$members=@{};$resolvedRoots=@{};$invalidChains=@{}
 foreach($id in @($local.Keys)){
  if(-not $links.ContainsKey($id) -or [bool](Prop $links[$id] 'IsRoot' $false)){continue}
  $cursor=$id;$seen=@{};$trail=New-Object 'Collections.Generic.List[string]';$valid=$true
  while($links.ContainsKey($cursor)){
   if([bool](Prop $links[$cursor] 'IsRoot' $false)){break}
   if($invalidChains.ContainsKey($cursor)){$valid=$false;break}
   if($resolvedRoots.ContainsKey($cursor)){$cursor=[string]$resolvedRoots[$cursor];break}
   if($seen.ContainsKey($cursor)){$valid=$false;break}
   $seen[$cursor]=$true;$trail.Add($cursor);$reference=$links[$cursor]
   $parent=[string](Prop $reference 'ParentThreadId' '')
   if([bool](Prop $reference 'Conflict' $false) -or $parent -notmatch $uuid -or [string]::Equals($parent,$cursor,[StringComparison]::OrdinalIgnoreCase)){$valid=$false;break}
   $cursor=$parent
  }
  if(-not $links.ContainsKey($cursor)){$valid=$false}
  if($valid){foreach($item in $trail){$resolvedRoots[$item]=$cursor}}
  else{foreach($item in $trail){$invalidChains[$item]=$true}}
  if(-not $valid -or [string]::Equals($cursor,$id,[StringComparison]::OrdinalIgnoreCase)){continue}
  if(-not $groups.ContainsKey($cursor)){$groups[$cursor]=@{}}
  $groups[$cursor][$id]=$true;$members[$id]=$cursor
 }
 $hiddenRoots=@{}
 foreach($root in @($groups.Keys)){
  if($null -ne $confirmedTerminations -and $confirmedTerminations.ContainsKey($root) -and [bool]$confirmedTerminations[$root]){
   # A current active root wins over a stale terminal observation.
   if(-not $local.ContainsKey($root) -or -not [bool](Prop $local[$root] 'Active' $false)){$hiddenRoots[$root]=$true}
  }
 }
 $countsAsWorking={param($member)
  if([bool](Prop $member 'Paused' $false)){return $false}
  if([bool](Prop $member 'Active' $false)){return $true}
  if([bool](Prop $member 'AgentTurnInactive' $false)){return $false}
  return [bool](Prop $member 'AgentLastKnownActive' $false)
 }
 $result=New-Object 'Collections.Generic.List[object]'
 foreach($id in @($local.Keys)){
  if($members.ContainsKey($id) -or $hiddenRoots.ContainsKey($id)){continue}
  $task=$local[$id]
  # A verified assistant belongs to a chat even when its complete grouping
  # proof is temporarily unavailable. Never present it as its own chat.
  if([string](Prop $task 'AgentNickname' '')){continue}
  if([bool](Prop $task 'TitleGenerated' $false) -and -not [bool](Prop $task 'TitleIdentityPending' $false) -and $titles.ContainsKey($id)){
   $knownTitle=[string]$titles[$id]
   if(-not [string]::IsNullOrWhiteSpace($knownTitle) -and $knownTitle -cne 'Guardian review'){$task=$task.PSObject.Copy();$task.Title=$knownTitle;$task.TitleGenerated=$false}
  }
  if($groups.ContainsKey($id)){
   $task=$task.PSObject.Copy();$unknown=$false
   # Keep idle assistants in the relationship graph so their active
   # descendants remain attached, but do not present them as working.
   $agentIds=[string[]]@($groups[$id].Keys | Where-Object {& $countsAsWorking $local[$_]});[Array]::Sort($agentIds,[StringComparer]::OrdinalIgnoreCase)
   $agents=New-Object 'Collections.Generic.List[object]'
   foreach($member in $agentIds){$agents.Add($local[$member]);if(-not [bool](Prop $local[$member] 'Active' $false) -and -not [bool](Prop $local[$member] 'Paused' $false)){$unknown=$true}}
   $task|Add-Member -NotePropertyMembers @{RelatedAgentCount=$agentIds.Length;RelatedAgentsUnconfirmed=$unknown;RelatedAgentIds=$agentIds;RelatedAgents=$agents.ToArray()} -Force
  }
  $result.Add($task)
 }
 foreach($parent in @($groups.Keys)){
  if($local.ContainsKey($parent) -or $hiddenRoots.ContainsKey($parent)){continue}
  # A paused assistant can keep its task visible without being counted as
  # working. Preserve a last verified active member across a source failure.
  $hasWorkingAgent=$false;$hasPausedAgent=$false
  foreach($member in @($groups[$parent].Keys)){
   if(& $countsAsWorking $local[$member]){$hasWorkingAgent=$true}
   if([bool](Prop $local[$member] 'Paused' $false)){$hasPausedAgent=$true}
  }
  if(-not $hasWorkingAgent -and -not $hasPausedAgent){continue}
  $title=if($titles.ContainsKey($parent)){[string]$titles[$parent]}else{''}
  if([string]::IsNullOrWhiteSpace($title) -or $title -ceq 'Guardian review'){continue}
  $generated=$false
  $agentIds=[string[]]@($groups[$parent].Keys | Where-Object {& $countsAsWorking $local[$_]});[Array]::Sort($agentIds,[StringComparer]::OrdinalIgnoreCase)
  if($agentIds.Length -eq 0 -and -not $hasPausedAgent){continue}
  $agents=New-Object 'Collections.Generic.List[object]';$unknown=$false
  foreach($member in $agentIds){$agents.Add($local[$member]);if(-not [bool](Prop $local[$member] 'Active' $false) -and -not [bool](Prop $local[$member] 'Paused' $false)){$unknown=$true}}
  $result.Add([PSCustomObject]@{Id=$parent;Title=$title;TitleGenerated=$generated;Activity='Статус не подтверждён';ActivityGenerated=$true;ActivityObserved=$false;Active=$false;Paused=$false;Progress=$null;ProgressKind='none';ProgressBasis='task';Provider='codex';ProviderName='Codex';Status='Статус не подтверждён';Updated=[DateTime]::MinValue;Started=[DateTime]::MinValue;StartKey='';Steps=@();Source='Оценка активности';PlanConfirmed=$false;RelatedAgentCount=$agentIds.Length;RelatedAgentsUnconfirmed=$unknown;RelatedAgentIds=$agentIds;RelatedAgents=$agents.ToArray()})
 }
 foreach($task in $other){$result.Add($task)}
 return @($result.ToArray())
}

function Codex-Tasks {
 $script:codexSourcePartial=$false
 $script:codexCoverageLimited=$false
 $script:codexDiscoveryFailed=$false
 $script:codexTerminated=@{}
 $script:codexUnconfirmedEndings=@{}
 $script:codexIdentityPending=@{}
 $script:codexGroupLinks=@{};$script:codexGroupTitles=@{}
 $indexAvailable=Test-Path -LiteralPath $sessionIndex -PathType Leaf -ErrorAction Stop
 if (-not $indexAvailable -and -not (Test-Path -LiteralPath $codexHome -PathType Container -ErrorAction Stop)) {
  $cursorVariable=Get-Variable -Scope Script -Name unindexedCursor -ErrorAction SilentlyContinue
  if($null -ne $cursorVariable -and $null -ne $cursorVariable.Value -and $null -ne $cursorVariable.Value.Enumerator){try{$cursorVariable.Value.Enumerator.Dispose()}catch{}}
  $script:unindexedCursor=$null;$script:unindexedScan=$null
  if(@($script:lastCodexTasks).Count -gt 0){throw 'Codex source is unavailable.'}
  return @()
 }
 # Local journals do not prove coverage of all live tasks. Keep this separate
 # from an actual source read failure so ordinary refreshes are not errors.
 $script:codexCoverageLimited=$true
 $sessions=@()
 if($indexAvailable){$sessions=@(Codex-IndexCandidates)}
 $indexed=@{}
 if($null -eq (Get-Variable -Scope Script -Name unindexedPaths -ErrorAction SilentlyContinue)){$script:unindexedPaths=@{}}
 if($null -eq (Get-Variable -Scope Script -Name unindexedWatch -ErrorAction SilentlyContinue)){$script:unindexedWatch=@{}}
 if($null -eq (Get-Variable -Scope Script -Name unindexedBlocked -ErrorAction SilentlyContinue)){$script:unindexedBlocked=@{}}
 $previousUnindexed=@{};foreach($oldTask in @($script:lastCodexTasks)){$oldID=[string](Prop $oldTask 'Id' '');if($oldID){$previousUnindexed[$oldID]=$oldTask}}
 $identityReader='AITaskMonitor.CodexObservation.CodexRecentEventObserver' -as [type]
 foreach($session in $sessions){
  $id=[string](Prop $session 'id' '')
  $indexed[$id]=$true
  if($id){[void]$script:unindexedPaths.Remove($id);[void]$script:unindexedWatch.Remove($id);[void]$script:unindexedBlocked.Remove($id)}
 }
 $unindexedPage=@(Codex-UnindexedCandidates -HasIndexedHistory ($sessions.Count -gt 0))
 $unindexedScan=Get-Variable -Scope Script -Name unindexedScan -ErrorAction SilentlyContinue
 if($null -ne $unindexedScan -and $null -ne $unindexedScan.Value){
  foreach($ambiguousID in @(Prop $unindexedScan.Value 'AmbiguousIDs' @())){
   $ambiguousID=[string]$ambiguousID
   if(-not $ambiguousID -or $indexed.ContainsKey($ambiguousID)){continue}
   $script:unindexedBlocked[$ambiguousID]=$true;[void]$script:unindexedWatch.Remove($ambiguousID);[void]$script:unindexedPaths.Remove($ambiguousID);$script:codexIdentityPending[$ambiguousID]=$true
  }
 }
 foreach($candidate in $unindexedPage){
  $id=[string]$candidate.id
  if($indexed.ContainsKey($id)){continue}
  if($script:unindexedBlocked.ContainsKey($id)){continue}
  if($script:unindexedPaths.ContainsKey($id) -and
     -not [string]::Equals([string]$script:unindexedPaths[$id],[string]$candidate.path,[StringComparison]::OrdinalIgnoreCase)){
   $script:unindexedBlocked[$id]=$true;[void]$script:unindexedWatch.Remove($id);[void]$script:unindexedPaths.Remove($id);$script:codexIdentityPending[$id]=$true
   continue
  }
  if(-not $script:unindexedPaths.ContainsKey($id) -and $script:unindexedPaths.Count -ge 256){continue}
  $identity=if($null -ne $identityReader){$identityReader::CaptureHeaderIdentity([string]$candidate.path,$id)}else{''}
  if($identity -and -not $script:unindexedWatch.ContainsKey($id)){
   if($script:unindexedWatch.Count -ge 256){
    $evict=@($script:unindexedWatch.Keys|Where-Object {-not $previousUnindexed.ContainsKey($_)}|Select-Object -First 1)
    if($evict.Count){[void]$script:unindexedWatch.Remove([string]$evict[0])}
   }
   if($script:unindexedWatch.Count -lt 256){$script:unindexedWatch[$id]=[PSCustomObject]@{Path=[string]$candidate.path;Identity=$identity;Length=[long]-1;Stamp=[long]0}}
  }
  $indexed[$id]=$true
  $sessions+=@($candidate)
  $script:unindexedPaths[$id]=[string]$candidate.path
 }
 # A bounded directory page is not a complete refresh. Re-read only a
 # previously identified active file or a known file changed since its last
 # inspection; never transfer a task to a replacement or conflicting path.
 foreach($id in @($script:unindexedWatch.Keys)){
  if($indexed.ContainsKey($id) -or $script:unindexedBlocked.ContainsKey($id) -or $null -eq $identityReader){continue}
  $watch=$script:unindexedWatch[$id];$path=[string]$watch.Path
  try{
   $root=[IO.Path]::GetFullPath($sessionsDirectory).TrimEnd('\')+'\'
   if(-not [IO.Path]::GetFullPath($path).StartsWith($root,[StringComparison]::OrdinalIgnoreCase)){continue}
   $item=Get-Item -LiteralPath $path -ErrorAction Stop
   if(($item.Attributes -band ([IO.FileAttributes]::Directory -bor [IO.FileAttributes]::ReparsePoint)) -ne 0){throw 'Invalid retained rollout.'}
   $currentIdentity=$identityReader::CaptureHeaderIdentity($path,$id)
   if(-not $currentIdentity){$script:codexIdentityPending[$id]=$true;continue}
   $wasActive=$previousUnindexed.ContainsKey($id) -and [bool](Prop $previousUnindexed[$id] 'Active' $false)
   if($currentIdentity -ceq [string]$watch.Identity -and -not $wasActive -and [long]$watch.Length -eq [long]$item.Length -and [long]$watch.Stamp -eq $item.LastWriteTimeUtc.Ticks){continue}
   $indexed[$id]=$true;$script:unindexedPaths[$id]=$path
   $sessions+=@([PSCustomObject]@{id=$id;thread_name='Задача Codex';titleGenerated=$true;unindexed=$true;path=$path;updated_at=$item.LastWriteTimeUtc.ToString('o')})
  }catch{$script:codexIdentityPending[$id]=$true}
 }
 $script:codexSourcePartial=[bool]$script:codexDiscoveryFailed
 $rolloutReader=Get-Variable -Scope Script -Name codexRolloutReader -ErrorAction SilentlyContinue
 $snapshot=$null
 if($null -ne $rolloutReader){
  if($null -ne $rolloutReader.Value -and $sessions.Count -gt 0){
   try{
    $ids=[string[]]@($sessions|ForEach-Object {[string](Prop $_ 'id' '')})
    $revisions=[string[]]@($sessions|ForEach-Object {[string](Prop $_ 'updated_at' '')})
    $snapshot=$rolloutReader.Value.Snapshot($codexHome,$ids,$revisions)
   }catch{}
  }
  Update-CodexRolloutPaths $snapshot $sessions
 }
 $codexTitles=$null
 $parentTitles=@{};$subagentRefs=@{};$groupLinks=@{};$activityIdentities=@{};$activityVersions=@{}
 $verifiedReferences=Prop $snapshot 'ParentReferences'
 $identityObserver=Get-Variable -Scope Script -Name codexRecentEventObserver -ErrorAction SilentlyContinue
 $verifiedPaths=Prop $snapshot 'Paths'
 foreach($session in $sessions){
  $parentId=[string](Prop $session 'id' '');$parentTitle=[string](Prop $session 'thread_name' '')
  if($parentId -and -not [string]::IsNullOrWhiteSpace($parentTitle) -and $parentTitle -cne 'Guardian review' -and -not [bool](Prop $session 'titleGenerated' $false)){$parentTitles[$parentId]=$parentTitle}
  # A paged discovery result can contain competing rollouts for the same ID.
  # Use its parent and nickname only after the reader and observer agree on
  # the selected file identity; otherwise the separate title stays neutral.
  $check=$null
  if($null -ne $identityObserver -and $null -ne $identityObserver.Value -and $null -ne $verifiedPaths -and $verifiedPaths.ContainsKey($parentId)){
   try{
    $check=$identityObserver.Value.Snapshot($parentId,[string]$verifiedPaths[$parentId])
    if([bool]$check.BaselineReady -and [string]$check.IdentityToken){$activityIdentities[$parentId]=[string]$check.IdentityToken;$activityVersions[$parentId]=$check}
   }catch{}
  }
  if($null -ne $verifiedReferences -and $verifiedReferences.ContainsKey($parentId)){
   $verified=$verifiedReferences[$parentId];$identityMatches=$false
   if(-not [bool](Prop $verified 'Conflict' $false) -and $null -ne $check -and $activityIdentities.ContainsKey($parentId) -and [string](Prop $verified 'IdentityToken' '')){
    $identityMatches=$activityIdentities[$parentId] -ceq [string]$verified.IdentityToken
   }
   if($identityMatches){$groupLinks[$parentId]=$verified;if(-not [bool](Prop $verified 'IsRoot' $false)){$subagentRefs[$parentId]=$verified}}
   else{$groupLinks[$parentId]=[PSCustomObject]@{Conflict=$true};[void]$subagentRefs.Remove($parentId)}
  }
 }
 # Before first grouping a root, verify all matching local rollouts. A later
 # incomplete scan may retain only the already verified paths and identities.
 if($null -eq (Get-Variable -Scope Script -Name codexVerifiedGroups -ErrorAction SilentlyContinue)){$script:codexVerifiedGroups=@{}}
 foreach($knownRoot in @($script:codexVerifiedGroups.Keys)){
  $known=$script:codexVerifiedGroups[$knownRoot]
  $pathChanged=$null -ne $verifiedPaths -and $verifiedPaths.ContainsKey($knownRoot) -and
   -not [string]::Equals([string]$known.Path,[string]$verifiedPaths[$knownRoot],[StringComparison]::OrdinalIgnoreCase)
  $identityChanged=$activityIdentities.ContainsKey($knownRoot) -and [string]$known.Identity -cne [string]$activityIdentities[$knownRoot]
  $explicitConflict=$groupLinks.ContainsKey($knownRoot) -and [bool](Prop $groupLinks[$knownRoot] 'Conflict' $false)
  if($pathChanged -or $identityChanged -or $explicitConflict){[void]$script:codexVerifiedGroups.Remove($knownRoot)}
 }
 $resolveGroupRoot={param([string]$id)
  $cursor=$id;$seen=@{}
  while($groupLinks.ContainsKey($cursor)){
   if($seen.ContainsKey($cursor)){return ''};$seen[$cursor]=$true
   $reference=$groupLinks[$cursor]
   if([bool](Prop $reference 'Conflict' $false)){return ''}
   if([bool](Prop $reference 'IsRoot' $false)){return $cursor}
   $parent=[string](Prop $reference 'ParentThreadId' '')
   if(-not $parent -or [string]::Equals($parent,$cursor,[StringComparison]::OrdinalIgnoreCase)){return ''}
   $cursor=$parent
  }
  return ''
 }
 $referencedParents=@{}
 foreach($reference in @($groupLinks.Values)){
  if(-not [bool](Prop $reference 'Conflict' $false) -and -not [bool](Prop $reference 'IsRoot' $false)){
   $candidate=[string](Prop $reference 'ParentThreadId' '');if($candidate){$referencedParents[$candidate]=$true}
  }
 }
 $rootReader=Get-Variable -Scope Script -Name codexRootEvidenceReader -ErrorAction SilentlyContinue
 foreach($candidate in @($referencedParents.Keys)){
  if(-not $groupLinks.ContainsKey($candidate) -or -not [bool](Prop $groupLinks[$candidate] 'IsRoot' $false)){continue}
  $agreed=$false;$proof=$null
  if($null -ne $rootReader -and $null -ne $rootReader.Value -and $null -ne $verifiedPaths -and
     $verifiedPaths.ContainsKey($candidate) -and $activityIdentities.ContainsKey($candidate)){
   try{$proof=$rootReader.Value.Snapshot($candidate,[string]$verifiedPaths[$candidate],[string]$activityIdentities[$candidate]);$agreed=[bool]$proof.Complete -and [bool]$proof.RootsAgree}catch{}
  }
  if($agreed){
   $members=@{}
   foreach($member in @($groupLinks.Keys)){
    if($member -ceq $candidate -or (& $resolveGroupRoot $member) -cne $candidate -or
       -not $verifiedPaths.ContainsKey($member) -or -not $activityIdentities.ContainsKey($member) -or
       [string](Prop $groupLinks[$member] 'EdgeStatus' '') -ceq 'closed'){continue}
    $members[$member]=[PSCustomObject]@{Parent=[string](Prop $groupLinks[$member] 'ParentThreadId' '');Path=[string]$verifiedPaths[$member];Identity=[string]$activityIdentities[$member]}
   }
   if($script:codexVerifiedGroups.Count -ge 256 -and -not $script:codexVerifiedGroups.ContainsKey($candidate)){$script:codexVerifiedGroups.Clear()}
   $script:codexVerifiedGroups[$candidate]=[PSCustomObject]@{Path=[string]$verifiedPaths[$candidate];Identity=[string]$activityIdentities[$candidate];Members=$members}
  }else{
   $complete=[bool](Prop $proof 'Complete' $false)
   $prior=if($script:codexVerifiedGroups.ContainsKey($candidate)){$script:codexVerifiedGroups[$candidate]}else{$null}
   $sameRoot=$null -ne $prior -and $null -ne $verifiedPaths -and $verifiedPaths.ContainsKey($candidate) -and $activityIdentities.ContainsKey($candidate) -and
    [string]::Equals([string]$prior.Path,[string]$verifiedPaths[$candidate],[StringComparison]::OrdinalIgnoreCase) -and [string]$prior.Identity -ceq [string]$activityIdentities[$candidate]
   if($complete -or -not $sameRoot){
    if($complete){[void]$script:codexVerifiedGroups.Remove($candidate)}
    $groupLinks[$candidate]=[PSCustomObject]@{Conflict=$true}
   }else{
    foreach($member in @($groupLinks.Keys)){
     if($member -ceq $candidate -or (& $resolveGroupRoot $member) -cne $candidate){continue}
     if([string](Prop $groupLinks[$member] 'EdgeStatus' '') -ceq 'closed'){[void]$prior.Members.Remove($member);continue}
     $old=if($prior.Members.ContainsKey($member)){$prior.Members[$member]}else{$null}
     $sameMember=$null -ne $old -and $verifiedPaths.ContainsKey($member) -and $activityIdentities.ContainsKey($member) -and
      [string]$old.Parent -ceq [string](Prop $groupLinks[$member] 'ParentThreadId' '') -and
      [string]::Equals([string]$old.Path,[string]$verifiedPaths[$member],[StringComparison]::OrdinalIgnoreCase) -and
      [string]$old.Identity -ceq [string]$activityIdentities[$member]
     if(-not $sameMember){[void]$prior.Members.Remove($member);$groupLinks[$member]=[PSCustomObject]@{Conflict=$true}}
    }
   }
  }
 }
 $titleReader=Get-Variable -Scope Script -Name codexTitleReader -ErrorAction SilentlyContinue
 if($null -ne $titleReader -and $null -ne $titleReader.Value -and $sessions.Count -gt 0){
  try{
   $parentIds=@($subagentRefs.Values | ForEach-Object {[string]$_.ParentThreadId} | Where-Object {$_})
   $sessionIds=@($sessions | Sort-Object -Property @{Expression={[string](Prop $_ 'updated_at' '')};Descending=$true} |
    ForEach-Object {[string](Prop $_ 'id' '')})
   $titleIds=[string[]]@(($parentIds+$sessionIds) | Select-Object -Unique -First 256)
   $codexTitles=$titleReader.Value.Snapshot($codexHome,$titleIds)
  }catch{}
 }
 $discoveryVariable=Get-Variable -Scope Script -Name 'sessionDiscovery' -ErrorAction SilentlyContinue
 if ($null -ne $discoveryVariable -and $null -ne $discoveryVariable.Value) {
  $cache=$discoveryVariable.Value
  [Threading.Monitor]::Enter($cache.Gate)
  try {
   $cache.DatedMisses.Clear()
   $versions=@{}
   $newActivity=$false
   foreach ($session in $sessions) {
    $id=[string](Prop $session 'id' '')
    if ($id -notmatch '^[A-Za-z0-9_-]{1,128}$') { continue }
    $updated=[string](Prop $session 'updated_at' '')
    $versions[$id]=$updated
    if (-not $cache.Files.ContainsKey($id) -and
        (-not $cache.IndexVersions.ContainsKey($id) -or $cache.IndexVersions[$id] -cne $updated)) { $newActivity=$true }
   }
   $cache.IndexVersions=$versions
   if ($newActivity) {
    $cache.RetrySeconds=5
    $cache.HotUntilTicks=[Diagnostics.Stopwatch]::GetTimestamp()+([long][Diagnostics.Stopwatch]::Frequency * 30)
   }
  } finally {
   [Threading.Monitor]::Exit($cache.Gate)
  }
 }
 $manual = Manual-Tasks $sessions
 $items = New-Object Collections.Generic.List[object]
 foreach ($session in $sessions) {
  $id = [string]$session.id; $title = [string]$session.thread_name
  if($title -eq "Guardian review"){continue}
  $titleGenerated=[bool](Prop $session 'titleGenerated' $false)
  if(($titleGenerated -or [string]::IsNullOrWhiteSpace($title)) -and $null -ne $codexTitles -and $codexTitles.ContainsKey($id)){$title=[string]$codexTitles[$id];$titleGenerated=$false}
  if(($titleGenerated -or [string]::IsNullOrWhiteSpace($title)) -and $subagentRefs.ContainsKey($id)){
   $parentId=[string]$subagentRefs[$id].ParentThreadId;$agentName=[string]$subagentRefs[$id].AgentNickname
   $parentTitle=if($parentTitles.ContainsKey($parentId)){$parentTitles[$parentId]}elseif($null -ne $codexTitles -and $codexTitles.ContainsKey($parentId)){$codexTitles[$parentId]}else{''}
   if(-not [string]::IsNullOrWhiteSpace($parentTitle) -and $parentTitle -cne 'Guardian review' -and $agentName){$agentWord=if($script:resolvedLanguage -eq 'en'){'agent'}else{'агент'};$title="$parentTitle ($agentWord $agentName)";$titleGenerated=$false}
  }
  if([string]::IsNullOrWhiteSpace($title)){$title='Задача Codex';$titleGenerated=$true}
  $unindexed=[bool](Prop $session 'unindexed' $false)
  if($title -eq "Guardian review"){continue}
  $agentLink=if($groupLinks.ContainsKey($id) -and -not [bool](Prop $groupLinks[$id] 'Conflict' $false)){$groupLinks[$id]}else{$null}
  if($null -ne $agentLink -and [string](Prop $agentLink 'EdgeStatus' '') -ceq 'closed'){$script:codexTerminated[$id]=$true;continue}
  $agentPath=if($null -ne $verifiedPaths -and $verifiedPaths.ContainsKey($id)){[string]$verifiedPaths[$id]}else{''}
  $agentIdentity=if($activityIdentities.ContainsKey($id)){$activityIdentities[$id]}else{''}
  if(-not $agentIdentity){
   # A rollout lookup can temporarily lose its selected path as well as its
   # identity. Keep an already verified assistant internal in either case;
   # an unrelated, never-identified root remains eligible for display.
   $previouslyVerifiedAssistant=$false
   foreach($previous in @($script:lastCodexTasks)){
    if([string](Prop $previous 'Id' '') -cne $id){continue}
    if([bool](Prop $previous 'PreviouslyVerifiedAssistantPending' $false) -or
       (([bool](Prop $previous 'AgentKnownOpen' $false) -or [string](Prop $previous 'AgentNickname' '')) -and
        [string](Prop $previous 'ActivityPath' '') -and [string](Prop $previous 'ActivityIdentity' ''))){$previouslyVerifiedAssistant=$true}
    break
   }
   if($previouslyVerifiedAssistant){$script:codexUnconfirmedEndings[$id]=$true;$script:codexIdentityPending[$id]=$true;continue}
  }
  if($agentPath -and $script:codexObservedStarts.ContainsKey($id)){
   $priorStart=$script:codexObservedStarts[$id]
   if([string]::Equals([string]$priorStart.Path,$agentPath,[StringComparison]::OrdinalIgnoreCase) -and [string](Prop $priorStart 'Identity' '')){
    if(-not $agentIdentity){
     # Do not reuse a cached start while the identity of its file is unknown.
     $script:codexUnconfirmedEndings[$id]=$true
     $script:codexIdentityPending[$id]=$true
     continue
    }
    if([string]$priorStart.Identity -cne $agentIdentity){
     # The previous record belongs to a different source and cannot be retained.
     $script:codexTerminated[$id]=$true
     [void]$script:codexObservedStarts.Remove($id);[void]$script:codexTerminalChecks.Remove($id);[void]$script:observedCodex.Remove($id)
     foreach($cacheName in @('lifecycleState','planCache')){$cache=Get-Variable -Scope Script -Name $cacheName -ErrorAction SilentlyContinue;if($null -ne $cache -and $null -ne $cache.Value){[void]$cache.Value.Remove($agentPath)}}
     $confirmations=Get-Variable -Scope Script -Name planConfirmations -ErrorAction SilentlyContinue;if($null -ne $confirmations -and $null -ne $confirmations.Value){[void]$confirmations.Value.Remove($id)}
    }
   }
  }
  $retainedWatch=if($unindexed -and $script:unindexedWatch.ContainsKey($id)){$script:unindexedWatch[$id]}else{$null}
  if($null -ne $retainedWatch -and $null -ne $identityReader){
   $watchPath=[string]$retainedWatch.Path
   $verified=$identityReader::CaptureHeaderIdentity($watchPath,$id)
   if(-not $verified){$script:codexIdentityPending[$id]=$true;continue}
   if($verified -cne [string]$retainedWatch.Identity){
    # A different file at the same path must be checked independently before
    # it can replace the old task, even if size and timestamp are unchanged.
    $sameVerifiedPath=$agentPath -and [string]::Equals($watchPath,$agentPath,[StringComparison]::OrdinalIgnoreCase)
    if(-not $sameVerifiedPath -or -not $agentIdentity -or $agentIdentity -cne $verified){$script:codexIdentityPending[$id]=$true;continue}
    $script:codexTerminated[$id]=$true
    foreach($name in @('codexObservedStarts','codexTerminalChecks','observedCodex','planConfirmations','codexVerifiedGroups')){$cache=Get-Variable -Scope Script -Name $name -ErrorAction SilentlyContinue;if($null -ne $cache -and $null -ne $cache.Value){[void]$cache.Value.Remove($id)}}
    $retainedWatch.Identity=$verified;$retainedWatch.Length=[long]-1;$retainedWatch.Stamp=[long]0
   }
   # Same-size in-place rewrites must not reuse a cached start or plan.
   foreach($cacheName in @('lifecycleState','planCache')){$cache=Get-Variable -Scope Script -Name $cacheName -ErrorAction SilentlyContinue;if($null -ne $cache -and $null -ne $cache.Value){[void]$cache.Value.Remove($watchPath)}}
  }
  # A verified parent referenced by an assistant needs its own lifecycle
  # checked even when its index entry and journal predate monitor startup.
  $verifiedReferencedParent=$false
  if($referencedParents.ContainsKey($id) -and $null -ne $verifiedReferences -and $verifiedReferences.ContainsKey($id) -and $agentPath -and $agentIdentity){
   $rootReference=$verifiedReferences[$id]
   $verifiedReferencedParent=[bool](Prop $rootReference 'IsRoot' $false) -and -not [bool](Prop $rootReference 'Conflict' $false) -and
    [string](Prop $rootReference 'IdentityToken' '') -ceq $agentIdentity
  }
  $verifiedAssistantReference=$null -ne $agentLink -and -not [bool](Prop $agentLink 'IsRoot' $false) -and $agentPath -and $agentIdentity
  $threadState = Thread-State $id ($unindexed -or $verifiedReferencedParent) ([bool]$verifiedAssistantReference)
  if($null -ne $retainedWatch -and $null -ne $identityReader){
   $verified=$identityReader::CaptureHeaderIdentity($watchPath,$id)
   if(-not $verified){$script:codexIdentityPending[$id]=$true;continue}
   if($verified -cne [string]$retainedWatch.Identity){$script:codexIdentityPending[$id]=$true;continue}
   try{$checkedFile=Get-Item -LiteralPath $watchPath -ErrorAction Stop}catch{$script:codexIdentityPending[$id]=$true;continue}
   if([long]$checkedFile.Length -ne [long](Prop $threadState 'ObservedLength' -1) -or $checkedFile.LastWriteTimeUtc.Ticks -ne [long](Prop $threadState 'ObservedStamp' 0)){$script:codexIdentityPending[$id]=$true;continue}
   $retainedWatch.Length=[long]$checkedFile.Length;$retainedWatch.Stamp=[long]$checkedFile.LastWriteTimeUtc.Ticks
  }
  $longProof=$null
  if($threadState.State -eq 'unknown' -and -not [bool]$threadState.HasStartMarker -and $agentPath -and $agentIdentity -and
     [long](Prop $threadState 'ObservedLength' 0) -gt 2097152 -and $null -ne $identityObserver -and $null -ne $identityObserver.Value){
   try{
    $selectedPath=Session-File $id
    $longLock=Lock-State (Join-Path $lockDirectory "$id.lock")
     $eligible=$unindexed -or $verifiedReferencedParent -or $verifiedAssistantReference -or $longLock -eq 'present' -or $threadState.UpdatedUtc -ge $script:monitorStartedUtc
    if($eligible -and [string]::Equals($selectedPath,$agentPath,[StringComparison]::OrdinalIgnoreCase)){
     $candidateProof=$identityObserver.Value.LongLifecycle($id,$agentPath,$agentIdentity)
     if([bool](Prop $candidateProof 'Ready' $false) -and [string](Prop $candidateProof 'IdentityToken' '') -ceq $agentIdentity -and
        [string](Prop $candidateProof 'TurnId' '') -and [string](Prop $candidateProof 'Lifecycle' '') -in @('task_started','task_complete','turn_aborted')){
      $proofFile=Get-Item -LiteralPath $agentPath -ErrorAction Stop
      $currentProof=[long]$proofFile.Length -eq [long]$candidateProof.FileLength -and $proofFile.LastWriteTimeUtc.Ticks -eq [long]$candidateProof.LastWriteUtcTicks
      $advancedProof=$false
      if(-not $currentProof -and [string](Prop $candidateProof 'AnchorDigest' '') -cmatch '^[0-9A-F]{64}$'){
       try{
        $advanced=$identityObserver.Value.AdvanceLongSnapshot($id,$agentPath,$agentIdentity,$candidateProof)
        if([bool](Prop $advanced 'Ready' $false) -and [string](Prop $advanced 'IdentityToken' '') -ceq $agentIdentity -and
           [string](Prop $advanced 'TurnId' '') -and [string](Prop $advanced 'Lifecycle' '') -in @('task_started','task_complete','turn_aborted') -and
           [string](Prop $advanced 'AnchorDigest' '') -cmatch '^[0-9A-F]{64}$'){
         $candidateProof=$advanced;$advancedProof=$true;$proofFile=Get-Item -LiteralPath $agentPath -ErrorAction Stop
        }
       }catch{}
      }
      if(($currentProof -or ($advancedProof -and [long]$proofFile.Length -ge [long]$candidateProof.FileLength -and
          $proofFile.LastWriteTimeUtc.Ticks -ge [long]$candidateProof.LastWriteUtcTicks)) -and
         (Test-CodexBenignTokenSuffix $agentPath $id $agentIdentity $candidateProof)){
       $proofLifecycle=[string]$candidateProof.Lifecycle
       $startedTicks=[long](Prop $candidateProof 'StartedUtcTicks' 0)
       $proofStarted=if($startedTicks -ge [DateTime]::MinValue.Ticks -and $startedTicks -le [DateTime]::MaxValue.Ticks){[DateTime]::new($startedTicks,[DateTimeKind]::Utc)}else{[DateTime]::MinValue}
       $threadState=[PSCustomObject]@{State=$(if($proofLifecycle -eq 'task_complete'){'completed'}elseif($proofLifecycle -eq 'turn_aborted'){'interrupted'}else{'unknown'});
        HasStartMarker=($proofLifecycle -eq 'task_started');AmbiguousTerminal=$false;UpdatedUtc=$proofFile.LastWriteTimeUtc;
        ObservedLength=[long]$candidateProof.FileLength;ObservedStamp=[long]$candidateProof.LastWriteUtcTicks;StartKey=('turn:'+[string]$candidateProof.TurnId);
        StartedUtc=$proofStarted;LockState=$longLock}
       $longProof=$candidateProof
      }
     }
    }
   }catch{}
  }
  $knownAgent=$null -ne $agentLink -and -not [bool](Prop $agentLink 'IsRoot' $false) -and [string](Prop $agentLink 'EdgeStatus' '') -ceq 'open'
  if(-not $knownAgent -and $null -ne $agentLink -and -not [bool](Prop $agentLink 'IsRoot' $false) -and $agentPath -and $agentIdentity){
   foreach($previous in @($script:lastCodexTasks)){
    if([string](Prop $previous 'Id' '') -ceq $id -and [bool](Prop $previous 'AgentKnownOpen' $false) -and
       [string]::Equals([string](Prop $previous 'ActivityPath' ''),$agentPath,[StringComparison]::OrdinalIgnoreCase) -and
       [string](Prop $previous 'ActivityIdentity' '') -ceq $agentIdentity){$knownAgent=$true;break}
   }
  }
  if($knownAgent -and $threadState.State -in @('completed','interrupted')){
   # A terminal can hide an assistant only after the selected file, turn and
   # later database lookup agree. Until then retain its last verified state.
   $previousAgent=$null
   foreach($previous in @($script:lastCodexTasks)){
    if([string](Prop $previous 'Id' '') -ceq $id -and $agentPath -and $agentIdentity -and
       [string]::Equals([string](Prop $previous 'ActivityPath' ''),$agentPath,[StringComparison]::OrdinalIgnoreCase) -and
       [string](Prop $previous 'ActivityIdentity' '') -ceq $agentIdentity){$previousAgent=$previous;break}
   }
   $inactive=$agentPath -and $agentIdentity -and (Confirm-CodexTerminal $id $threadState $agentPath $agentIdentity $true)
   if(-not $inactive -and $null -ne $previousAgent -and [bool](Prop $previousAgent 'AgentTurnInactive' $false) -and
      [string](Prop $previousAgent 'AgentTurnEvidenceKey' '') -and
      [string](Prop $previousAgent 'AgentTurnEvidenceKey' '') -ceq [string](Prop $threadState 'StartKey' '')){$inactive=$true}
   $lastKnownActive=-not $inactive -and $null -ne $previousAgent -and -not [bool](Prop $previousAgent 'Paused' $false) -and
    ([bool](Prop $previousAgent 'Active' $false) -or [bool](Prop $previousAgent 'AgentLastKnownActive' $false))
   $agentStart=[string](Prop $threadState 'StartKey' '')
   $agentLast=if($agentPath -and $agentIdentity){Codex-LastAgentActivity $id $agentStart $agentPath $agentIdentity $activityVersions[$id] $longProof}else{''}
   $items.Add([PSCustomObject]@{Id=$id;Title=$title;TitleGenerated=$titleGenerated;Activity='';AgentLastActivity=$agentLast;AgentKnownOpen=$true;AgentTurnInactive=[bool]$inactive;AgentTurnEvidenceKey=$(if($inactive){$agentStart}else{''});AgentLastKnownActive=[bool]$lastKnownActive;ActivityGenerated=$true;ActivityObserved=$false;ActivityPath=$agentPath;ActivityIdentity=$agentIdentity;Active=$false;Paused=$false;Progress=$null;ProgressKind='none';ProgressBasis='task';Provider='codex';ProviderName='Codex';Status='Статус не подтверждён';Updated=[DateTime]::MinValue;Started=[DateTime]::MinValue;StartKey='';Steps=@();Source='Оценка активности';PlanConfirmed=$false;AgentNickname=[string](Prop $agentLink 'AgentNickname' '')})
   continue
  }
  $recentObserved=$false;$currentPath=''
  if($null -ne $rolloutReader){
   $currentPath=Session-File $id
   $observer=Get-Variable -Scope Script -Name codexRecentEventObserver -ErrorAction SilentlyContinue
   if($threadState.State -eq 'unknown' -and -not $threadState.HasStartMarker -and
      $null -ne $observer -and $null -ne $observer.Value -and
      $script:codexRolloutPaths.ContainsKey($id) -and
      [string]::Equals([string]$script:codexRolloutPaths[$id],$currentPath,[StringComparison]::OrdinalIgnoreCase)){
    try{$recentObserved=[bool]$observer.Value.Snapshot($id,$currentPath).HasEvent}catch{}
   }
   if($script:codexObservedStarts.ContainsKey($id) -and
      -not [string]::Equals([string]$script:codexObservedStarts[$id].Path,$currentPath,[StringComparison]::OrdinalIgnoreCase)){
    # A fallback path is not evidence that the observed rollout was replaced.
    # Preserve its start and let Source-Snapshot retain the prior card until
    # a newly verified path is available.
    if(-not $script:codexRolloutPaths.ContainsKey($id)){
     if($threadState.State -in @('completed','interrupted') -or [bool](Prop $threadState 'AmbiguousTerminal' $false)){$script:codexUnconfirmedEndings[$id]=$true}
     continue
    }
    [void]$script:codexObservedStarts.Remove($id);[void]$script:codexTerminalChecks.Remove($id)
   }
   if($threadState.State -in @('completed','interrupted') -or [bool](Prop $threadState 'AmbiguousTerminal' $false)){
    $sourceIdentity=if($activityIdentities.ContainsKey($id)){$activityIdentities[$id]}else{''}
    if($threadState.State -in @('completed','interrupted') -and $sourceIdentity -and (Confirm-CodexTerminal $id $threadState $currentPath $sourceIdentity)){
     $script:codexTerminated[$id]=$true
     [void]$script:codexVerifiedGroups.Remove($id)
     $openChild=$false
     foreach($reference in @($groupLinks.Values)){
      if(-not [bool](Prop $reference 'Conflict' $false) -and [string](Prop $reference 'ParentThreadId' '') -ceq $id -and [string](Prop $reference 'EdgeStatus' '') -cne 'closed'){$openChild=$true;break}
     }
     if($openChild){$script:observedCodex[$id]=$true}else{[void]$script:observedCodex.Remove($id);[void]$script:codexObservedStarts.Remove($id);[void]$script:codexTerminalChecks.Remove($id)}
     continue
    }
    # Until both the same turn/file identity and a later database lookup are
    # verified, a terminal does not prove that a newer rollout is absent.
    if(-not ($recentObserved -and $threadState.State -eq 'unknown' -and [bool](Prop $threadState 'AmbiguousTerminal' $false))){
     $script:codexUnconfirmedEndings[$id]=$true
     continue
    }
   }elseif($currentPath -and $threadState.State -eq 'unknown' -and $threadState.HasStartMarker -and $threadState.StartKey){
    $startIdentity=if($activityIdentities.ContainsKey($id) -and $script:codexRolloutPaths.ContainsKey($id)){$activityIdentities[$id]}else{''}
    $prefixLength=[long](Prop $threadState 'ObservedLength' 0);$prefixDigest=''
    $prefixVersionLength=$prefixLength;$prefixVersionStamp=[long](Prop $threadState 'ObservedStamp' 0)
    $previousStart=if($script:codexObservedStarts.ContainsKey($id)){$script:codexObservedStarts[$id]}else{$null}
    if($null -ne $previousStart -and [string]$previousStart.StartKey -ceq [string]$threadState.StartKey -and
       [string]::Equals([string]$previousStart.Path,$currentPath,[StringComparison]::OrdinalIgnoreCase) -and
       [string](Prop $previousStart 'Identity' '') -ceq $startIdentity -and [bool](Prop $previousStart 'HasLiveObservation' $false)){
     $prefixLength=[long](Prop $previousStart 'PrefixLength' 0);$prefixDigest=[string](Prop $previousStart 'PrefixDigest' '')
     $prefixVersionLength=[long](Prop $previousStart 'PrefixVersionLength' 0);$prefixVersionStamp=[long](Prop $previousStart 'PrefixVersionStamp' 0)
    }
    if(-not $prefixDigest -and $null -ne $agentLink -and -not [bool](Prop $agentLink 'IsRoot' $false) -and $startIdentity -and $prefixLength -gt 0){
     try{
      $prefixReader=Get-Variable -Scope Script -Name codexRecentEventObserver -ErrorAction SilentlyContinue
      if($null -ne $prefixReader -and $null -ne $prefixReader.Value){
       $baseline=$prefixReader.Value.LifecyclePrefix($id,$currentPath,$startIdentity,$prefixLength,$prefixVersionLength,$prefixVersionStamp,$true)
       $currentLength=[long](Prop $threadState 'ObservedLength' 0);$currentStamp=[long](Prop $threadState 'ObservedStamp' 0)
       if([bool](Prop $baseline 'Invalid' $false) -and [bool](Prop $threadState 'StartObservedInTail' $false) -and
          ($currentLength -ne $prefixVersionLength -or $currentStamp -ne $prefixVersionStamp)){
        $prefixLength=$currentLength;$prefixVersionLength=$currentLength;$prefixVersionStamp=$currentStamp
        $baseline=$prefixReader.Value.LifecyclePrefix($id,$currentPath,$startIdentity,$prefixLength,$prefixVersionLength,$prefixVersionStamp,$true)
       }
       if([bool](Prop $baseline 'Ready' $false)){$prefixDigest=[string](Prop $baseline 'Digest' '')}
      }
     }catch{}
    }
    $script:codexObservedStarts[$id]=[PSCustomObject]@{Path=$currentPath;StartKey=[string]$threadState.StartKey;Identity=$startIdentity;
     HasLiveObservation=($null -ne $agentLink -and -not [bool](Prop $agentLink 'IsRoot' $false));PrefixLength=$prefixLength;PrefixDigest=$prefixDigest;
     PrefixVersionLength=$prefixVersionLength;PrefixVersionStamp=$prefixVersionStamp;
     TerminalProofKey='';TerminalVersionLength=[long]0;TerminalVersionStamp=[long]0}
    [void]$script:codexTerminalChecks.Remove($id)
   }
  }
  if($threadState.State -in @('completed','interrupted')){$script:codexTerminated[$id]=$true}
  if($recentObserved){$script:observedCodex[$id]=$true}
  $uncertain = Codex-Uncertain $id $threadState
  # A start observed for this task without a matching terminal is treated as
  # working. A live writer/operation itself is not inferred from the rollout.
   $eventActive = $threadState.State -eq "active" -or ($uncertain -and [bool]$threadState.HasStartMarker)
  if($eventActive){$uncertain=$false}
  if($threadState.State -in @("interrupted","unobserved")){
   if($unindexed){
    $oldPath=[string]$script:unindexedPaths[$id];[void]$script:unindexedPaths.Remove($id)
    foreach($cacheName in @('lifecycleState','planCache')){$item=Get-Variable -Scope Script -Name $cacheName -ErrorAction SilentlyContinue;if($null -ne $item -and $null -ne $item.Value -and $oldPath){[void]$item.Value.Remove($oldPath)}}
   }
   continue
  }
  $observationOnly=$uncertain -and -not $threadState.HasStartMarker
  $override = if($observationOnly){$null}elseif ($manual.ContainsKey($id)) { $manual[$id] } elseif ($manual.ContainsKey("title:$title")) { $manual["title:$title"] } else { $null }
  $paused = $false; $steps = @(); $source = "Оценка активности"; $planConfirmed=$true
  if ($null -ne $override) {
   $title = [string](Prop $override "title" $title)
   if($null -ne $override.PSObject.Properties['title']){$titleGenerated=$false}
   $paused = [bool](Prop $override "paused" $false)
   $steps = @(Prop $override "steps" @())
   if ($steps.Count -gt 0) { $source = "План задачи" }
  }
  $uncertain=$uncertain -and -not $paused
  if ($steps.Count -eq 0 -and ($eventActive -or ($uncertain -and -not $observationOnly))) {
   $steps = @(Codex-Plan $id)
   if ($steps.Count -gt 0) {
    $source = "План Codex"
    if($null -ne (Get-Variable -Scope Script -Name planConfirmations -ErrorAction SilentlyContinue) -and $script:planConfirmations.ContainsKey($id)){$planConfirmed=[bool]$script:planConfirmations[$id]}
   }
  }
  $running = $eventActive -and -not $paused
  $status = if ($paused) { "На паузе" } elseif ($running) { "В работе" } elseif ($uncertain) { "Статус не подтверждён" } else { "Ожидает" }
  $progress=$null; $progressKind="none"; $progressBasis="task"
  if($steps.Count -gt 0){$progress=Plan-Progress $steps 0;$progressKind="exact";$progressBasis="steps"}
  if ($null -ne $override) {
   $value = Prop $override "progress"
   if ($null -ne $value) {
    $progress = [Math]::Max(0, [Math]::Min(100, [int]$value))
    $progressKind=[string](Prop $override "progressKind" "approximate")
    $progressBasis="task"
    if($progressKind -notin @("exact","approximate")){$progressKind="approximate"}
   }
   if(-not $uncertain){$status = [string](Prop $override "status" $status)}
  }
  if ($steps.Count -gt 0) {
   $doneCount = @($steps | Where-Object { [string](Prop $_ "status" "pending") -eq "done" }).Count
   if ($doneCount -eq $steps.Count) { $progress = 100; $progressKind="exact"; $progressBasis="steps" }
   elseif ($null -ne $progress -and $progress -ge 100) { $progress = 99 }
  }
  if($uncertain){$planConfirmed=$false}
  if($uncertain -or -not $planConfirmed){$progress=$null;$progressKind='none'}
  $updated = if($threadState.UpdatedUtc -ne [DateTime]::MinValue){$threadState.UpdatedUtc.ToLocalTime()}else{[DateTime]::MinValue}
  $startKey=[string](Prop $threadState "StartKey" "")
  $started=[DateTime](Prop $threadState "StartedUtc" ([DateTime]::MinValue))
  $activityGenerated=$uncertain;$activityObserved=$false
  $activity = if($uncertain){
   $observed=if($observationOnly){''}else{Codex-ObservedActivity $id $startKey}
   if($observed){$activityObserved=$true;$activityGenerated=$false;$observed}else{"Статус не подтверждён"}
  }elseif($running){$currentActivity=Codex-Activity $id;if($currentActivity){$currentActivity}else{$activityGenerated=$true;''}}else{""}
  if($unindexed -and -not $running -and -not $paused -and $status -notin @('Статус не подтверждён','Ожидает подтверждения')){
   $oldPath=[string]$script:unindexedPaths[$id];[void]$script:unindexedPaths.Remove($id)
   foreach($cacheName in @('lifecycleState','planCache')){$item=Get-Variable -Scope Script -Name $cacheName -ErrorAction SilentlyContinue;if($null -ne $item -and $null -ne $item.Value -and $oldPath){[void]$item.Value.Remove($oldPath)}}
  }
  # The child identity was verified independently of the full root proof.
  # Preserve that classification while refusing an unverified grouping.
  $agentNickname=if($subagentRefs.ContainsKey($id)){[string](Prop $subagentRefs[$id] 'AgentNickname' '')}else{''}
  if(-not $agentNickname -and $unindexed -and $null -ne $identityReader -and
     $script:unindexedWatch.ContainsKey($id) -and $script:unindexedPaths.ContainsKey($id)){
   # Parent references may lag behind discovery, even before SQLite has a row
   # for this candidate. Strict metadata and the independently watched file
   # identity classify it without removing it from background discovery.
   try{
    $earlyPath=[string](Prop $session 'path' '')
    $earlyWatch=$script:unindexedWatch[$id]
    if(-not $earlyPath -or
       -not [string]::Equals($earlyPath,[string]$script:unindexedPaths[$id],[StringComparison]::OrdinalIgnoreCase) -or
       -not [string]::Equals($earlyPath,[string](Prop $earlyWatch 'Path' ''),[StringComparison]::OrdinalIgnoreCase) -or
       -not [string]::Equals($earlyPath,[string](Session-File $id),[StringComparison]::OrdinalIgnoreCase)){throw 'Unselected unindexed rollout.'}
    $before=$identityReader::CaptureHeaderIdentity($earlyPath,$id)
    $earlyChild=Codex-ReadSubagentMetadata $id
    $after=$identityReader::CaptureHeaderIdentity($earlyPath,$id)
    if($before -and $before -ceq [string](Prop $earlyWatch 'Identity' '') -and $after -ceq $before -and
       [string]::Equals($earlyPath,[string](Session-File $id),[StringComparison]::OrdinalIgnoreCase) -and
       $null -ne $earlyChild -and [string](Prop $earlyChild 'ParentThreadId' '') -and
       [string](Prop $earlyChild 'AgentNickname' '')){
     $agentNickname=[string]$earlyChild.AgentNickname
    }
   }catch{}
  }
  $activityPath=if($currentPath -and $script:codexRolloutPaths.ContainsKey($id) -and [string]::Equals([string]$script:codexRolloutPaths[$id],$currentPath,[StringComparison]::OrdinalIgnoreCase)){$currentPath}else{''}
  $activityIdentity=if($activityPath -and $activityIdentities.ContainsKey($id)){$activityIdentities[$id]}else{''}
  $lastAvailable=if($activityPath -and $activityIdentity){Codex-LastAgentActivity $id $startKey $activityPath $activityIdentity $activityVersions[$id] $longProof}else{''}
  $isAgent=$null -ne $agentLink -and -not [bool](Prop $agentLink 'IsRoot' $false)
  $agentLast=if($isAgent){$lastAvailable}else{''};$taskLast=if($isAgent){''}else{$lastAvailable}
  $agentKnownOpen=$isAgent -and ($knownAgent -or [bool](Prop $threadState 'HasStartMarker' $false))
   $agentLastKnownActive=$isAgent -and $running
   if($isAgent -and -not $agentLastKnownActive -and -not $paused -and $agentPath -and $agentIdentity){
    foreach($previous in @($script:lastCodexTasks)){
     if([string](Prop $previous 'Id' '') -ceq $id -and
        [string]::Equals([string](Prop $previous 'ActivityPath' ''),$agentPath,[StringComparison]::OrdinalIgnoreCase) -and
        [string](Prop $previous 'ActivityIdentity' '') -ceq $agentIdentity -and
        -not [bool](Prop $previous 'Paused' $false) -and -not [bool](Prop $previous 'AgentTurnInactive' $false) -and
        ([bool](Prop $previous 'Active' $false) -or [bool](Prop $previous 'AgentLastKnownActive' $false))){$agentLastKnownActive=$true;break}
    }
   }
  if($null -ne $retainedWatch -and $null -ne $identityReader){
   $verified=$identityReader::CaptureHeaderIdentity($watchPath,$id)
   if(-not $verified){$script:codexIdentityPending[$id]=$true;continue}
   if($verified -cne [string]$retainedWatch.Identity){$script:codexIdentityPending[$id]=$true;continue}
   try{$checkedFile=Get-Item -LiteralPath $watchPath -ErrorAction Stop}catch{$script:codexIdentityPending[$id]=$true;continue}
   if([long]$checkedFile.Length -ne [long]$retainedWatch.Length -or $checkedFile.LastWriteTimeUtc.Ticks -ne [long]$retainedWatch.Stamp){$script:codexIdentityPending[$id]=$true;continue}
  }
   $items.Add([PSCustomObject]@{ Id=$id; Title=$title; TitleGenerated=$titleGenerated; Activity=$activity; TaskLastActivity=$taskLast; AgentLastActivity=$agentLast; AgentKnownOpen=$agentKnownOpen; AgentLastKnownActive=$agentLastKnownActive; ActivityGenerated=$activityGenerated; ActivityObserved=$activityObserved; ActivityPath=$activityPath; ActivityIdentity=$activityIdentity; Active=$running; Paused=$paused; Progress=$progress; ProgressKind=$progressKind; ProgressBasis=$progressBasis; Provider="codex"; ProviderName="Codex"; Status=$status; Updated=$updated; Started=$started; StartKey=$startKey; Steps=$steps; Source=$source; PlanConfirmed=$planConfirmed; AgentNickname=$agentNickname })
 }
 if($null -ne $codexTitles){foreach($parentId in @($codexTitles.Keys)){$parentTitle=[string]$codexTitles[$parentId];if(-not $parentTitles.ContainsKey($parentId) -and $parentTitle -cne 'Guardian review'){$parentTitles[$parentId]=$parentTitle}}}
 $script:codexGroupLinks=$groupLinks;$script:codexGroupTitles=$parentTitles
 $visible=@($items.ToArray())
 $runningItems = @($visible | Where-Object Active | Sort-Object Updated -Descending)
 $trackedItems = @($visible | Where-Object { -not $_.Active -and ($_.Status -in @("Статус не подтверждён","Ожидает подтверждения") -or $_.Paused) } | Sort-Object Updated -Descending)
 return @($runningItems + $trackedItems)
}

function Claude-Tasks {
 # A bounded digest records continuity, not task content. It is held in memory only.
 $readSource={
  param([string]$path,$prior)
  $stream=[IO.File]::Open($path,[IO.FileMode]::Open,[IO.FileAccess]::Read,([IO.FileShare]::ReadWrite -bor [IO.FileShare]::Delete))
  try{
   $digest={
    param([IO.Stream]$inputStream,[long]$end)
    $count=[int][Math]::Min([long]4194304,$end);$data=[byte[]]::new($count)
    [void]$inputStream.Seek($end-$count,[IO.SeekOrigin]::Begin);$read=0
    while($read -lt $count){$n=$inputStream.Read($data,$read,$count-$read);if($n -le 0){throw 'Unable to verify Claude journal continuity.'};$read+=$n}
    $sha=[Security.Cryptography.SHA256]::Create()
    try{return [Convert]::ToBase64String($sha.ComputeHash($data))}finally{$sha.Dispose()}
   }
   $length=[long]$stream.Length;$discontinuity=$false
   if($null -ne $prior){
    if($length -lt [long]$prior.Length){$discontinuity=$true}
    elseif((& $digest $stream ([long]$prior.Length)) -cne [string]$prior.EndDigest){$discontinuity=$true}
   }
   $endDigest=& $digest $stream $length
   $count=[int][Math]::Min([long]4194304,$length);$data=[byte[]]::new($count)
   $offset=$length-$count;$startsAtBoundary=$true
   if($offset -gt 0){[void]$stream.Seek($offset-1,[IO.SeekOrigin]::Begin);$startsAtBoundary=$stream.ReadByte() -eq 10}
   [void]$stream.Seek($offset,[IO.SeekOrigin]::Begin);$read=0
   while($read -lt $count){$n=$stream.Read($data,$read,$count-$read);if($n -le 0){throw 'Unable to read Claude journal.'};$read+=$n}
   if($stream.Length -lt $length -or (& $digest $stream $length) -cne $endDigest){throw 'Claude journal changed during reading.'}
   # Only completed records are parsed. A writer can be interrupted mid-record.
   $start=0
   if($length -gt 4194304){
    $discontinuity=$true
    if(-not $startsAtBoundary){
     while($start -lt $count -and $data[$start] -ne 10){$start++}
     if($start -lt $count){$start++}
    }
   }
   $end=$count;$pending=$count -gt 0 -and $data[$count-1] -ne 10
   if($pending){while($end -gt $start -and $data[$end-1] -ne 10){$end--}}
   $value=''
   if($end -gt $start){
    $encoding=[Text.UTF8Encoding]::new($false,$true)
    $value=$encoding.GetString($data,$start,$end-$start)
    if($length -le 4194304){$value=$value.TrimStart([char]0xFEFF)}
   }
   return [PSCustomObject]@{Text=$value;HasPartialLine=$pending;Discontinuity=$discontinuity;Cursor=[PSCustomObject]@{Length=$length;EndDigest=$endDigest}}
  }finally{$stream.Dispose()}
 }
 if(-not ("AITaskMonitor.Claude.Reader" -as [type])){throw "Claude event reader is unavailable."}
 if($null -eq (Get-Variable -Scope Script -Name claudeReaderSession -ErrorAction SilentlyContinue) -or $null -eq $script:claudeReaderSession){$script:claudeReaderSession=[AITaskMonitor.Claude.SessionReader]::new()}
 if($null -eq (Get-Variable -Scope Script -Name claudeLegacySourceSeen -ErrorAction SilentlyContinue)){$script:claudeLegacySourceSeen=$false}
 if($null -eq (Get-Variable -Scope Script -Name claudeCurrentSourceSeen -ErrorAction SilentlyContinue)){$script:claudeCurrentSourceSeen=$false}
 if($null -eq (Get-Variable -Scope Script -Name claudeCurrentSourceCursor -ErrorAction SilentlyContinue)){$script:claudeCurrentSourceCursor=$null}
 if($null -eq (Get-Variable -Scope Script -Name claudeLegacySourceCursor -ErrorAction SilentlyContinue)){$script:claudeLegacySourceCursor=$null}
 try{$attributes=[IO.File]::GetAttributes($claudeEventPath)}
 catch [IO.FileNotFoundException]{if($script:claudeCurrentSourceSeen -or $script:lastClaudeTasks.Count -gt 0){throw};return @()}
 catch [IO.DirectoryNotFoundException]{if($script:claudeCurrentSourceSeen -or $script:lastClaudeTasks.Count -gt 0){throw};return @()}
 if(($attributes -band [IO.FileAttributes]::Directory) -ne 0){throw "Claude event source is not a file."}
 $currentRead=& $readSource $claudeEventPath $script:claudeCurrentSourceCursor
 if($currentRead.Discontinuity){$script:claudeReaderSession.MarkSourceLoss()}
 $script:claudeCurrentSourceCursor=$currentRead.Cursor
 $tail=$currentRead.Text
 $transientUncertain=[bool]$currentRead.HasPartialLine
 $script:claudeCurrentSourceSeen=$true
 $legacyTail=""
 if($claudeLegacyEventPath){
  $legacyAttributes=$null
  try{$legacyAttributes=[IO.File]::GetAttributes($claudeLegacyEventPath)}
  catch [IO.FileNotFoundException]{if($script:claudeLegacySourceSeen){$script:claudeReaderSession.MarkSourceLoss();throw}}
  catch [IO.DirectoryNotFoundException]{if($script:claudeLegacySourceSeen){$script:claudeReaderSession.MarkSourceLoss();throw}}
  catch{$script:claudeReaderSession.MarkSourceLoss();throw}
  if($null -ne $legacyAttributes){
   if(($legacyAttributes -band [IO.FileAttributes]::Directory) -ne 0){$script:claudeReaderSession.MarkSourceLoss();throw "Claude legacy event source is not a file."}
   $script:claudeLegacySourceSeen=$true
   try{
    $legacyRead=& $readSource $claudeLegacyEventPath $script:claudeLegacySourceCursor
    if($legacyRead.Discontinuity){$script:claudeReaderSession.MarkSourceLoss()}
    $script:claudeLegacySourceCursor=$legacyRead.Cursor
    $legacyTail=$legacyRead.Text
    $transientUncertain=$transientUncertain -or [bool]$legacyRead.HasPartialLine
   }catch{$script:claudeReaderSession.MarkSourceLoss();throw}
  }
 }
 $sessions=@($script:claudeReaderSession.Read($tail,$legacyTail,[DateTime]::UtcNow,$script:monitorStartedUtc))
 $items=New-Object Collections.Generic.List[object]
 foreach($state in $sessions){
  $steps=@($state.Steps)
  $progress=$null;$kind="none"
  $planConfirmed=[bool]$state.PlanConfirmed -and -not $transientUncertain -and -not [bool]$state.RetainedPlanIncomplete
  if($steps.Count -gt 0 -and $planConfirmed){$progress=Plan-Progress $steps 0;$kind="exact"}
  $title="Задача Claude Code"
  $unconfirmed=[bool]$state.Unconfirmed -or $transientUncertain
  $activity=if($unconfirmed){"Статус не подтверждён"}else{$state.Activity}
  $status=if($unconfirmed){"Статус не подтверждён"}else{"В работе"}
  $items.Add([PSCustomObject]@{Id="claude:"+$state.Id;Title=$title;Activity=$activity;Active=(-not $unconfirmed);Paused=$false;Progress=$progress;ProgressKind=$kind;ProgressBasis=$(if($steps.Count -gt 0){"steps"}else{"task"});Provider="claude";ProviderName="Claude Code";Status=$status;Updated=$state.Updated.ToLocalTime();Started=$state.Started;StartKey=$state.StartKey;Steps=$steps;Source="Claude Code";PlanConfirmed=$planConfirmed;KnownStepCount=$(if($planConfirmed){[int]$state.KnownStepCount}else{0});KnownDoneCount=$(if($planConfirmed){[int]$state.KnownDoneCount}else{0});UnknownStepCount=$(if($planConfirmed){[int]$state.UnknownStepCount}else{$steps.Count});RetainedPlanIncomplete=[bool]$state.RetainedPlanIncomplete})
 }
 return @($items|Sort-Object Updated -Descending)
}

function Preserve-CodexTitle($task,$prior) {
 if($null -eq $task -or $null -eq $prior -or -not [bool](Prop $task 'TitleGenerated' $false) -or
    [bool](Prop $prior 'TitleGenerated' $false) -or [string]::IsNullOrWhiteSpace([string](Prop $prior 'Title' '')) -or
    [string](Prop $prior 'Title' '') -ceq 'Guardian review' -or
    -not [string]::Equals([string](Prop $task 'Id' ''),[string](Prop $prior 'Id' ''),[StringComparison]::OrdinalIgnoreCase)){return}
 $origin=[string](Prop $task 'ActivityPath' '');$identity=[string](Prop $task 'ActivityIdentity' '')
 if(-not $origin -or -not $identity -or -not [string]::Equals([string](Prop $prior 'ActivityPath' ''),$origin,[StringComparison]::OrdinalIgnoreCase) -or
    [string](Prop $prior 'ActivityIdentity' '') -cne $identity){return}
 $task.Title=[string]$prior.Title;$task.TitleGenerated=$false
}

# A verified lifecycle can move while its last safe summary is being read.
# A later complete suffix preserves that summary only when it contains no
# event that could change the selected activity or the turn.
function Test-CodexRetainedActivitySuffix([string]$path,[string]$id,[string]$identity,$before,$after) {
 $bytes=$null;$check=$null
 try{
  $start=[long](Prop $after 'FromFileLength' -1);$end=[long](Prop $after 'FileLength' -1)
  $expected=[string](Prop $after 'DeltaDigest' '')
  if($start -ne [long](Prop $before 'FileLength' -2) -or $end -lt $start -or ($end-$start) -gt 2097152 -or
     $expected -cnotmatch '^[0-9A-F]{64}$'){return $false}
  if([AITaskMonitor.CodexObservation.CodexRecentEventObserver]::CaptureHeaderIdentity($path,$id) -cne $identity){return $false}
  $sharing=[IO.FileShare]::ReadWrite -bor [IO.FileShare]::Delete
  $stream=[IO.File]::Open($path,[IO.FileMode]::Open,[IO.FileAccess]::Read,$sharing)
  try{
   if($stream.Length -lt $end){return $false}
   $bytes=[byte[]]::new([int]($end-$start));$check=[byte[]]::new($bytes.Length)
   foreach($buffer in @($bytes,$check)){
    [void]$stream.Seek($start,[IO.SeekOrigin]::Begin);$read=0
    while($read -lt $buffer.Length){$n=$stream.Read($buffer,$read,$buffer.Length-$read);if($n -le 0){return $false};$read+=$n}
   }
  }finally{$stream.Dispose()}
  $hash=[Security.Cryptography.SHA256]::Create()
  try{
   $digest=[BitConverter]::ToString($hash.ComputeHash($bytes)).Replace('-','')
   if($digest -cne $expected -or $digest -cne [BitConverter]::ToString($hash.ComputeHash($check)).Replace('-','')){return $false}
  }finally{$hash.Dispose()}
  if($bytes.Length -gt 0){
   if($bytes[$bytes.Length-1] -ne 10){return $false}
   $text=[Text.UTF8Encoding]::new($false,$true).GetString($bytes)
   # Reject even an otherwise harmless match: the full source path will
   # select a fresh safe activity once collection has recovered.
   if($text -match '"(item_completed|agent_message|message|reasoning|agent_reasoning|task_started|turn_started|task_complete|turn_complete|turn_aborted|thread_rolled_back)"'){return $false}
  }
  if([AITaskMonitor.CodexObservation.CodexRecentEventObserver]::CaptureHeaderIdentity($path,$id) -cne $identity){return $false}
  $current=Get-Item -LiteralPath $path -ErrorAction Stop
  return ([long]$current.Length -eq $end -and $current.LastWriteTimeUtc.Ticks -eq [long](Prop $after 'LastWriteUtcTicks' 0))
 }catch{return $false}
 finally{
  if($null -ne $bytes){[Array]::Clear($bytes,0,$bytes.Length)}
  if($null -ne $check){[Array]::Clear($check,0,$check.Length)}
 }
}

# Only a freshly verified path, file identity and active turn may restore a
# historical label. Work remains on the source worker; the UI fallback must
# not start a long file read when that worker is unavailable.
function Get-CodexRetainedLastActivity($task) {
 $unavailable=[PSCustomObject]@{State='unavailable';Text=''}
 try{
  $worker=Get-Variable -Scope Script -Name workerAppRoot -ErrorAction SilentlyContinue
  if($null -eq $worker -or -not $worker.Value -or [string](Prop $task 'Provider' '') -cne 'codex' -or
     [string](Prop $task 'Source' '') -ceq 'Codex Cloud'){return $unavailable}
  $id=[string](Prop $task 'Id' '');$path=[string](Prop $task 'ActivityPath' '')
  $identity=[string](Prop $task 'ActivityIdentity' '');$start=[string](Prop $task 'StartKey' '')
  if(-not $start){$start=[string](Prop $task 'RetainedTerminalStartKey' '')}
  $last=[string](Prop $task 'TaskLastActivity' '')
  if(-not $last){$last=[string](Prop $task 'AgentLastActivity' '')}
  if(-not $id -or -not $path -or -not $identity -or
     -not $start.StartsWith('turn:',[StringComparison]::Ordinal)){return $unavailable}
  $selected=Get-Variable -Scope Script -Name codexRolloutPaths -ErrorAction SilentlyContinue
  $observer=Get-Variable -Scope Script -Name codexRecentEventObserver -ErrorAction SilentlyContinue
  if($null -eq $selected -or $null -eq $selected.Value -or -not $selected.Value.ContainsKey($id) -or
     -not [string]::Equals([string]$selected.Value[$id],$path,[StringComparison]::OrdinalIgnoreCase)){
   return [PSCustomObject]@{State='identity';Text=''}
  }
  if($null -eq $observer -or $null -eq $observer.Value){return $unavailable}
  if(-not [string]::Equals((Session-File $id),$path,[StringComparison]::OrdinalIgnoreCase) -or
     [AITaskMonitor.CodexObservation.CodexRecentEventObserver]::CaptureHeaderIdentity($path,$id) -cne $identity){
   return [PSCustomObject]@{State='identity';Text=''}
  }
  $turn=$start.Substring(5)
  $proof=$observer.Value.LongLifecycle($id,$path,$identity)
  if(-not [bool](Prop $proof 'Ready' $false)){return $unavailable}
  $proof=$observer.Value.AdvanceLongSnapshot($id,$path,$identity,$proof)
  if(-not [bool](Prop $proof 'Ready' $false) -or [string](Prop $proof 'IdentityToken' '') -cne $identity){return $unavailable}
  if([string](Prop $proof 'TurnId' '') -cne $turn){return [PSCustomObject]@{State='changed';Text=''}}
  if([string](Prop $proof 'Lifecycle' '') -in @('task_complete','turn_aborted')){
   $terminal=if([string]$proof.Lifecycle -ceq 'turn_aborted'){'interrupted'}else{'completed'}
   return [PSCustomObject]@{State='ended';Text='';TerminalState=[PSCustomObject]@{State=$terminal;StartKey=$start;ObservedLength=[long]$proof.FileLength;ObservedStamp=[long]$proof.LastWriteUtcTicks}}
  }
  if([string](Prop $proof 'Lifecycle' '') -cne 'task_started'){return $unavailable}
  if(-not $last){return [PSCustomObject]@{State='same';Text=''}}
  $fresh=Codex-LastAgentActivity $id $start $path $identity $null $proof
  $after=$observer.Value.AdvanceLongSnapshot($id,$path,$identity,$proof)
  if(-not [bool](Prop $after 'Ready' $false) -or [string](Prop $after 'IdentityToken' '') -cne $identity){return $unavailable}
  if([string](Prop $after 'TurnId' '') -cne $turn){return [PSCustomObject]@{State='changed';Text=''}}
  if([string](Prop $after 'Lifecycle' '') -in @('task_complete','turn_aborted')){
   $terminal=if([string]$after.Lifecycle -ceq 'turn_aborted'){'interrupted'}else{'completed'}
   return [PSCustomObject]@{State='ended';Text='';TerminalState=[PSCustomObject]@{State=$terminal;StartKey=$start;ObservedLength=[long]$after.FileLength;ObservedStamp=[long]$after.LastWriteUtcTicks}}
  }
  if([string](Prop $after 'Lifecycle' '') -cne 'task_started' -or
     -not (Test-CodexRetainedActivitySuffix $path $id $identity $proof $after)){return $unavailable}
  if([string]::IsNullOrWhiteSpace($fresh)){return $unavailable}
  return [PSCustomObject]@{State='same';Text=$fresh}
 }catch{return $unavailable}
}

function Source-Snapshot {
 $codex=@(); $claude=@(); $external=@(); $cloud=@(); $unavailable=New-Object Collections.Generic.List[string]
 $partialConnection=New-Object Collections.Generic.List[string];$partialData=New-Object Collections.Generic.List[string]
 $codexIncomplete=$false;$confirmedTerminations=@{};$claudeConnection='disconnected'
 $fixtureProbe=Get-Variable -Scope Script -Name workerFixtureStages -ErrorAction SilentlyContinue
 if($null -ne $fixtureProbe -and $null -ne $fixtureProbe.Value){Write-WorkerFixtureStage 'codex-start'}
 try{
  $previousCodex=@($script:lastCodexTasks)
  $codex=@(Codex-Tasks)
  $previousById=@{};foreach($task in $previousCodex){$previousById[[string]$task.Id]=$task}
  foreach($task in $codex){
   $id=[string]$task.Id
   if(-not $previousById.ContainsKey($id)){continue}
   $previous=$previousById[$id]
   # Retain only the already verified child classification while its parent
   # relationship is unavailable. Never reuse it for a different rollout.
   $nickname=[string](Prop $previous 'AgentNickname' '')
   $origin=[string](Prop $task 'ActivityPath' '');$identity=[string](Prop $task 'ActivityIdentity' '')
   if(-not [string](Prop $task 'AgentNickname' '') -and $nickname -and $origin -and $identity -and
      [string](Prop $task 'Provider' '') -ceq 'codex' -and [string](Prop $previous 'Provider' '') -ceq 'codex' -and
      [string]::Equals([string](Prop $previous 'Id' ''),$id,[StringComparison]::OrdinalIgnoreCase) -and
      [string]::Equals([string](Prop $previous 'ActivityPath' ''),$origin,[StringComparison]::OrdinalIgnoreCase) -and
      [string](Prop $previous 'ActivityIdentity' '') -ceq $identity){
    if($null -ne $task.PSObject.Properties['AgentNickname']){$task.AgentNickname=$nickname}else{$task|Add-Member NoteProperty AgentNickname $nickname}
   }
   if([bool](Prop $task 'TitleGenerated' $false)){Preserve-CodexTitle $task $previous}
  }
  $codexPartial=Get-Variable -Scope Script -Name codexSourcePartial -ErrorAction SilentlyContinue
  $coverage=Get-Variable -Scope Script -Name codexCoverageLimited -ErrorAction SilentlyContinue
  if($null -ne $coverage -and [bool]$coverage.Value){$codexIncomplete=$true}
  if($null -ne $codexPartial -and $codexPartial.Value){
   $codexIncomplete=$false
   [void]$unavailable.Add('Codex')
   $discoveryFailed=Get-Variable -Scope Script -Name codexDiscoveryFailed -ErrorAction SilentlyContinue
   if($null -ne $discoveryFailed -and [bool]$discoveryFailed.Value){[void]$partialData.Add('Codex')}
  }
  if($codexIncomplete -or ($null -ne $codexPartial -and $codexPartial.Value)){
   $seenCodex=@{};foreach($task in $codex){$seenCodex[[string]$task.Id]=$true}
   $terminated=Get-Variable -Scope Script -Name codexTerminated -ErrorAction SilentlyContinue
   foreach($task in $previousCodex){
    $id=[string]$task.Id
    if($id -and -not $seenCodex.ContainsKey($id) -and ($null -eq $terminated -or $null -eq $terminated.Value -or -not $terminated.Value.ContainsKey($id))){
     $retained=@(Unconfirmed-Tasks @($task))
     $endings=Get-Variable -Scope Script -Name codexUnconfirmedEndings -ErrorAction SilentlyContinue
     $identityPending=Get-Variable -Scope Script -Name codexIdentityPending -ErrorAction SilentlyContinue
     $endingBlocked=$null -ne $endings -and $null -ne $endings.Value -and $endings.Value.ContainsKey($id)
     $identityBlocked=$null -ne $identityPending -and $null -ne $identityPending.Value -and $identityPending.Value.ContainsKey($id)
     $recovery=Get-Command Get-CodexRetainedLastActivity -CommandType Function -ErrorAction SilentlyContinue
     if($retained.Count -gt 0 -and -not $endingBlocked -and -not $identityBlocked -and $null -ne $recovery){
      $observation=Get-CodexRetainedLastActivity $task
      $observedState=[string](Prop $observation 'State' '')
      if($observedState -ceq 'ended'){
       # Match the normal terminal path, including a later index lookup. A
       # terminal proof alone cannot rule out a newly started turn.
       $reader=Get-Variable -Scope Script -Name codexRolloutReader -ErrorAction SilentlyContinue
       $confirmation=Get-Command Confirm-CodexTerminal -CommandType Function -ErrorAction SilentlyContinue
       $terminal=Prop $observation 'TerminalState' $null
       if($null -ne $reader -and $null -ne $reader.Value -and $null -ne $confirmation -and $null -ne $terminal -and
          (Confirm-CodexTerminal $id $terminal ([string](Prop $task 'ActivityPath' '')) ([string](Prop $task 'ActivityIdentity' '')))){
        if($null -ne $terminated -and $null -ne $terminated.Value){$terminated.Value[$id]=$true}
        continue
       }
      }
      if($observedState -in @('ended','changed')){
       # Keep the chat while the index catches up, without presenting the old
       # turn or its activity as current. Preserve its key only for rechecking.
       $priorStart=[string](Prop $task 'RetainedTerminalStartKey' '')
       if(-not $priorStart){$priorStart=[string](Prop $task 'StartKey' '')}
       if($null -eq $retained[0].PSObject.Properties['RetainedTerminalStartKey']){$retained[0]|Add-Member NoteProperty RetainedTerminalStartKey $priorStart}
       else{$retained[0].RetainedTerminalStartKey=$priorStart}
       if($null -ne $retained[0].PSObject.Properties['StartKey']){$retained[0].StartKey=''}
       if($null -ne $retained[0].PSObject.Properties['Steps']){$retained[0].Steps=@()}
      }elseif($observedState -ceq 'same'){
       $priorStart=[string](Prop $task 'RetainedTerminalStartKey' '')
       if($priorStart -and $null -ne $retained[0].PSObject.Properties['StartKey']){$retained[0].StartKey=$priorStart}
       if($null -ne $retained[0].PSObject.Properties['RetainedTerminalStartKey']){$retained[0].RetainedTerminalStartKey=''}
      }
      if($observedState -ceq 'identity' -and $null -ne $retained[0].PSObject.Properties['StartKey']){$retained[0].StartKey=''}
      $last=[string](Prop $observation 'Text' '')
      if($last){
       if([string](Prop $task 'TaskLastActivity' '') -and $null -ne $retained[0].PSObject.Properties['TaskLastActivity']){$retained[0].TaskLastActivity=$last}
       elseif([string](Prop $task 'AgentLastActivity' '') -and $null -ne $retained[0].PSObject.Properties['AgentLastActivity']){$retained[0].AgentLastActivity=$last}
      }
     }
     if($retained.Count -gt 0 -and $null -ne $endings -and $null -ne $endings.Value -and $endings.Value.ContainsKey($id)){
      # A past operation is not current activity after an ambiguous ending.
      $retained[0].Activity='Статус не подтверждён'
      if($null -ne $retained[0].PSObject.Properties['StartKey']){$retained[0].StartKey=''}
      if($null -ne $retained[0].PSObject.Properties['ActivityObserved']){$retained[0].ActivityObserved=$false}
      if($null -ne $retained[0].PSObject.Properties['ActivityIsLast']){$retained[0].ActivityIsLast=$false}
     }
     if($retained.Count -gt 0 -and $null -ne $identityPending -and $null -ne $identityPending.Value -and $identityPending.Value.ContainsKey($id)){
       # Retain the already verified assistant classification only as an
       # internal suppression marker while a replacement identity is pending.
       # A newly verified root with this ID is evaluated normally afterwards.
       $wasVerifiedAssistant=[bool](Prop $task 'PreviouslyVerifiedAssistantPending' $false) -or
        (([bool](Prop $task 'AgentKnownOpen' $false) -or [string](Prop $task 'AgentNickname' '')) -and
         [string](Prop $task 'ActivityPath' '') -and [string](Prop $task 'ActivityIdentity' ''))
       if($wasVerifiedAssistant){
        if($null -eq $retained[0].PSObject.Properties['PreviouslyVerifiedAssistantPending']){$retained[0]|Add-Member NoteProperty PreviouslyVerifiedAssistantPending $true}
        else{$retained[0].PreviouslyVerifiedAssistantPending=$true}
       }
      $retained[0].Title='Задача Codex';$retained[0].Steps=@();$retained[0].StartKey='';$retained[0].Started=[DateTime]::MinValue
      if($null -eq $retained[0].PSObject.Properties['TitleIdentityPending']){$retained[0]|Add-Member NoteProperty TitleIdentityPending $true}else{$retained[0].TitleIdentityPending=$true}
      foreach($field in @('AgentNickname','ActivityPath','ActivityIdentity')){if($null -ne $retained[0].PSObject.Properties[$field]){$retained[0].$field=''}}
      foreach($field in @('AgentKnownOpen','TitleGenerated')){if($null -ne $retained[0].PSObject.Properties[$field]){$retained[0].$field=($field -ceq 'TitleGenerated')}}
     }
     $codex+=$retained;$seenCodex[$id]=$true
    }
   }
  }
  $script:lastCodexTasks=$codex
  $terminalState=Get-Variable -Scope Script -Name codexTerminated -ErrorAction SilentlyContinue
  if($null -ne $terminalState -and $null -ne $terminalState.Value){$confirmedTerminations=$terminalState.Value}
 }catch{$codexIncomplete=$false;[void]$unavailable.Add("Codex");$codex=@(Unconfirmed-Tasks $script:lastCodexTasks)}
 if($null -ne $fixtureProbe -and $null -ne $fixtureProbe.Value){Write-WorkerFixtureStage 'codex-end'}
 # Diagnostics must see source tasks before child agents are grouped into cards.
 $diagnosticCodex=@($codex)
 $links=Get-Variable -Scope Script -Name codexGroupLinks -ErrorAction SilentlyContinue
 $titles=Get-Variable -Scope Script -Name codexGroupTitles -ErrorAction SilentlyContinue
 $hasRelation=$false
 if($null -ne $links -and $null -ne $links.Value){foreach($reference in $links.Value.Values){if(-not [bool](Prop $reference 'Conflict' $false) -and -not [bool](Prop $reference 'IsRoot' $false)){$hasRelation=$true;break}}}
 if($hasRelation -and $null -ne $titles -and $null -ne $titles.Value){
  $codex=@(Group-CodexTasks $codex $links.Value $titles.Value $confirmedTerminations)
  # Exclude members hidden by a confirmed parent ending, while keeping each
  # remaining source task separate for per-agent diagnostics.
  $diagnosticIds=New-Object 'Collections.Generic.HashSet[string]' ([StringComparer]::OrdinalIgnoreCase)
  foreach($card in $codex){
   [void]$diagnosticIds.Add([string](Prop $card 'Id' ''))
   foreach($memberId in @(Prop $card 'RelatedAgentIds' @())){[void]$diagnosticIds.Add([string]$memberId)}
  }
  $diagnosticCodex=@($diagnosticCodex | Where-Object {$diagnosticIds.Contains([string](Prop $_ 'Id' ''))})
 }
 # Grouping may have no usable links at all during a partial refresh. A
 # previously identified assistant must still not become an individual chat.
 $codex=@($codex | Where-Object {
  [string](Prop $_ 'Provider' '') -cne 'codex' -or [string](Prop $_ 'Source' '') -ceq 'Codex Cloud' -or
  [string](Prop $_ 'Id' '') -notmatch '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$' -or
   (-not [string](Prop $_ 'AgentNickname' '') -and -not [bool](Prop $_ 'PreviouslyVerifiedAssistantPending' $false))
 })
 if($null -ne $fixtureProbe -and $null -ne $fixtureProbe.Value){Write-WorkerFixtureStage 'claude-start'}
 try{
  $connectionState=if($ClaudeEventFile){"connected"}else{Claude-ConnectionState}
  $claudeConnection=$connectionState
  if($connectionState -eq "connected"){$claude=@(Claude-Tasks);$script:lastClaudeTasks=$claude}
  elseif($connectionState -eq "partial"){$claude=@(Unconfirmed-Tasks @(Claude-Tasks));$script:lastClaudeTasks=$claude;[void]$unavailable.Add("Claude Code")}
  else{$script:lastClaudeTasks=@()}
  if($null -ne (Get-Variable -Scope Script -Name claudeReaderSession -ErrorAction SilentlyContinue) -and $null -ne $script:claudeReaderSession -and $script:claudeReaderSession.RetentionOverflow){[void]$unavailable.Add("Claude Code")}
 }catch{
  $claudeConnection='error'
  if($null -ne (Get-Variable -Scope Script -Name claudeReaderSession -ErrorAction SilentlyContinue) -and $null -ne $script:claudeReaderSession){$script:claudeReaderSession.MarkSourceLoss()}
  [void]$unavailable.Add("Claude Code");$claude=@(Unconfirmed-Tasks $script:lastClaudeTasks)
 }
 if($null -ne $fixtureProbe -and $null -ne $fixtureProbe.Value){Write-WorkerFixtureStage 'claude-end'}
 if($script:codexCloudModulesAvailable -and $script:codexCloudController.Enabled){
  try{Update-CodexCloudController $script:codexCloudController}catch{$script:codexCloudController.LastError='unavailable'}
  try{$cloud=@(ConvertTo-CodexCloudMonitorTasks $script:codexCloudController.Tasks (Tr 'Облако: ') (Tr 'Задача Codex') 'Статус не подтверждён')}
  catch{$script:codexCloudController.LastError='unavailable'}
  if($script:showingSettings){Update-CodexCloudSourceSettings}
 }
 if($null -ne $fixtureProbe -and $null -ne $fixtureProbe.Value){Write-WorkerFixtureStage 'external-start'}
 if($script:externalProviderModulesAvailable){
  if($null -ne $fixtureProbe -and $null -ne $fixtureProbe.Value){Write-WorkerFixtureStage 'opencode-start'}
  $connection=try{Get-OpenCodeConnectionState -AppRoot $PSScriptRoot}catch{'error'}
  if($null -ne $fixtureProbe -and $null -ne $fixtureProbe.Value){Write-WorkerFixtureStage 'opencode-end'}
  $connections=@{opencode=$connection}
  $profileScopes=@{};$uncertainProfileScopes=@{};$confirmedDisconnectedProfileScopes=@{}
  $kimiAvailable=Get-Variable -Scope Script -Name 'kimiModulesAvailable' -ErrorAction SilentlyContinue
  if($null -ne $kimiAvailable -and $kimiAvailable.Value -and -not ($SnapshotFile -and $PreviewActiveTasks -ge 0)){
   if($null -ne $fixtureProbe -and $null -ne $fixtureProbe.Value){Write-WorkerFixtureStage 'kimi-start'}
   $connections.kimi=try{
    Update-KimiMonitorController $script:kimiController
    if($script:showingSettings){Update-KimiSourceSettings}
    $profileScopes.kimi=@(Get-KimiAllowedScopes $script:kimiController)
    $uncertainProfileScopes.kimi=@(Get-KimiUncertainScopes $script:kimiController)
    Get-KimiMonitorConnectionState $script:kimiController
   }catch{'error'}
   if($null -ne $fixtureProbe -and $null -ne $fixtureProbe.Value){Write-WorkerFixtureStage 'kimi-end'}
  }
  $deepSeekAvailable=Get-Variable -Scope Script -Name 'deepSeekModulesAvailable' -ErrorAction SilentlyContinue
  if($null -ne $deepSeekAvailable -and $deepSeekAvailable.Value){
   if($null -ne $fixtureProbe -and $null -ne $fixtureProbe.Value){Write-WorkerFixtureStage 'deepseek-start'}
   $connections.deepseek=try{
    Update-DeepSeekMonitorController $script:deepSeekController
    if($script:showingSettings){Update-DeepSeekSourceSettings}
    $profileScopes.deepseek=@(Get-DeepSeekAllowedScopes $script:deepSeekController)
    $uncertainProfileScopes.deepseek=@(Get-DeepSeekUncertainScopes $script:deepSeekController)
    $confirmedDisconnectedProfileScopes.deepseek=@(Get-DeepSeekConfirmedDisconnectedScopes $script:deepSeekController)
    Get-DeepSeekMonitorConnectionState $script:deepSeekController
   }catch{'error'}
   if($null -ne $fixtureProbe -and $null -ne $fixtureProbe.Value){Write-WorkerFixtureStage 'deepseek-end'}
  }
  $hermesAvailable=Get-Variable -Scope Script -Name 'hermesModulesAvailable' -ErrorAction SilentlyContinue
  if($null -ne $hermesAvailable -and $hermesAvailable.Value -and -not ($SnapshotFile -and $PreviewActiveTasks -ge 0)){
   if($null -ne $fixtureProbe -and $null -ne $fixtureProbe.Value){Write-WorkerFixtureStage 'hermes-start'}
   $connections.hermes=try{
    Update-HermesMonitorController $script:hermesController
    if($script:showingSettings){Update-HermesSourceSettings}
    $profileScopes.hermes=@(Get-HermesAllowedScopes $script:hermesController)
    $uncertainProfileScopes.hermes=@(Get-HermesUncertainScopes $script:hermesController)
    Get-HermesMonitorConnectionState $script:hermesController
   }catch{'error'}
   if($null -ne $fixtureProbe -and $null -ne $fixtureProbe.Value){Write-WorkerFixtureStage 'hermes-end'}
  }
  if($null -ne $fixtureProbe -and $null -ne $fixtureProbe.Value){Write-WorkerFixtureStage 'group-start'}
  try{
   $group=Read-ExternalProviderGroupSnapshot -Controller $script:externalProviderController -Connections $connections -Seen $script:seenExternalConnections -PreviousTasks $script:lastExternalTasks -ProfileScopes $profileScopes -UncertainProfileScopes $uncertainProfileScopes -ConfirmedDisconnectedProfileScopes $confirmedDisconnectedProfileScopes -Language $script:resolvedLanguage
   $external=@($group.Tasks);$script:lastExternalTasks=$external
   foreach($name in $group.Unavailable){[void]$unavailable.Add($name)}
   if($group.PSObject.Properties['PartialConnection']){foreach($name in $group.PartialConnection){[void]$partialConnection.Add($name)}}
   if($group.PSObject.Properties['PartialData']){foreach($name in $group.PartialData){[void]$partialData.Add($name)}}
  }catch{
   foreach($pair in @(@('opencode','OpenCode'),@('kimi','Kimi Code'),@('deepseek','DeepSeek Harness'),@('hermes','Hermes Agent'))){if($script:seenExternalConnections.ContainsKey($pair[0])){[void]$unavailable.Add($pair[1])}}
   $external=@(Unconfirmed-ExternalTasks $script:lastExternalTasks);$script:lastExternalTasks=$external
   try{Stop-ExternalProviderController $script:externalProviderController}catch{}
  }
  if($null -ne $fixtureProbe -and $null -ne $fixtureProbe.Value){Write-WorkerFixtureStage 'group-end'}
 }
 if($null -ne $fixtureProbe -and $null -ne $fixtureProbe.Value){Write-WorkerFixtureStage 'external-end'}
 return [PSCustomObject]@{Tasks=@($codex+$claude+$external+$cloud);DiagnosticTasks=@($diagnosticCodex+$claude);Unavailable=$unavailable.ToArray();PartialConnection=$partialConnection.ToArray();PartialData=$partialData.ToArray();CodexIncomplete=$codexIncomplete;ClaudeConnection=$claudeConnection}
}

function Start-SourceWorker {
 if(-not ('AITaskMonitor.Snapshots.SnapshotMailbox' -as [type])){Add-Type -Path (Join-Path $PSScriptRoot 'SnapshotMailbox.cs') -ErrorAction Stop}
 $tokens=$null;$errors=$null
 $sourceAst=[Management.Automation.Language.Parser]::ParseFile((Join-Path $PSScriptRoot 'CodexProgress.ps1'),[ref]$tokens,[ref]$errors)
 if($errors.Count){throw 'Source worker definitions are unavailable.'}
 $definitions=foreach($node in $sourceAst.EndBlock.Statements){
  if($node -is [Management.Automation.Language.FunctionDefinitionAst]){$node.Extent.Text.Replace('$PSScriptRoot','$script:workerAppRoot')}
 }
 $names=@('codexHome','sessionIndex','sessionsDirectory','lockDirectory','claudeEventPath','claudeLegacyEventPath','ClaudeEventFile','SnapshotFile','PreviewActiveTasks','PreviewSources','ProgressFile',
  'sessionFiles','sessionDates','sessionDiscovery','sessionIndexLookup','planCache','planConfirmations','lifecycleState','observedCodex','monitorStartedUtc','lastCodexTasks',
  'codexSourcePartial','codexCoverageLimited','codexTitleReader','codexRolloutReader','codexRolloutPaths','codexRolloutSnapshot','codexObservedStarts','codexTerminalChecks',
  'codexRecentEventObserver','codexRootEvidenceReader','lastClaudeTasks','externalProviderController','externalProviderModulesAvailable','lastExternalTasks','seenExternalConnections',
  'kimiModulesAvailable','kimiController','deepSeekModulesAvailable','deepSeekController','hermesModulesAvailable','hermesController','codexCloudModulesAvailable','codexCloudController','resolvedLanguage','translations','isStoreEdition',
  'diagnosticRuntime','diagnosticModulesAvailable','diagnosticDirectory','diagnosticError')
 $initial=@{}
 foreach($name in $names){$variable=Get-Variable -Scope Script -Name $name -ErrorAction SilentlyContinue;if($null -ne $variable){$initial[$name]=$variable.Value}}
 if($PreviewSourceWorker){
  $initial['PreviewActiveTasks']=-1;$initial['SnapshotFile']='';$initial['PreviewSources']=$false
  foreach($name in @('externalProviderModulesAvailable','kimiModulesAvailable','deepSeekModulesAvailable','hermesModulesAvailable','codexCloudModulesAvailable')){$initial[$name]=$false}
  foreach($name in @('externalProviderController','kimiController','deepSeekController','hermesController','codexCloudController')){$initial[$name]=$null}
 }
 if($PreviewCompactPendingSourceUiTest){
  $script:sourceFixtureEntered=[Threading.ManualResetEventSlim]::new($false);$script:sourceFixtureRelease=[Threading.ManualResetEventSlim]::new($false)
  $initial['sourceFixtureEntered']=$script:sourceFixtureEntered;$initial['sourceFixtureRelease']=$script:sourceFixtureRelease;$initial['sourceFixtureEnabled']=$true;$initial['sourceFixtureBlock']=$false
  $initial['workerFixtureStages']=[Collections.Concurrent.ConcurrentQueue[string]]::new()
  $initial['workerFixtureStageFile']=Join-Path $PreviewSourceFixtureRoot 'worker-collector-stage.log'
 }
 $mailbox=[AITaskMonitor.Snapshots.SnapshotMailbox]::new()
 $runspace=[RunspaceFactory]::CreateRunspace();$runspace.ThreadOptions='ReuseThread';$runspace.Open()
 $worker=[PowerShell]::Create();$worker.Runspace=$runspace
 [void]$worker.AddCommand((Join-Path $PSScriptRoot 'SourceSnapshotWorker.ps1')).AddParameter('Mailbox',$mailbox).AddParameter('Initial',$initial).AddParameter('Definitions',($definitions -join "`n")).AddParameter('ApplicationRoot',$PSScriptRoot)
 try{$handle=$worker.BeginInvoke()}catch{$worker.Dispose();$runspace.Dispose();throw}
 # Controller state belongs to the worker. UI controls receive copies only.
 if($null -ne $script:codexCloudController){$c=$script:codexCloudController;$script:codexCloudController=[PSCustomObject]@{Enabled=[bool]$c.Enabled;LastError=[string]$c.LastError;Scanned=[bool]$c.Scanned;Partial=[bool]$c.Partial;Request=$null}}
 if($null -ne $script:kimiController){$c=$script:kimiController;$script:kimiController=[PSCustomObject]@{State=[string]$c.State;LastError=[string]$c.LastError;Scanned=[bool]$c.Scanned;Request=$null}}
 if($null -ne $script:deepSeekController){$c=$script:deepSeekController;$script:deepSeekController=[PSCustomObject]@{Profiles=@($c.Profiles);LastError=[string]$c.LastError;ActionError=[string]$c.ActionError;Scanned=[bool]$c.Scanned;Request=$null}}
 if($null -ne $script:hermesController){$c=$script:hermesController;$script:hermesController=[PSCustomObject]@{Profiles=@($c.Profiles);Context=$null;LastError=[string]$c.LastError;ActionError=[string]$c.ActionError;Scanned=[bool]$c.Scanned;Request=$null}}
 if($null -ne $script:diagnosticRuntime){$runtime=$script:diagnosticRuntime;$script:diagnosticRuntime=[PSCustomObject]@{Settings=$runtime.Settings.PSObject.Copy();Key=[byte[]]$runtime.Key.Clone();LoopStates=@{}}}
 $script:externalProviderController=$null;$script:codexTitleReader=$null;$script:codexRolloutReader=$null;$script:codexRecentEventObserver=$null;$script:codexRootEvidenceReader=$null
 $script:sourceMailbox=$mailbox;$script:sourceRunspace=$runspace;$script:sourcePowerShell=$worker;$script:sourceHandle=$handle
 $script:sourceWorkerActive=$true;$script:sourceWorkerError=$false;$script:sourceSnapshot=$null;$script:sourceSnapshotSelectionRevision=0;$script:sourceSnapshotGeneration=-1
 [void]$mailbox.RequestRefresh($script:compactSelectionRevision)
}

function Send-SourceCommand([string]$name,[string]$argument='', [string]$value='') {
 if(-not $script:sourceWorkerActive){return $false}
 try{return $script:sourceMailbox.Enqueue($name,$argument,$value,$script:compactSelectionRevision) -ge 0}catch{return $false}
}

function Receive-SourceSnapshot {
 $script:sourceSnapshotFresh=$false
 $result=$script:sourceMailbox.Consume()
 if($null -ne $result){
  try{
   $decoded=[Management.Automation.PSSerializer]::Deserialize($result.Payload)
   if($null -eq $decoded -or $decoded.Error -or $null -eq $decoded.Snapshot){throw 'Source collection failed.'}
   $script:sourceSnapshot=$decoded.Snapshot;$script:sourceSnapshotSelectionRevision=[long]$result.SelectionRevision;$script:sourceSnapshotGeneration=[long]$result.Generation;$script:sourceSnapshotFresh=$true;$script:sourceWorkerError=$false
   $views=$decoded.Views
   if($null -ne $views){
    $script:codexCloudController=$views.Cloud;$script:kimiController=$views.Kimi;$script:deepSeekController=$views.DeepSeek;$script:hermesController=$views.Hermes
    $script:diagnosticRuntime=$views.Diagnostics;$script:diagnosticError=[string]$views.DiagnosticError
    if($script:showingSettings){Update-CodexCloudSourceSettings;Update-KimiSourceSettings;Update-DeepSeekSourceSettings;Update-HermesSourceSettings}
   }
  }catch{$script:sourceWorkerError=$true}
 }
 if($script:sourceHandle.IsCompleted -and -not $script:sourceMailbox.IsClosing){$script:sourceWorkerError=$true}
 if($script:sourceWorkerError){throw 'Source collection failed.'}
 if($null -eq $script:sourceSnapshot){return [PSCustomObject]@{Tasks=@();Unavailable=@();PartialConnection=@();PartialData=@();CodexIncomplete=$true}}
 return $script:sourceSnapshot
}

function Stop-SourceWorker {
 if(-not $script:sourceWorkerActive){return}
 $script:sourceMailbox.Close()
 if($script:sourceMailbox.WaitForStop(1500) -and $script:sourceHandle.IsCompleted){
  try{$script:sourcePowerShell.EndInvoke($script:sourceHandle)|Out-Null}catch{}
  $script:sourcePowerShell.Dispose();$script:sourceRunspace.Dispose()
 }else{
  [AITaskMonitor.Snapshots.DeferredWorkerCleanup]::ReleaseWhenCompleted($script:sourcePowerShell,$script:sourceRunspace,$script:sourceHandle)
 }
 $script:sourceWorkerActive=$false
}

function Sync-ClaudeLoopChannel {
 try{
  $wanted=if($PreviewClaudeLoopPipe){$true}elseif($PreviewActiveTasks -ge 0){$false}elseif($script:sourceWorkerActive){[string](Prop $script:sourceSnapshot 'ClaudeConnection' '') -eq 'connected'}else{(Claude-ConnectionState) -eq 'connected'}
  if(-not $wanted -or $script:sourceErrors -contains 'Claude Code'){
   if($null -ne $script:claudeLoopChannel){$script:claudeLoopChannel.Dispose();$script:claudeLoopChannel=$null}
   $script:claudeLoopStates.Clear();$script:claudeLoopError=''
   return
  }
  if($null -eq $script:diagnosticRuntime -or -not $script:claudeLoopModulesAvailable){
   if($null -ne $script:claudeLoopChannel){$script:claudeLoopChannel.Dispose();$script:claudeLoopChannel=$null}
   $script:claudeLoopStates.Clear()
   $script:claudeLoopError='Предупреждение Claude Code недоступно'
   return
  }
  if($null -eq $script:claudeLoopChannel){
   if(-not ('AITaskMonitor.ClaudeLoop.Channel' -as [type])){
    Add-Type -AssemblyName System.Web.Extensions -ErrorAction Stop
    Add-Type -Path (Join-Path $PSScriptRoot 'ClaudeLoopChannel.cs') -ReferencedAssemblies 'System.Web.Extensions' -ErrorAction Stop
   }
   $script:claudeLoopChannel=[AITaskMonitor.ClaudeLoop.Channel]::new($PreviewClaudeLoopPipe)
  }
  $script:claudeLoopError=''
  $now=[DateTimeOffset]::UtcNow
  $threshold=[int]$script:diagnosticRuntime.Settings.LoopThreshold
  $windowMinutes=[int]$script:diagnosticRuntime.Settings.LoopWindowMinutes
  $batch=$script:claudeLoopChannel.Drain()
  if($batch.Gap){$script:claudeLoopStates.Clear()}
  foreach($event in $batch.Events){
   $session=[string]$event.SessionId
   if(-not $script:claudeLoopStates.ContainsKey($session)){
    if($event.Kind -cne 'start'){continue}
    if($script:claudeLoopStates.Count -ge 256){
     $oldest=@($script:claudeLoopStates.Keys|Sort-Object {$script:claudeLoopStates[$_].LastSeen}|Select-Object -First 1)
     if($oldest.Count){$script:claudeLoopStates.Remove([string]$oldest[0])}
    }
    $script:claudeLoopStates[$session]=New-ClaudeLoopTracker -Threshold $threshold -WindowMinutes $windowMinutes
   }
   $tracker=$script:claudeLoopStates[$session]
   if($tracker.Threshold -ne $threshold -or $tracker.WindowMinutes -ne $windowMinutes){
    Reset-ClaudeLoopTracker $tracker;$tracker.Threshold=$threshold;$tracker.WindowMinutes=$windowMinutes
   }
   Update-ClaudeLoopTracker $tracker $event $now
   if($event.Kind -ceq 'stop'){$script:claudeLoopStates.Remove($session)}
  }
  foreach($session in @($script:claudeLoopStates.Keys)){
   $tracker=$script:claudeLoopStates[$session]
   if($tracker.Threshold -ne $threshold -or $tracker.WindowMinutes -ne $windowMinutes){
    Reset-ClaudeLoopTracker $tracker;$tracker.Threshold=$threshold;$tracker.WindowMinutes=$windowMinutes
   }
   Refresh-ClaudeLoopTracker $tracker $now
   if($tracker.LastSeen -lt $now.AddMinutes(-30)){$script:claudeLoopStates.Remove($session)}
  }
 }catch{
  $script:claudeLoopStates.Clear();$script:claudeLoopError='Предупреждение Claude Code недоступно'
  if($null -ne $script:claudeLoopChannel){try{$script:claudeLoopChannel.Dispose()}catch{};$script:claudeLoopChannel=$null}
 }
}

function Refresh-Diagnostics($tasks) {
 if($null -eq $script:diagnosticRuntime){return}
 $observations=@(foreach($task in $tasks){
  $provider=[string](Prop $task "Provider" "")
  $id=[string](Prop $task "Id" "")
  if($provider -eq "claude" -and $id.StartsWith("claude:")){$id=$id.Substring(7)}
  $status=[string](Prop $task "Status" "")
  $state=if([bool](Prop $task "Active" $false)){"active"}elseif($status -eq "Статус не подтверждён"){"unknown"}else{""}
  if($state){[PSCustomObject]@{Provider=$provider;Id=$id;State=$state;RequireLoopIdentity=($provider -eq 'codex');ActivityPath=[string](Prop $task 'ActivityPath' '');ActivityIdentity=[string](Prop $task 'ActivityIdentity' '');StartKey=[string](Prop $task 'StartKey' '');Started=(Prop $task 'Started' $null)}}
 })
 $resolver=if($PreviewActiveTasks -ge 0){{param($id) return ""}}else{{param($id) return (Session-File $id)}}
 $stateResolver=if($PreviewActiveTasks -ge 0){{param($id) return [PSCustomObject]@{State="unknown"}}}else{{param($id) return (Thread-State $id)}}
 $identityResolver={param($path,$id) $reader='AITaskMonitor.CodexObservation.CodexRecentEventObserver' -as [type];if($null -eq $reader){return ''};return $reader::CaptureHeaderIdentity($path,$id)}
 try{
  Update-DiagnosticRuntime -Runtime $script:diagnosticRuntime -Tasks $observations -Unavailable $script:sourceErrors -Now ([DateTimeOffset]::UtcNow) -SessionResolver $resolver -StateResolver $stateResolver -IdentityResolver $identityResolver
  $script:diagnosticError=""
 }catch{
  $script:diagnosticError="Не удалось обновить журнал"
  $fixtureDebug=Get-Variable -Scope Script -Name sourceFixtureEnabled -ErrorAction SilentlyContinue
  if($null -ne $fixtureDebug -and [bool]$fixtureDebug.Value){$script:diagnosticError=[string]$_.Exception}
 }
}

function Unconfirmed-Tasks($tasks) {
 foreach($task in $tasks){
  if(-not $task.Active -and [string](Prop $task "Status" "") -ne "Статус не подтверждён"){continue}
  $copy=$task.PSObject.Copy()
  $copy.Active=$false; $copy.Status="Статус не подтверждён"
  foreach($property in @('TaskLastActivity','AgentLastActivity')){if($null -ne $copy.PSObject.Properties[$property]){$copy.$property=''}}
  $keepLast=$false
  if(-not $keepLast){$copy.Activity="Статус не подтверждён"}
  if($null -eq $copy.PSObject.Properties['ActivityIsLast']){$copy|Add-Member NoteProperty ActivityIsLast ([bool]$keepLast)}else{$copy.ActivityIsLast=[bool]$keepLast}
  if([string](Prop $copy 'Provider' '') -in @('claude','codex')){
   if($null -ne $copy.PSObject.Properties['PlanConfirmed']){$copy.PlanConfirmed=$false}
   if($null -ne $copy.PSObject.Properties['Progress']){$copy.Progress=$null}
   if($null -ne $copy.PSObject.Properties['ProgressKind']){$copy.ProgressKind='none'}
   if($null -ne $copy.PSObject.Properties['KnownStepCount']){$copy.KnownStepCount=0}
   if($null -ne $copy.PSObject.Properties['KnownDoneCount']){$copy.KnownDoneCount=0}
   if($null -ne $copy.PSObject.Properties['UnknownStepCount']){$copy.UnknownStepCount=@($copy.Steps).Count}
  }
  if($null -eq $copy.PSObject.Properties['ActivityGenerated']){$copy|Add-Member -MemberType NoteProperty -Name ActivityGenerated -Value (-not $keepLast)}else{$copy.ActivityGenerated=-not $keepLast}
  $copy
 }
}

function Unconfirmed-ExternalTasks($tasks) {
 foreach($task in $tasks){
  $copy=$task.PSObject.Copy()
  $copy.Active=$false;$copy.Paused=$false;$copy.Status='Статус не подтверждён';$copy.Activity='Статус не подтверждён'
  $copy.PlanConfirmed=$false
  $copy
 }
}

function Text([string]$value, [double]$size, [string]$color, [string]$weight = "Normal") {
 $block = New-Object Windows.Controls.TextBlock
 $block.Text=$value; $block.FontFamily=New-Object Windows.Media.FontFamily("Segoe UI Variable Text"); $block.FontSize=$size
 $block.Foreground=Brush $color; $block.FontWeight=$weight; $block.TextWrapping="Wrap"; $block.LineHeight=$size*1.35
 return $block
}

function Get-CursorHintPosition([Windows.Point]$pointer,[Windows.Size]$hintSize,[Windows.Rect]$workArea,[Windows.Thickness]$inset=[Windows.Thickness]::new(0)) {
 $gap=4.0
 $maximumX=[Math]::Max($workArea.Left,$workArea.Right-$hintSize.Width)
 $visibleWidth=[Math]::Max(0,$hintSize.Width-$inset.Left-$inset.Right)
 $x=[Math]::Max($workArea.Left,[Math]::Min($pointer.X-$inset.Left-$visibleWidth/2,$maximumX))
 $maximumY=[Math]::Max($workArea.Top,$workArea.Bottom-$hintSize.Height)
 $above=$pointer.Y-$hintSize.Height+$inset.Bottom-$gap
 $below=$pointer.Y+$gap-$inset.Top
 if($above -ge $workArea.Top){$y=[Math]::Min($above,$maximumY)}
 elseif($below -le $maximumY){$y=[Math]::Max($below,$workArea.Top)}
 else{$y=[Math]::Max($workArea.Top,[Math]::Min($above,$maximumY))}
 return [Windows.Point]::new($x,$y)
}

function New-CursorHint($block,[string]$text) {
 $hint=New-Object Windows.Controls.ToolTip
 $hint.Content=$text
 $hint.SetResourceReference([Windows.FrameworkElement]::StyleProperty,"CursorHintStyle")
 $hint.PlacementTarget=$block
 $hint.Placement=[Windows.Controls.Primitives.PlacementMode]::Custom
 $hint.HorizontalOffset=0; $hint.VerticalOffset=0
 $target=$block
 $positioner=${function:Get-CursorHintPosition}
 $preview=[bool]($HintSnapshotFile -and $PreviewActiveTasks -ge 0)
 $place={
  param($popupSize,$targetSize,$offset)
  $pointer=if($preview){[Windows.Point]::new($target.ActualWidth/2,$target.ActualHeight/2)}else{[Windows.Input.Mouse]::GetPosition($target)}
  $screenPoint=$target.PointToScreen($pointer)
  $screen=[Windows.Forms.Screen]::FromPoint([Drawing.Point]::new([int][Math]::Round($screenPoint.X),[int][Math]::Round($screenPoint.Y)))
  $work=$screen.WorkingArea
  $first=$target.PointFromScreen([Windows.Point]::new($work.Left,$work.Top))
  $last=$target.PointFromScreen([Windows.Point]::new($work.Right,$work.Bottom))
  $area=[Windows.Rect]::new($first,[Windows.Size]::new([Math]::Max(0,$last.X-$first.X),[Math]::Max(0,$last.Y-$first.Y)))
  $inset=$target.TryFindResource("CursorHintShadowInset")
  if($inset -isnot [Windows.Thickness]){$inset=[Windows.Thickness]::new(0)}
  $position=& $positioner $pointer $popupSize $area $inset
  return ,([Windows.Controls.Primitives.CustomPopupPlacement[]]@([Windows.Controls.Primitives.CustomPopupPlacement]::new($position,[Windows.Controls.Primitives.PopupPrimaryAxis]::Horizontal)))
 }.GetNewClosure()
 $hint.CustomPopupPlacementCallback=[Windows.Controls.Primitives.CustomPopupPlacementCallback]$place
 return $hint
}

function Update-ConditionalHint($block) {
 $data=$block.Tag
 if($null -eq $data -or $block.ActualWidth -le 0){return}
 $probe=New-Object Windows.Controls.TextBlock
 $probe.Text=[string]$data.Text
 $probe.FontFamily=$block.FontFamily
 $probe.FontSize=$block.FontSize
 $probe.FontWeight=$block.FontWeight
 $probe.FontStyle=$block.FontStyle
 $probe.FontStretch=$block.FontStretch
 $probe.LineHeight=$block.LineHeight
 $probe.TextTrimming="None"
 if([string]$data.Mode -eq "wrap"){
  $probe.TextWrapping="Wrap"
  $probe.Width=$block.ActualWidth
  $probe.Measure([Windows.Size]::new($block.ActualWidth,[double]::PositiveInfinity))
  $truncated=$probe.DesiredSize.Height -gt ($block.ActualHeight+0.5)
 }else{
  $probe.TextWrapping="NoWrap"
  $probe.Measure([Windows.Size]::new([double]::PositiveInfinity,[double]::PositiveInfinity))
  $truncated=$probe.DesiredSize.Width -gt ($block.ActualWidth+0.5)
 }
 if($truncated){
  if($block.ToolTip -isnot [Windows.Controls.ToolTip]){$block.ToolTip=New-CursorHint $block ([string]$data.Text)}
  else{$block.ToolTip.Content=[string]$data.Text}
 }else{$block.ToolTip=$null}
}

function Add-ConditionalHint($block,[string]$text,[ValidateSet("line","wrap")][string]$mode="line") {
 $block.Tag=[PSCustomObject]@{Text=$text;Mode=$mode}
 [Windows.Controls.ToolTipService]::SetInitialShowDelay($block,350)
 [Windows.Controls.ToolTipService]::SetShowDuration($block,30000)
 [Windows.Controls.ToolTipService]::SetPlacement($block,[Windows.Controls.Primitives.PlacementMode]::Custom)
 [Windows.Controls.ToolTipService]::SetHorizontalOffset($block,0)
 [Windows.Controls.ToolTipService]::SetVerticalOffset($block,0)
 $block.Add_Loaded({param($sender,$args) Update-ConditionalHint $sender})
 $block.Add_SizeChanged({param($sender,$args) Update-ConditionalHint $sender})
}

function Progress-Label($task) {
 $kind=[string](Prop $task "ProgressKind" "none")
 $value=Prop $task "Progress"
 $steps=@(Prop $task "Steps" @())
 $basis=[string](Prop $task "ProgressBasis" "")
 if(-not $basis){$basis=if($steps.Count -gt 0){"steps"}else{"task"}}
 if(($kind -eq "none" -or $null -eq $value) -and $steps.Count -gt 0){$basis="steps"}
 if($basis -eq "steps"){
  if($steps.Count -eq 0 -or -not [bool](Prop $task "PlanConfirmed" $true) -or [string](Prop $task "Status" "") -eq "Статус не подтверждён"){return ""}
  $active=@();$done=0
  for($i=0;$i -lt $steps.Count;$i++){
   $state=[string](Prop $steps[$i] "status" "")
   if($state -notin @("done","active","pending")){return ""}
   if($state -eq "active"){$active+=($i+1)}elseif($state -eq "done"){$done++}
  }
  if($active.Count -eq 1){if($script:resolvedLanguage -eq 'en'){return "Step $($active[0]) of $($steps.Count)"}else{return "Этап $($active[0]) из $($steps.Count)"}}
  if($script:resolvedLanguage -eq 'en'){return "Done $done of $($steps.Count)"}else{return "Готово $done из $($steps.Count)"}
 }
 if($kind -eq "none" -or $null -eq $value){return ""}
 $prefix=if($kind -eq "approximate"){"≈ "}else{""}
 return $prefix+([int]$value).ToString()+"%"
}

function Plan-StatusNote($task) {
 if(@(Prop $task 'Steps' @()).Count -eq 0){return ''}
 if([bool](Prop $task 'RetainedPlanIncomplete' $false)){return (Tr 'План не подтверждён; список может быть неполным')}
 if(-not [bool](Prop $task 'PlanConfirmed' $true) -or
    ([string](Prop $task 'Provider' '') -eq 'claude' -and [string](Prop $task 'Status' '') -eq 'Статус не подтверждён')){return (Tr 'План не подтверждён')}
 if([string](Prop $task 'Provider' '') -eq 'claude'){return (Tr 'По известным этапам, возможна неточность')}
 return ''
}

function Plan-StepCount([int]$count) {
 if($script:resolvedLanguage -eq 'en'){$word=if($count -eq 1){'step'}else{'steps'}}
 else{
  $lastHundred=$count % 100;$lastDigit=$count % 10
  $word=if($lastHundred -ge 11 -and $lastHundred -le 14){'этапов'}elseif($lastDigit -eq 1){'этап'}elseif($lastDigit -ge 2 -and $lastDigit -le 4){'этапа'}else{'этапов'}
 }
 return "$count $word"
}

function Localized-TaskTitle($task,[switch]$BaseOnly,[switch]$SuffixOnly) {
 $title=[string](Prop $task 'Title' '')
 if(([string](Prop $task 'Provider' '') -eq 'claude' -and $title -ceq 'Задача Claude Code') -or
    ([string](Prop $task 'Provider' '') -eq 'codex' -and [bool](Prop $task 'TitleGenerated' $false))){$title=Tr $title}
 if($BaseOnly){return $title}
 $agentSuffix=''
 $count=[int](Prop $task 'RelatedAgentCount' 0)
 if($count -gt 0){
  if($script:resolvedLanguage -eq 'en'){$word=if($count -eq 1){'agent'}else{'agents'}}
  else{
   $lastHundred=$count%100;$lastDigit=$count%10
   $word=if($lastHundred -ge 11 -and $lastHundred -le 14){'агентов'}elseif($lastDigit -eq 1){'агент'}elseif($lastDigit -ge 2 -and $lastDigit -le 4){'агента'}else{'агентов'}
  }
  $suffix="$count $word"
  $agentSuffix=" ($suffix)"
 }
 if($SuffixOnly){return $agentSuffix}
 return $title+$agentSuffix
}

function Related-AgentCountAtStep($task) {
 if([int](Prop $task 'RelatedAgentCount' 0) -le 0 -or -not [bool](Prop $task 'PlanConfirmed' $true) -or
    [string](Prop $task 'Status' '') -eq 'Статус не подтверждён'){return $false}
 $active=@(Prop $task 'Steps' @() | Where-Object {[string](Prop $_ 'status' '') -eq 'active'})
 return $active.Count -eq 1
}

function Related-AgentActionText($task) {
 $count=[int](Prop $task 'RelatedAgentCount' 0)
 if($count -le 0){return ''}
 $suffix=(Localized-TaskTitle $task -SuffixOnly).Trim()
 if($suffix.Length -lt 3){return ''}
 $words=$suffix.Substring(1,$suffix.Length-2)
 if($script:resolvedLanguage -eq 'en'){return $words+' working'}
 $lastHundred=$count%100;$lastDigit=$count%10
 $verb=if($lastDigit -eq 1 -and ($lastHundred -lt 11 -or $lastHundred -gt 14)){'Работает'}else{'Работают'}
 return $verb+' '+$words
}

function Related-AgentStatus($task) {
 return ''
}

function Localized-TaskActivity($task) {
 $activity=[string](Prop $task 'Activity' '')
 if([string](Prop $task 'Provider' '') -eq 'codex'){
  if($activity -and [string](Prop $task 'Status' '') -ne 'Статус не подтверждён' -and -not [bool](Prop $task 'ActivityIsLast' $false)){return $activity}
  $last=[string](Prop $task 'TaskLastActivity' '')
  if($last){return (Tr 'Последнее: ')+$last}
  return ''
 }
 if(-not $activity){return ''}
 if([string](Prop $task 'Status' '') -eq 'Статус не подтверждён' -and $activity -eq 'Статус не подтверждён'){return ''}
 if([bool](Prop $task 'ActivityGenerated' $false) -or [string](Prop $task 'Status' '') -eq 'Статус не подтверждён'){return (Tr $activity)}
 if([string](Prop $task 'Provider' '') -eq 'claude'){
  foreach($prefix in @('Выполняет: ','Завершено: ','Ошибка: ','Добавлен этап: ','Завершён этап: ')){
   if($activity.StartsWith($prefix,[StringComparison]::Ordinal)){return (Tr $prefix)+$activity.Substring($prefix.Length)}
  }
  return (Tr $activity)
 }
 return $activity
}

function Localized-CompactTaskActivity($task) {
 return Localized-TaskActivity $task
}

function Get-LoopWarning($task) {
 if(-not (Task-VisualActive $task)){return $null}
 $provider=[string]$task.Provider
 if($provider -eq 'claude'){
  $session=[string]$task.Id
  if($session.StartsWith('claude:')){$session=$session.Substring(7)}
  if(-not $script:claudeLoopStates.ContainsKey($session)){return $null}
  $loop=$script:claudeLoopStates[$session]
  if(-not $loop.Warning -or $loop.Dismissed){return $null}
  return $loop
 }
 if($provider -ne 'codex'){return $null}
 if($PreviewActiveTasks -ge 0 -and $PreviewLoopWarning -and [string]$task.Id -eq "preview-0" -and -not $script:previewLoopDismissed){
  return [PSCustomObject]@{Threshold=5;WindowMinutes=10}
 }
 if($null -eq $script:diagnosticRuntime){return $null}
 $key="codex:"+[string]$task.Id
 if(-not $script:diagnosticRuntime.LoopStates.ContainsKey($key)){return $null}
 $loop=$script:diagnosticRuntime.LoopStates[$key]
 if([bool](Prop $loop 'VerifiedSource' $false) -and
    (-not [bool](Prop $loop 'CanShow' $false) -or [string](Prop $task 'StartKey' '') -cne [string](Prop $loop 'StartKey' '') -or
     [string](Prop $task 'ActivityIdentity' '') -cne [string](Prop $loop 'SourceIdentity' '') -or
     -not [string]::Equals([string](Prop $task 'ActivityPath' ''),[string](Prop $loop 'SourcePath' ''),[StringComparison]::OrdinalIgnoreCase))){return $null}
 if(-not $loop.Warning -or $loop.Dismissed){return $null}
 return $loop
}

function Try-DismissCodexLoop([string]$key,[string]$warningId) {
 if($null -eq $script:diagnosticRuntime -or -not $script:diagnosticRuntime.LoopStates.ContainsKey($key)){return $false}
 $loop=$script:diagnosticRuntime.LoopStates[$key]
 if(-not [bool](Prop $loop 'Warning' $false) -or -not $warningId -or [string](Prop $loop 'WarningId' '') -cne $warningId){return $false}
 if($script:sourceWorkerActive){
  $proof=[PSCustomObject]@{WarningId=$warningId;StartKey=[string](Prop $loop 'StartKey' '');SourceIdentity=[string](Prop $loop 'SourceIdentity' '');SourcePath=[string](Prop $loop 'SourcePath' '')}
  if(-not [bool](Prop $loop 'VerifiedSource' $false) -or -not [bool](Prop $loop 'CanShow' $false) -or
     -not $proof.StartKey -or -not $proof.SourceIdentity -or -not $proof.SourcePath){return $false}
  $payload=ConvertTo-Json -InputObject $proof -Compress
  if(-not (Send-SourceCommand 'diagnostic-dismiss' $key $payload)){return $false}
 }
 $loop.Dismissed=$true
 return $true
}

function Try-DismissClaudeLoop([string]$id,[string]$warningId) {
 $session=if($id.StartsWith('claude:')){$id.Substring(7)}else{$id}
 if(-not $session -or -not $warningId -or -not $script:claudeLoopStates.ContainsKey($session)){return $false}
 $loop=$script:claudeLoopStates[$session]
 if(-not [bool](Prop $loop 'Warning' $false) -or [string](Prop $loop 'WarningId' '') -cne $warningId){return $false}
 $loop.Dismissed=$true
 return $true
}

function Loop-WarningMessage($loop) {
 if($script:resolvedLanguage -eq 'en'){return "Possible loop: one command failed with the same code at least $($loop.Threshold) times in $($loop.WindowMinutes) min."}
 return "Возможный цикл: одна команда завершилась с одинаковым кодом ошибки не менее $($loop.Threshold) раз за $($loop.WindowMinutes) мин."
}

function Get-TaskOrAgentLoopWarning($task) {
 $rootLoop=Get-LoopWarning $task
 if($null -ne $rootLoop){return $rootLoop}
 $agentLoops=New-Object 'Collections.Generic.SortedDictionary[string,object]' ([StringComparer]::Ordinal)
 foreach($agent in @(Prop $task 'RelatedAgents' @())){
  $id=[string](Prop $agent 'Id' '');$provider=[string](Prop $agent 'Provider' '')
  if(-not $id -or -not $provider){continue}
  $loop=Get-LoopWarning $agent;$key=$provider+':'+$id
  if($null -ne $loop -and -not $agentLoops.ContainsKey($key)){$agentLoops.Add($key,$loop)}
 }
 foreach($loop in $agentLoops.Values){return $loop}
 return $null
}

function New-LoopWarningIcon([string]$automationId) {
 $icon=New-Object Windows.Controls.TextBlock
 $icon.Width=16;$icon.Height=16;$icon.FontSize=16
 $icon.FontFamily=New-Object Windows.Media.FontFamily('Segoe Fluent Icons')
 $icon.Text=[char]0xE783;$icon.Foreground=Brush $script:palette.Critical
 $icon.VerticalAlignment='Center';$icon.HorizontalAlignment='Left';$icon.IsHitTestVisible=$false
 [Windows.Automation.AutomationProperties]::SetAutomationId($icon,$automationId)
 return $icon
}

function Add-LoopWarning($container,$loop,[bool]$compact) {
 if($null -eq $loop){return}
 $message=Loop-WarningMessage $loop
 $label=Text $message $(if($compact){11.5}else{12}) $script:palette.Secondary
 if($compact){
  $label.TextWrapping='NoWrap';$label.TextTrimming='CharacterEllipsis';$label.VerticalAlignment='Center'
  Add-ConditionalHint $label $message 'line';[Windows.Automation.AutomationProperties]::SetAutomationId($label,'compact-loop-warning')
  $row=New-Object Windows.Controls.Grid;$row.Height=16;$row.Children.Add($label)|Out-Null
  $container.Children.Add($row)|Out-Null
 }else{$container.Children.Add($label)|Out-Null}
 [Windows.Automation.AutomationProperties]::SetName($label,$message)
}

function Add-CompactSourceWarning($container,[string]$message,[bool]$emptyState=$false) {
 $row=New-Object Windows.Controls.Grid
 $row.Height=if($emptyState){28}else{16}
 if($emptyState){
  $iconColumn=New-Object Windows.Controls.ColumnDefinition;$iconColumn.Width=New-Object Windows.GridLength(22);$row.ColumnDefinitions.Add($iconColumn)
  $icon=New-LoopWarningIcon 'compact-source-icon';$row.Children.Add($icon)|Out-Null
 }
 $messageColumn=New-Object Windows.Controls.ColumnDefinition;$messageColumn.Width=New-Object Windows.GridLength(1,'Star');$row.ColumnDefinitions.Add($messageColumn)
 $label=Text $message $(if($emptyState){12.5}else{11.5}) $(if($emptyState){$script:palette.Activity}else{$script:palette.Muted})
 $label.TextWrapping='NoWrap';$label.TextTrimming='CharacterEllipsis';$label.VerticalAlignment='Center'
 Add-ConditionalHint $label $message 'line'
 [Windows.Automation.AutomationProperties]::SetAutomationId($label,'compact-source-warning')
 [Windows.Automation.AutomationProperties]::SetName($label,$message)
 if($emptyState){[Windows.Controls.Grid]::SetColumn($label,1)}
 $row.Children.Add($label)|Out-Null
 $container.Children.Add($row)|Out-Null
}

function Restore-PendingTaskScroll($view) {
 $state=$view.Tag
 if($null -eq $state -or -not [bool](Prop $state 'Pending' $false) -or $view.ViewportHeight -le 0.5 -or
    $view.ExtentHeight+0.5 -lt [double](Prop $state 'MinimumExtent' 0)){return}
 $offset=[double]$state.Offset
 if([string](Prop $state 'Kind' '') -eq 'plan' -and -not [bool](Prop $state 'Restored' $false) -and [int](Prop $state 'WarningIndex' -1) -ge 0){
  if([bool](Prop $state 'AgentPrefix' $false)){
   $rows=Prop $state 'AgentRows';$index=[int]$state.WarningIndex
   if($null -eq $rows -or $index -ge $rows.Children.Count -or -not $rows.IsArrangeValid){return}
   $row=$rows.Children[$index]
   if(-not $row.IsArrangeValid -or $row.ActualHeight -le 0){return}
   try{$rowBottom=$row.TranslatePoint([Windows.Point]::new(0,$row.ActualHeight),$view.Content).Y}catch{return}
   $offset=[Math]::Max(0,$rowBottom-$view.ViewportHeight)
  }else{
   $offset=([double]$state.ActiveIndex*22)+[Math]::Max(0,(([int]$state.WarningIndex+2)*22)-$view.ViewportHeight)
  }
 }
 $state.Offset=[Math]::Max(0,[Math]::Min($offset,$view.ScrollableHeight))
 if([Math]::Abs($view.VerticalOffset-[double]$state.Offset) -le 0.5){$state.Pending=$false;return}
 $view.ScrollToVerticalOffset([double]$state.Offset)
}

function Add-Steps($container, $steps, [bool]$hidePlanState=$false, $task=$null) {
 $all = @($steps)
 if($all.Count -eq 0){
  $empty = Text (Tr "План ещё не опубликован этой задачей") 12.5 $script:palette.Activity
  $empty.Margin=New-Object Windows.Thickness(0,11,0,0); $container.Children.Add($empty)|Out-Null
  return
 }
 $agentsAtTitle=$null -ne $task -and -not (Related-AgentCountAtStep $task)
 $agentPrefix=$agentsAtTitle -and $script:relatedAgentsExpanded.ContainsKey([string](Prop $task 'Id' '')) -and @(Prop $task 'RelatedAgents' @()).Count -gt 0
 $scroll = New-Object Windows.Controls.ScrollViewer; $scroll.Height=110+$(if($agentsAtTitle){Related-ContentHeight $task}else{0}); $scroll.Margin=New-Object Windows.Thickness(0,11,0,0); $scroll.VerticalScrollBarVisibility='Auto'; $scroll.HorizontalScrollBarVisibility="Disabled"
 [Windows.Automation.AutomationProperties]::SetAutomationId($scroll,'plan-steps-scroll')
 $rail = New-Object Windows.Controls.StackPanel
 $agentRowsForScroll=$null
 if($agentsAtTitle){
  $agentDetails=New-Object Windows.Controls.StackPanel;$agentDetails.Margin=New-Object Windows.Thickness(($script:planMarkerColumnWidth+$script:planTextInset),5,0,0)
  Add-RelatedAgentContent $agentDetails $task $false $true
  foreach($child in $agentDetails.Children){if([Windows.Automation.AutomationProperties]::GetAutomationId($child) -ceq 'related-agent-actions'){$agentRowsForScroll=$child;break}}
  if($agentDetails.Children.Count -gt 0){$rail.Children.Add($agentDetails)|Out-Null}
 }
 $activeIndex=-1; $pendingIndex=-1; $stepIndex=0
 foreach ($step in $all) {
  $row=New-Object Windows.Controls.Grid; $row.Height=22
  $c1=New-Object Windows.Controls.ColumnDefinition; $c1.Width=New-Object Windows.GridLength($script:planMarkerColumnWidth)
  $c2=New-Object Windows.Controls.ColumnDefinition; $c2.Width=New-Object Windows.GridLength(1,"Star")
  $row.ColumnDefinitions.Add($c1); $row.ColumnDefinitions.Add($c2)
  $state=[string](Prop $step "status" "pending")
  $showAgentCount=$state -eq 'active' -and -not $hidePlanState -and $null -ne $task -and (Related-AgentCountAtStep $task)
  if($showAgentCount){$c3=New-Object Windows.Controls.ColumnDefinition;$c3.Width=[Windows.GridLength]::Auto;$row.ColumnDefinitions.Add($c3)}
  if($state -eq "active" -and $activeIndex -lt 0){$activeIndex=$stepIndex}
  if($state -eq "pending" -and $pendingIndex -lt 0){$pendingIndex=$stepIndex}
  if($hidePlanState){$state="pending"}
  $markerCanvas=New-Object Windows.Controls.Grid; $markerCanvas.Width=16; $markerCanvas.Height=16; $markerCanvas.HorizontalAlignment="Left"; $markerCanvas.VerticalAlignment="Center"
  $marker=New-Object Windows.Controls.Border; $marker.Width=14; $marker.Height=14; $marker.CornerRadius=New-Object Windows.CornerRadius(7); $marker.HorizontalAlignment="Center"; $marker.VerticalAlignment="Center"
  if($state -eq "done"){
   $marker.Background=Brush $script:palette.Raised
   $check=New-Object Windows.Shapes.Path; $check.Data=[Windows.Media.Geometry]::Parse("M 2,7 L 5.2,10 L 11.5,3.5"); $check.Width=11; $check.Height=9; $check.Stretch="Uniform"; $check.Stroke=Brush $script:accentHex; $check.StrokeThickness=1.5; $check.StrokeStartLineCap="Round"; $check.StrokeEndLineCap="Round"; $check.StrokeLineJoin="Round"; $check.HorizontalAlignment="Center"; $check.VerticalAlignment="Center"; $marker.Child=$check
  }elseif($state -eq "active"){
   $marker.Background=Brush $script:accentHex
  }else{$marker.Background=Brush $script:palette.Surface; $marker.BorderBrush=Brush $script:palette.Muted; $marker.BorderThickness=New-Object Windows.Thickness(1)}
  $markerCanvas.Children.Add($marker)|Out-Null;[Windows.Controls.Grid]::SetColumn($markerCanvas,0)
  $labelColor=if($state -eq "active"){$script:palette.Primary}elseif($state -eq "done"){$script:palette.Done}else{$script:palette.Pending}
  $stepTitle=[string](Prop $step "title" (Tr "Без названия"))
  if($script:resolvedLanguage -eq 'en' -and [bool](Prop $step 'generated' $false)){$stepTitle='Step '+[string](Prop $step 'id' '')}
  $label=Text $stepTitle 15 $labelColor 'SemiBold'
  [Windows.Automation.AutomationProperties]::SetAutomationId($label,'plan-step-title')
  $labelRightInset=if($showAgentCount){6}else{0}
  $label.Margin=New-Object Windows.Thickness($script:planTextInset,0,$labelRightInset,0); $label.TextWrapping="NoWrap"; $label.TextTrimming="CharacterEllipsis"; Add-ConditionalHint $label $stepTitle "line"; $label.VerticalAlignment="Center"; [Windows.Controls.Grid]::SetColumn($label,1)
  $row.Children.Add($markerCanvas)|Out-Null; $row.Children.Add($label)|Out-Null; $rail.Children.Add($row)|Out-Null
  if($showAgentCount){$agentButton=New-RelatedAgentButton $task 'expanded' $true;[Windows.Controls.Grid]::SetColumn($agentButton,2);$row.Children.Add($agentButton)|Out-Null}
  if($showAgentCount){
   $agentDetails=New-Object Windows.Controls.StackPanel;$agentDetails.Margin=New-Object Windows.Thickness(($script:planMarkerColumnWidth+$script:planTextInset),0,0,0)
   Add-RelatedAgentContent $agentDetails $task $false $true
   if($agentDetails.Children.Count -gt 0){$rail.Children.Add($agentDetails)|Out-Null}
  }
  $stepIndex++
 }
 $focusIndex=if($activeIndex -ge 0){$activeIndex}elseif($pendingIndex -ge 0){$pendingIndex}else{[Math]::Max(0,$all.Count-2)}
  $focusOffset=if($agentPrefix){[double]0}else{[double]($focusIndex*22)};$baseOffset=$focusOffset;$warningIndex=-1;$restored=$false;$warnings=@()
  $taskId=if($null -ne $task){[string](Prop $task 'Id' '')}else{''}
  $startKey=if($null -ne $task){[string](Prop $task 'StartKey' '')}else{''}
  $provider=if($null -ne $task){[string](Prop $task 'Provider' '')}else{''}
  $sourcePath=if($null -ne $task){[string](Prop $task 'ActivityPath' '')}else{''}
  $sourceIdentity=if($null -ne $task){[string](Prop $task 'ActivityIdentity' '')}else{''}
  $expanded=$taskId -and $script:relatedAgentsExpanded.ContainsKey($taskId)
  $minimumExtent=[double]($all.Count*22)
  if($agentPrefix -or ($activeIndex -ge 0 -and -not $hidePlanState -and $null -ne $task -and
     (Related-AgentCountAtStep $task) -and $expanded)){
   $minimumExtent+=[double](@(Prop $task 'RelatedAgents' @()).Count*22)
   if($agentPrefix){$minimumExtent+=10}
   $warnings=@(Related-LoopWarnings $task)
   if($warnings.Count -gt 0){$warningIndex=[int]$warnings[0].Index}
  }
  $planParts=New-Object 'Collections.Generic.List[string]'
  foreach($step in $all){foreach($field in @('id','status','title')){$value=[string](Prop $step $field '');$planParts.Add($value.Length.ToString()+':'+$value)}}
  $planKey=$planParts -join '|'
  $warningKeys=[string[]]@($warnings | ForEach-Object {[string]$_.Key})
  $oldWarnings=[string[]]@(Previous-TaskWarningKeys $taskId $startKey $provider $sourcePath $sourceIdentity)
  $newWarnings=@($warnings | Where-Object {$oldWarnings -cnotcontains [string]$_.Key})
  if($newWarnings.Count -gt 0){$warningIndex=[int]$newWarnings[0].Index}
  $positions=Get-Variable -Scope Script -Name planScrollPositions -ErrorAction SilentlyContinue
  $relatedPositions=Get-Variable -Scope Script -Name relatedScrollPositions -ErrorAction SilentlyContinue
  $previous=$null;$sameViewport=$false
  if($taskId -and $null -ne $positions -and $null -ne $positions.Value -and $positions.Value.ContainsKey($taskId)){
   $previous=$positions.Value[$taskId];$sameViewport=$true
  }elseif($taskId -and $null -ne $relatedPositions -and $null -ne $relatedPositions.Value -and $relatedPositions.Value.ContainsKey($taskId)){
   $previous=$relatedPositions.Value[$taskId]
  }
  if($null -ne $previous){
   if([string]$previous.StartKey -ceq $startKey -and [string]$previous.Provider -ceq $provider -and
      [string]::Equals([string]$previous.SourcePath,$sourcePath,[StringComparison]::OrdinalIgnoreCase) -and
      [string]$previous.SourceIdentity -ceq $sourceIdentity){
    $previousAutoPending=[bool]$previous.Pending -and [bool]$previous.AutoFocus
    $baseOffset=if($previousAutoPending){[double]$previous.BaseOffset}else{[double]$previous.Offset}
    $canRestore=$sameViewport -and [int]$previous.ActiveIndex -eq $activeIndex -and [string]$previous.PlanKey -ceq $planKey -and [bool]$previous.Expanded -eq [bool]$expanded -and [bool](Prop $previous 'AgentPrefix' $false) -eq [bool]$agentPrefix
    if(-not $canRestore){$baseOffset=if($agentPrefix){[double]0}else{[double]($focusIndex*22)}}
    if($newWarnings.Count -eq 0 -and $canRestore){
     $focusOffset=$baseOffset;$restored=$true
     if($previousAutoPending){
      $pendingWarning=@($warnings | Where-Object {[string]$_.Key -ceq [string]$previous.FocusWarningKey})
      if($pendingWarning.Count -gt 0){$warningIndex=[int]$pendingWarning[0].Index;$restored=$false}
     }
    }
    }
  }
  if(-not $restored -and $warningIndex -ge 0){
   $focusOffset=if($agentPrefix){[Math]::Max(0,5+(($warningIndex+1)*22)-$scroll.Height)}else{[double]($focusIndex*22)+[Math]::Max(0,(($warningIndex+2)*22)-$scroll.Height)}
  }
  $focusWarningKey=if($warningIndex -ge 0){[string](@($warnings | Where-Object {[int]$_.Index -eq $warningIndex})[0].Key)}else{''}
  $scroll.Tag=[PSCustomObject]@{Kind='plan';TaskId=$taskId;StartKey=$startKey;Provider=$provider;SourcePath=$sourcePath;SourceIdentity=$sourceIdentity;ActiveIndex=$activeIndex;AgentPrefix=[bool]$agentPrefix;AgentRows=$agentRowsForScroll;PlanKey=$planKey;WarningKeys=$warningKeys;FocusWarningKey=$focusWarningKey;WarningIndex=$warningIndex;Expanded=[bool]$expanded;Offset=$focusOffset;BaseOffset=$baseOffset;AutoFocus=(-not $restored -and $warningIndex -ge 0);MinimumExtent=$minimumExtent;Restored=$restored;Loaded=$false;Pending=$true}
  if($taskId){
   if($null -eq (Get-Variable -Scope Script -Name planScrollViewers -ErrorAction SilentlyContinue)){$script:planScrollViewers=[Collections.Hashtable]::new([StringComparer]::Ordinal)}
   $script:planScrollViewers[$taskId]=$scroll
  }
  $scroll.Add_Loaded({param($sender,$args) $sender.Tag.Loaded=$true;Restore-PendingTaskScroll $sender})
  $scroll.Add_SizeChanged({param($sender,$args) Restore-PendingTaskScroll $sender})
  $scroll.Add_ScrollChanged({param($sender,$args) Restore-PendingTaskScroll $sender})
 $scroll.Add_PreviewMouseWheel({
  param($sender,$eventArgs)
  $atTop=$sender.VerticalOffset -le 0.5
  $atBottom=$sender.VerticalOffset -ge ($sender.ScrollableHeight-0.5)
  $passToCards=$sender.ScrollableHeight -le 0 -or ($eventArgs.Delta -gt 0 -and $atTop) -or ($eventArgs.Delta -lt 0 -and $atBottom)
  if($passToCards){
   $eventArgs.Handled=$true
   $distance=if($eventArgs.Delta -gt 0){-48}else{48}
   $tasksScroll.ScrollToVerticalOffset($tasksScroll.VerticalOffset+$distance)
  }
 })
 $scroll.Content=$rail; $container.Children.Add($scroll)|Out-Null
}

function Refresh-ActivityMotion {
 $enabled=$PreviewMotion -ne "off"
 if($enabled -ne $script:motionEnabled){$script:motionEnabled=$enabled;$script:fingerprint=""}
}

function Task-VisualActive($task) {
 if([bool](Prop $task 'Paused' $false)){return $false}
 if([bool](Prop $task 'Active' $false)){return $true}
 return [string](Prop $task 'Status' '') -eq 'Статус не подтверждён' -and -not [string]::IsNullOrWhiteSpace([string](Prop $task 'StartKey' ''))
}

function New-ActivityIndicator([bool]$active) {
 $track=New-Object Windows.Controls.Canvas; $track.Width=16; $track.Height=16; $track.ClipToBounds=$true; $track.IsHitTestVisible=$false; $track.Tag="ActivityIndicator"
 [Windows.Automation.AutomationProperties]::SetAutomationId($track,'task-activity-indicator')
 $geometry=New-Object Windows.Media.RectangleGeometry; $geometry.Rect=[Windows.Rect]::new(0,6,4,4); $geometry.RadiusX=2; $geometry.RadiusY=2
 $mark=New-Object Windows.Shapes.Path; $mark.Width=16; $mark.Height=16; $mark.Stretch="None"; $mark.Data=$geometry
 $mark.Fill=Brush $(if($active){$script:accentHex}else{$script:palette.Muted})
 $track.Children.Add($mark)|Out-Null
 if($active -and $script:motionEnabled){
  $ease=New-Object Windows.Media.Animation.SineEase; $ease.EasingMode="EaseInOut"
  $animation=New-Object Windows.Media.Animation.RectAnimationUsingKeyFrames
  $animation.Duration=[Windows.Duration]::new([TimeSpan]::FromMilliseconds(900));$animation.AutoReverse=$true;$animation.RepeatBehavior=[Windows.Media.Animation.RepeatBehavior]::Forever
  foreach($entry in @(@([Windows.Rect]::new(0,6,16,4),450),@([Windows.Rect]::new(12,6,4,4),900))){
   $key=New-Object Windows.Media.Animation.EasingRectKeyFrame; $key.Value=$entry[0]; $key.KeyTime=[Windows.Media.Animation.KeyTime]::FromTimeSpan([TimeSpan]::FromMilliseconds([int]$entry[1])); $key.EasingFunction=$ease
   $animation.KeyFrames.Add($key)|Out-Null
  }
  $geometry.BeginAnimation([Windows.Media.RectangleGeometry]::RectProperty,$animation)
 }
 return $track
}

function New-ActivityIndicatorHost([bool]$active) {
 $hostCanvas=New-Object Windows.Controls.Canvas; $hostCanvas.Width=16; $hostCanvas.Height=0; $hostCanvas.VerticalAlignment="Top"; $hostCanvas.HorizontalAlignment="Left"; $hostCanvas.IsHitTestVisible=$false
 $indicator=New-ActivityIndicator $active
 [Windows.Controls.Canvas]::SetTop($indicator,1)
 $hostCanvas.Children.Add($indicator)|Out-Null
 return $hostCanvas
}

function New-TaskTitleLine($task,[double]$rightMargin,[bool]$fixedHeight) {
 $baseTitle=Localized-TaskTitle $task -BaseOnly
 $suffix=if(-not (Related-AgentCountAtStep $task)){Localized-TaskTitle $task -SuffixOnly}else{''}
 $displayTitle=$baseTitle+$suffix
 $fontSize=if($fixedHeight){16}else{13.5}
 $title=Text $baseTitle $fontSize $script:palette.Primary 'SemiBold'
 $title.TextWrapping='NoWrap';$title.TextTrimming='CharacterEllipsis';$title.MaxWidth=390
 [Windows.Automation.AutomationProperties]::SetAutomationId($title,'task-title')
 Add-ConditionalHint $title $baseTitle 'line'
 [Windows.Automation.AutomationProperties]::SetName($title,$displayTitle)
 if($PreviewRelatedAgents -and (($CompactMode -and -not $fixedHeight) -or (-not $CompactMode -and $fixedHeight))){$script:previewHintTarget=$title}
 if(-not $suffix){
  $title.Margin=New-Object Windows.Thickness(0,0,$rightMargin,0)
  if($fixedHeight){$title.Height=22;$title.HorizontalAlignment='Left'}
  return $title
 }
 $line=New-Object Windows.Controls.Grid;$line.Margin=New-Object Windows.Thickness(0,0,$rightMargin,0);$line.MaxWidth=390;$line.HorizontalAlignment='Left'
 if($fixedHeight){$line.Height=22}
 $nameColumn=New-Object Windows.Controls.ColumnDefinition;$nameColumn.Width=New-Object Windows.GridLength(1,'Star')
 $countColumn=New-Object Windows.Controls.ColumnDefinition;$countColumn.Width=[Windows.GridLength]::Auto
 $line.ColumnDefinitions.Add($nameColumn);$line.ColumnDefinitions.Add($countColumn)
 if(-not $fixedHeight){
  $count=Text $suffix $fontSize $script:palette.Primary 'SemiBold';$count.TextWrapping='NoWrap';$count.Tag='related-agent-count'
  [Windows.Controls.Grid]::SetColumn($count,1);$line.Children.Add($title)|Out-Null;$line.Children.Add($count)|Out-Null
  return $line
 }
 $button=New-RelatedAgentButton $task 'expanded'
 [Windows.Controls.Grid]::SetColumn($button,1)
 $line.Children.Add($title)|Out-Null;$line.Children.Add($button)|Out-Null
 return $line
}

function New-RelatedAgentButton($task,[string]$mode,[bool]$activeStep=$false) {
 $suffix=if($activeStep){Related-AgentActionText $task}else{Localized-TaskTitle $task -SuffixOnly}
 $id=[string](Prop $task 'Id' '');$expanded=$script:relatedAgentsExpanded.ContainsKey($id)
 $button=New-Object Windows.Controls.Button;$button.Style=$window.Resources['ProviderTabStyle'];$button.Height=22;$button.Padding=New-Object Windows.Thickness(0);$button.Margin=New-Object Windows.Thickness(0);$button.Cursor=[Windows.Input.Cursors]::Hand
 $button.Tag=[PSCustomObject]@{Id=$id;Mode=$mode}
 $buttonContent=New-Object Windows.Controls.StackPanel;$buttonContent.Orientation='Horizontal'
 $countSize=if($activeStep){13}else{16};$countColor=if($activeStep){$script:palette.Secondary}else{$script:palette.Primary}
 $count=Text $suffix $countSize $countColor 'SemiBold';$count.TextWrapping='NoWrap';$count.Tag='related-agent-count'
 if($activeStep){$count.VerticalAlignment='Center'}
 $arrow=New-Object Windows.Shapes.Path;$arrow.Data=[Windows.Media.Geometry]::Parse('M 4,7 L 10,13 L 16,7');$arrow.Width=9;$arrow.Height=6;$arrow.Stretch='Uniform';$arrow.Stroke=Brush $script:palette.Secondary;$arrow.StrokeThickness=1.3;$arrow.StrokeStartLineCap='Round';$arrow.StrokeEndLineCap='Round';$arrow.StrokeLineJoin='Round';$arrow.Margin=New-Object Windows.Thickness(4,0,0,0);$arrow.VerticalAlignment='Center'
 if($expanded){$arrow.RenderTransformOrigin=[Windows.Point]::new(0.5,0.5);$arrow.RenderTransform=[Windows.Media.ScaleTransform]::new(1,-1)}
 $buttonContent.Children.Add($count)|Out-Null;$buttonContent.Children.Add($arrow)|Out-Null;$button.Content=$buttonContent
 $action=if($script:resolvedLanguage -eq 'en'){if($expanded){'Hide agent actions'}else{'Show agent actions'}}else{if($expanded){'Скрыть действия агентов'}else{'Показать действия агентов'}}
 [Windows.Automation.AutomationProperties]::SetName($button,$action)
 $button.Add_Click({param($sender,$eventArgs)
  $targetId=[string]$sender.Tag.Id;$targetMode=[string]$sender.Tag.Mode
  if($script:relatedAgentsExpanded.ContainsKey($targetId)){[void]$script:relatedAgentsExpanded.Remove($targetId)}else{$script:relatedAgentsExpanded[$targetId]=$true}
  $eventArgs.Handled=$true
  Render-CurrentTasks $script:lastTasks $script:lastAllTasks
  $key=$targetMode+'|'+$targetId
  if($script:relatedAgentButtons.ContainsKey($key)){[void]$script:relatedAgentButtons[$key].Focus()}
 })
 $script:relatedAgentButtons[$mode+'|'+$id]=$button
 return $button
}

function Related-FirstLoopIndex($task) {
 $agents=@(Prop $task 'RelatedAgents' @())
 for($index=0;$index -lt $agents.Count;$index++){if($null -ne (Get-LoopWarning $agents[$index])){return $index}}
 return -1
}

function Related-LoopWarnings($task) {
 $result=New-Object 'Collections.Generic.List[object]'
 $agents=@(Prop $task 'RelatedAgents' @())
 for($index=0;$index -lt $agents.Count;$index++){
  $loop=Get-LoopWarning $agents[$index]
  if($null -eq $loop){continue}
  $id=[string](Prop $agents[$index] 'Id' '');$token=Loop-VisualFingerprint $loop
  $key=$id.Length.ToString()+':'+$id+$token.Length.ToString()+':'+$token
  $result.Add([PSCustomObject]@{Index=$index;Key=$key})
 }
 return $result.ToArray()
}

function Previous-TaskWarningKeys([string]$id,[string]$startKey,[string]$provider,[string]$sourcePath,[string]$sourceIdentity) {
 $keys=New-Object 'Collections.Generic.List[string]'
 foreach($name in @('planScrollPositions','relatedScrollPositions')){
  $variable=Get-Variable -Scope Script -Name $name -ErrorAction SilentlyContinue
  if(-not $id -or $null -eq $variable -or $null -eq $variable.Value -or -not $variable.Value.ContainsKey($id)){continue}
  $state=$variable.Value[$id]
  if([string]$state.StartKey -cne $startKey -or [string]$state.Provider -cne $provider -or
     -not [string]::Equals([string]$state.SourcePath,$sourcePath,[StringComparison]::OrdinalIgnoreCase) -or
     [string]$state.SourceIdentity -cne $sourceIdentity){continue}
  foreach($key in @(Prop $state 'WarningKeys' @())){if($keys -cnotcontains [string]$key){$keys.Add([string]$key)}}
 }
 return $keys.ToArray()
}

function Related-ContentHeight($task) {
 $status=if(Related-AgentStatus $task){20}else{0}
 $id=[string](Prop $task 'Id' '');$count=@(Prop $task 'RelatedAgents' @()).Count
 $list=if($count -gt 0 -and $script:relatedAgentsExpanded.ContainsKey($id) -and -not (Related-AgentCountAtStep $task)){5+[Math]::Min(110,$count*22)}else{0}
 return ($status+$list)
}

function Related-AgentActivity($agent,[bool]$compact) {
 $active=[bool](Prop $agent 'Active' $false)
 $known=[bool](Prop $agent 'ActivityObserved' $false)
 if(($active -or $known) -and -not [bool](Prop $agent 'ActivityIsLast' $false)){$activity=Localized-TaskActivity $agent;if($activity){return $activity}}
 $last=[string](Prop $agent 'AgentLastActivity' '')
 if(-not $compact -and $last){return (Tr 'Последнее: ')+$last}
 if([bool](Prop $agent 'Paused' $false)){return (Tr 'На паузе')}
 return ''
}

function Add-RelatedAgentContent($container,$task,[bool]$compact=$false,[bool]$atActiveStep=$false) {
 $statusText=Related-AgentStatus $task
 if($statusText){
  $status=Text $statusText 11.5 $script:palette.Muted;$status.Margin=New-Object Windows.Thickness(0,4,0,0);$status.Tag='related-agent-status'
  $container.Children.Add($status)|Out-Null
 }
 $id=[string](Prop $task 'Id' '')
 $agents=@(Prop $task 'RelatedAgents' @())
 if(-not $script:relatedAgentsExpanded.ContainsKey($id) -or $agents.Count -eq 0){return}
 $warnings=@(Related-LoopWarnings $task)
 $warningIndex=if($warnings.Count -gt 0){[int]$warnings[0].Index}else{-1};$hasAgentWarning=$warningIndex -ge 0
 $rows=New-Object Windows.Controls.StackPanel
 $scroll=$null
 if($atActiveStep){
  # The plan viewport owns scrolling for both steps and their agents.
  $rows.Margin=New-Object Windows.Thickness(0,0,0,5)
  [Windows.Automation.AutomationProperties]::SetAutomationId($rows,'related-agent-actions')
 }else{
  $scroll=New-Object Windows.Controls.ScrollViewer;$scroll.Height=[Math]::Min(110,$agents.Count*22)
  $scroll.Margin=New-Object Windows.Thickness(0,5,0,0)
  $scroll.VerticalScrollBarVisibility=if($agents.Count -gt 5 -or $hasAgentWarning){'Auto'}else{'Hidden'};$scroll.HorizontalScrollBarVisibility='Disabled'
  [Windows.Automation.AutomationProperties]::SetAutomationId($scroll,'related-agent-actions')
  $startKey=[string](Prop $task 'StartKey' '');$provider=[string](Prop $task 'Provider' '')
  $sourcePath=[string](Prop $task 'ActivityPath' '');$sourceIdentity=[string](Prop $task 'ActivityIdentity' '')
  $warningKeys=[string[]]@($warnings | ForEach-Object {[string]$_.Key})
  $initialOffset=if($hasAgentWarning){[double]($warningIndex*22)}else{[double]0};$baseOffset=[double]0;$restored=$false
  $oldWarnings=[string[]]@(Previous-TaskWarningKeys $id $startKey $provider $sourcePath $sourceIdentity)
  $newWarnings=@($warnings | Where-Object {$oldWarnings -cnotcontains [string]$_.Key})
  if($newWarnings.Count -gt 0){$warningIndex=[int]$newWarnings[0].Index;$initialOffset=[double]($warningIndex*22)}
  $positions=Get-Variable -Scope Script -Name relatedScrollPositions -ErrorAction SilentlyContinue
  $planPositions=Get-Variable -Scope Script -Name planScrollPositions -ErrorAction SilentlyContinue
  $previous=$null;$sameViewport=$false
  if($id -and $null -ne $positions -and $null -ne $positions.Value -and $positions.Value.ContainsKey($id)){
   $previous=$positions.Value[$id];$sameViewport=$true
  }elseif($id -and $null -ne $planPositions -and $null -ne $planPositions.Value -and $planPositions.Value.ContainsKey($id)){
   $previous=$planPositions.Value[$id]
  }
  if($null -ne $previous){
   if([string]$previous.StartKey -ceq $startKey -and [string]$previous.Provider -ceq $provider -and
      [string]::Equals([string]$previous.SourcePath,$sourcePath,[StringComparison]::OrdinalIgnoreCase) -and
      [string]$previous.SourceIdentity -ceq $sourceIdentity){
    $previousAutoPending=[bool]$previous.Pending -and [bool]$previous.AutoFocus
    $baseOffset=if(-not $sameViewport){[double]0}elseif($previousAutoPending){[double]$previous.BaseOffset}else{[double]$previous.Offset}
    if($newWarnings.Count -eq 0 -and $sameViewport){
     $initialOffset=$baseOffset;$restored=$true
     if($previousAutoPending){
      $pendingWarning=@($warnings | Where-Object {[string]$_.Key -ceq [string]$previous.FocusWarningKey})
      if($pendingWarning.Count -gt 0){$warningIndex=[int]$pendingWarning[0].Index;$initialOffset=[double]($warningIndex*22);$restored=$false}
     }
    }
   }
  }
  $focusWarningKey=if($warningIndex -ge 0){[string](@($warnings | Where-Object {[int]$_.Index -eq $warningIndex})[0].Key)}else{''}
  $scroll.Tag=[PSCustomObject]@{Kind='related';StartKey=$startKey;Provider=$provider;SourcePath=$sourcePath;SourceIdentity=$sourceIdentity;WarningKeys=$warningKeys;FocusWarningKey=$focusWarningKey;WarningIndex=$warningIndex;Offset=$initialOffset;BaseOffset=$baseOffset;AutoFocus=(-not $restored -and $warningIndex -ge 0);MinimumExtent=[double]($agents.Count*22);Restored=$restored;Loaded=$false;Pending=$true}
  if($id){
   if($null -eq (Get-Variable -Scope Script -Name relatedScrollViewers -ErrorAction SilentlyContinue)){$script:relatedScrollViewers=[Collections.Hashtable]::new([StringComparer]::Ordinal)}
   $script:relatedScrollViewers[$id]=$scroll
  }
  $scroll.Add_Loaded({param($sender,$eventArgs) $sender.Tag.Loaded=$true;Restore-PendingTaskScroll $sender})
  $scroll.Add_SizeChanged({param($sender,$eventArgs) Restore-PendingTaskScroll $sender})
  $scroll.Add_ScrollChanged({param($sender,$eventArgs) Restore-PendingTaskScroll $sender})
 }
 foreach($agent in $agents){
  $name=[string](Prop $agent 'AgentNickname' '')
  if(-not $name){$name=if($script:resolvedLanguage -eq 'en'){'Agent'}else{'Агент'}}
  $agentLoop=Get-LoopWarning $agent
  $activity=if($null -ne $agentLoop){Loop-WarningMessage $agentLoop}else{Related-AgentActivity $agent $compact}
  $row=New-Object Windows.Controls.Grid;$row.Height=22
  $nameColumn=New-Object Windows.Controls.ColumnDefinition;$nameColumn.Width=[Windows.GridLength]::Auto;$row.ColumnDefinitions.Add($nameColumn)
  if($null -ne $agentLoop){$iconColumn=New-Object Windows.Controls.ColumnDefinition;$iconColumn.Width=[Windows.GridLength]::Auto;$row.ColumnDefinitions.Add($iconColumn)}
  $activityColumn=New-Object Windows.Controls.ColumnDefinition;$activityColumn.Width=[Windows.GridLength]::new(1,[Windows.GridUnitType]::Star);$row.ColumnDefinitions.Add($activityColumn)
  $nameText=$name
  $nameColor=$script:palette.Primary
  $nameBlock=Text $nameText 12 $nameColor 'SemiBold';$nameBlock.MaxWidth=140;$nameBlock.TextWrapping='NoWrap';$nameBlock.TextTrimming='CharacterEllipsis';$nameBlock.VerticalAlignment='Center'
  Add-ConditionalHint $nameBlock $nameText 'line';[Windows.Automation.AutomationProperties]::SetAutomationId($nameBlock,'related-agent-name');$row.Children.Add($nameBlock)|Out-Null
  if($null -ne $agentLoop){
   $agentIcon=New-LoopWarningIcon 'related-agent-loop-icon';$agentIcon.Margin=New-Object Windows.Thickness(3,0,0,0)
   [Windows.Controls.Grid]::SetColumn($agentIcon,1);$row.Children.Add($agentIcon)|Out-Null
  }
  $activityBlock=Text $activity 12 $script:palette.Activity;$activityBlock.Margin=New-Object Windows.Thickness(3,0,0,0);$activityBlock.TextWrapping='NoWrap';$activityBlock.TextTrimming='CharacterEllipsis';$activityBlock.VerticalAlignment='Center'
  [Windows.Controls.Grid]::SetColumn($activityBlock,$(if($null -ne $agentLoop){2}else{1}));Add-ConditionalHint $activityBlock $activity 'line';[Windows.Automation.AutomationProperties]::SetAutomationId($activityBlock,'related-agent-action');$row.Children.Add($activityBlock)|Out-Null
  $rows.Children.Add($row)|Out-Null
 }
 if($atActiveStep){$container.Children.Add($rows)|Out-Null}
 else{
  $scroll.Content=$rows
  $container.Children.Add($scroll)|Out-Null
 }
}

function Add-Card($task) {
 $stepCount=@($task.Steps).Count
 $hideClaudePlanState=([string]$task.Provider -in @("claude","codex") -and (-not [bool](Prop $task "PlanConfirmed" $true) -or [string](Prop $task "Status" "") -eq "Статус не подтверждён"))
 $loop=Get-LoopWarning $task
 if($null -eq $loop -and -not $script:relatedAgentsExpanded.ContainsKey([string](Prop $task 'Id' ''))){$loop=Get-TaskOrAgentLoopWarning $task}
 $card=New-Object Windows.Controls.Grid; if($stepCount -gt 0){$card.Height=$(if($script:showProviderLabels){278}else{258})+(Related-ContentHeight $task)}; $card.Margin=New-Object Windows.Thickness(0,0,0,12)
 $cardShape=New-Object Windows.Shapes.Path; $cardShape.Fill=Brush $script:palette.Raised; $cardShape.Stroke=Brush $(if(Task-VisualActive $task){$script:palette.CardBorder}else{$script:palette.Border}); $cardShape.StrokeThickness=1; $cardShape.IsHitTestVisible=$false
 $cardContent=New-Object Windows.Controls.Border; $cardContent.Padding=New-Object Windows.Thickness(16,15,16,14)
 $card.Children.Add($cardShape)|Out-Null; $card.Children.Add($cardContent)|Out-Null
 $card.Tag=$cardShape
 $card.Add_SizeChanged({param($sender,$args) if($sender.ActualWidth -gt 0 -and $sender.ActualHeight -gt 0){$sender.Tag.Data=Provider-TabGeometry $sender.ActualWidth $sender.ActualHeight $script:cardRadius 0.5}})
 $stack=New-Object Windows.Controls.StackPanel
 if($script:showProviderLabels){$providerLabel=Text ([string]$task.ProviderName) 11.5 $script:accentHex "SemiBold";$providerLabel.Margin=New-Object Windows.Thickness(0,0,0,3);$stack.Children.Add($providerLabel)|Out-Null}
 $header=New-Object Windows.Controls.Grid
 $c1=New-Object Windows.Controls.ColumnDefinition; $c1.Width=New-Object Windows.GridLength(1,"Star"); $c2=New-Object Windows.Controls.ColumnDefinition; $c2.Width=[Windows.GridLength]::Auto; $header.ColumnDefinitions.Add($c1); $header.ColumnDefinitions.Add($c2)
 $titleStack=New-Object Windows.Controls.StackPanel
 $title=New-TaskTitleLine $task 14 $true;$titleStack.Children.Add($title)|Out-Null
 $activityText=if($null -ne $loop){Loop-WarningMessage $loop}else{Localized-TaskActivity $task}; $activity=Text $activityText 12 $script:palette.Activity; $activity.MaxWidth=390; $activity.HorizontalAlignment="Left"; $activity.MaxHeight=34; $activity.TextTrimming="CharacterEllipsis"
 if($null -ne $loop){[Windows.Automation.AutomationProperties]::SetAutomationId($activity,'expanded-loop-warning')}
 $activity.Margin=New-Object Windows.Thickness($script:planTextInset,0,0,0)
  if($null -eq $loop){[Windows.Automation.AutomationProperties]::SetAutomationId($activity,'related-parent-activity')}
  if($activityText -and $stepCount -gt 0){
   $baseCardHeight=[double]$card.Height
   $activity.Add_SizeChanged(({param($sender,$eventArgs)
    $nextHeight=$baseCardHeight-34+[Math]::Min(34,[Math]::Max(0,$sender.ActualHeight))
    if([Math]::Abs($card.Height-$nextHeight) -gt 0.25){$card.Height=$nextHeight}
   }).GetNewClosure())
  }
 if($activityText){Add-ConditionalHint $activity $activityText "wrap"}
 $activityRow=New-Object Windows.Controls.Grid; $activityRow.Margin=if($activityText){New-Object Windows.Thickness(0,5,14,0)}else{New-Object Windows.Thickness(0)}
 $activityMarkColumn=New-Object Windows.Controls.ColumnDefinition; $activityMarkColumn.Width=New-Object Windows.GridLength($script:planMarkerColumnWidth); $activityTextColumn=New-Object Windows.Controls.ColumnDefinition; $activityTextColumn.Width=New-Object Windows.GridLength(1,"Star"); $activityRow.ColumnDefinitions.Add($activityMarkColumn); $activityRow.ColumnDefinitions.Add($activityTextColumn)
 if($null -ne $loop){$indicatorHost=New-LoopWarningIcon 'expanded-loop-icon';$indicatorHost.VerticalAlignment='Top';$activityRow.Children.Add($indicatorHost)|Out-Null}
 elseif($activityText){$indicatorHost=New-ActivityIndicatorHost (Task-VisualActive $task);$activityRow.Children.Add($indicatorHost)|Out-Null}
 [Windows.Controls.Grid]::SetColumn($activity,1);$activityRow.Children.Add($activity)|Out-Null;$titleStack.Children.Add($activityRow)|Out-Null
 if(-not $CompactMode -and $PreviewActiveTasks -ge 0 -and $null -eq $script:previewHintTarget -and $activityText){$script:previewHintTarget=$activity}
 $progressLabel=Progress-Label $task
 $percent=Text $progressLabel 16 $script:palette.Primary "SemiBold"; $percent.Height=22; $percent.VerticalAlignment="Top"; if($task.ProgressKind -eq "approximate"){$percent.ToolTip=Tr "Приблизительная оценка"}; [Windows.Controls.Grid]::SetColumn($percent,1)
 $header.Children.Add($titleStack)|Out-Null; $header.Children.Add($percent)|Out-Null; $stack.Children.Add($header)|Out-Null
 if($stepCount -eq 0 -and -not (Related-AgentCountAtStep $task)){
  $relatedDetails=New-Object Windows.Controls.StackPanel;$relatedDetails.Margin=New-Object Windows.Thickness(($script:planMarkerColumnWidth+$script:planTextInset),0,0,0)
  Add-RelatedAgentContent $relatedDetails $task
  if($relatedDetails.Children.Count -gt 0){$stack.Children.Add($relatedDetails)|Out-Null}
 }
 if(-not $hideClaudePlanState -and $task.ProgressKind -ne "none" -and $null -ne $task.Progress){$bar=New-Object Windows.Controls.ProgressBar; $bar.Maximum=100; $bar.Value=$task.Progress; $bar.Margin=New-Object Windows.Thickness(0,14,0,0); $stack.Children.Add($bar)|Out-Null}
 if($stepCount -gt 0){
  Add-Steps $stack $task.Steps $hideClaudePlanState $task
  $planNote=Plan-StatusNote $task
  $metaText=$(if($planNote){$planNote}else{Tr 'План задачи'})+' · '+(Plan-StepCount $stepCount)
  if($task.Updated -ne [DateTime]::MinValue){$metaText += " · "+$task.Updated.ToString("HH:mm")}
  $meta=Text $metaText 11.5 $script:palette.Muted; $meta.Margin=New-Object Windows.Thickness(0,11,0,0); $stack.Children.Add($meta)|Out-Null
 }
 $cardContent.Child=$stack; $tasksPanel.Children.Add($card)|Out-Null
}

function Add-CompactTask($task,[string]$sourceWarning='') {
 if($script:compactShowProviderLabels){$providerLabel=Text ([string]$task.ProviderName) 10.5 $script:accentHex "SemiBold";$providerLabel.Margin=New-Object Windows.Thickness(0,0,0,2);$compactTasksPanel.Children.Add($providerLabel)|Out-Null}
 $container=New-Object Windows.Controls.Grid; $container.Margin=New-Object Windows.Thickness(0)
 $r1=New-Object Windows.Controls.RowDefinition; $r1.Height=[Windows.GridLength]::Auto
 $r2=New-Object Windows.Controls.RowDefinition; $r2.Height=[Windows.GridLength]::Auto
 $r3=New-Object Windows.Controls.RowDefinition; $r3.Height=New-Object Windows.GridLength(20)
 $container.RowDefinitions.Add($r1); $container.RowDefinitions.Add($r2); $container.RowDefinitions.Add($r3)

 $header=New-Object Windows.Controls.Grid
 $c1=New-Object Windows.Controls.ColumnDefinition; $c1.Width=New-Object Windows.GridLength(1,"Star")
 $c2=New-Object Windows.Controls.ColumnDefinition; $c2.Width=[Windows.GridLength]::Auto
 $header.ColumnDefinitions.Add($c1); $header.ColumnDefinitions.Add($c2)
 $title=New-TaskTitleLine $task 10 $false
 $progressLabel=Progress-Label $task
 if($progressLabel -and (Related-AgentCountAtStep $task)){$progressLabel+=Localized-TaskTitle $task -SuffixOnly}
 $percent=Text $progressLabel 13.5 $script:palette.Primary "SemiBold"; $percent.VerticalAlignment="Center"; if($task.ProgressKind -eq "approximate"){$percent.ToolTip=Tr "Приблизительная оценка"}
 [Windows.Controls.Grid]::SetColumn($title,0); [Windows.Controls.Grid]::SetColumn($percent,1)
 $header.Children.Add($title)|Out-Null; $header.Children.Add($percent)|Out-Null
 [Windows.Controls.Grid]::SetRow($header,0); $container.Children.Add($header)|Out-Null

 $activityText=if($script:compactWorkerError){''}else{Localized-CompactTaskActivity $task}
 $loop=if($script:compactWorkerError){$null}else{Get-TaskOrAgentLoopWarning $task}
 $showLoop=($null -ne $loop -and -not $sourceWarning)
 $hasWarning=($showLoop -or [bool]$sourceWarning)
 $activityRow=New-Object Windows.Controls.Grid; $activityRow.Height=16; $activityRow.Margin=New-Object Windows.Thickness(0,2,0,0)
 $activityMarkColumn=New-Object Windows.Controls.ColumnDefinition; $activityMarkColumn.Width=New-Object Windows.GridLength(22); $activityTextColumn=New-Object Windows.Controls.ColumnDefinition; $activityTextColumn.Width=New-Object Windows.GridLength(1,"Star"); $activityRow.ColumnDefinitions.Add($activityMarkColumn); $activityRow.ColumnDefinitions.Add($activityTextColumn)
 if($sourceWarning){
  $warningIcon=New-LoopWarningIcon 'compact-source-icon'
  $activityRow.Children.Add($warningIcon)|Out-Null
 }elseif($showLoop){
  $warningIcon=New-LoopWarningIcon 'compact-loop-icon'
  $activityRow.Children.Add($warningIcon)|Out-Null
 }elseif($activityText -or $hasWarning){
  $indicatorHost=New-ActivityIndicatorHost (Task-VisualActive $task)
  $indicatorHost.Margin=New-Object Windows.Thickness(0)
  $activityRow.Children.Add($indicatorHost)|Out-Null
 }
 if($sourceWarning){
  $sourceContent=New-Object Windows.Controls.StackPanel
  Add-CompactSourceWarning $sourceContent $sourceWarning
  [Windows.Controls.Grid]::SetColumn($sourceContent,1);$activityRow.Children.Add($sourceContent)|Out-Null
 }elseif($showLoop){
  $loopContent=New-Object Windows.Controls.StackPanel
  Add-LoopWarning $loopContent $loop $true
  [Windows.Controls.Grid]::SetColumn($loopContent,1);$activityRow.Children.Add($loopContent)|Out-Null
 }else{
  $activity=Text $activityText 11.5 $script:palette.Activity; $activity.VerticalAlignment='Center'; $activity.TextWrapping="NoWrap"; $activity.TextTrimming="CharacterEllipsis"; Add-ConditionalHint $activity $activityText "line"; [Windows.Automation.AutomationProperties]::SetName($activity,$activityText)
  [Windows.Automation.AutomationProperties]::SetAutomationId($activity,'compact-task-activity')
  [Windows.Controls.Grid]::SetColumn($activity,1);$activityRow.Children.Add($activity)|Out-Null
  if($CompactMode -and $PreviewActiveTasks -ge 0 -and $null -eq $script:previewHintTarget){$script:previewHintTarget=$activity}
 }
 [Windows.Controls.Grid]::SetRow($activityRow,1); $container.Children.Add($activityRow)|Out-Null
 $warningPanel=New-Object Windows.Controls.StackPanel
 $planNoteText=Plan-StatusNote $task
 if($planNoteText){$planNote=Text $planNoteText 11.5 $script:palette.Muted;$planNote.TextWrapping='NoWrap';$planNote.TextTrimming='CharacterEllipsis';Add-ConditionalHint $planNote $planNoteText 'line';$warningPanel.Children.Add($planNote)|Out-Null}
 [Windows.Controls.Grid]::SetRow($warningPanel,2); $container.Children.Add($warningPanel)|Out-Null
 $hideClaudePlanState=([string]$task.Provider -in @('claude','codex') -and (-not [bool](Prop $task 'PlanConfirmed' $true) -or [string](Prop $task 'Status' '') -eq 'Статус не подтверждён'))
 if(-not $hideClaudePlanState -and $task.ProgressKind -ne "none" -and $null -ne $task.Progress){$bar=New-Object Windows.Controls.ProgressBar; $bar.Maximum=100; $bar.Value=$task.Progress; $bar.Height=2; $bar.VerticalAlignment='Top'; $bar.Margin=New-Object Windows.Thickness(0,$(if($planNoteText){18}else{4}),0,0); [Windows.Controls.Grid]::SetRow($bar,2); $container.Children.Add($bar)|Out-Null}
 $compactTasksPanel.Children.Add($container)|Out-Null
}

function Add-CompactDot($task,[bool]$selected) {
 $button=New-Object Windows.Controls.Button
 $button.Style=$window.Resources["CompactDotStyle"]
 $button.Tag=[string]$task.Id
 [Windows.Automation.AutomationProperties]::SetName($button,(Tr "Показать задачу: ")+(Localized-TaskTitle $task -BaseOnly))
 $dot=New-Object Windows.Controls.Border
 $dot.Width=7; $dot.Height=7; $dot.CornerRadius=New-Object Windows.CornerRadius(3.5)
 $dot.Background=Brush $(if($selected){$script:accentHex}else{$script:palette.Scroll})
 $button.Content=$dot
 $button.Add_Click({param($sender,$eventArgs) $script:compactTaskId=[string]$sender.Tag;$script:compactSelectionRevision++;$script:compactManualSelectionPending=$true; Render-CompactTasks $script:lastAllTasks})
 $compactDotsPanel.Children.Add($button)|Out-Null
}

function Sync-CompactDots($tasks) {
 $items=@($tasks)
 if($items.Count -le 1){$compactDotsPanel.Children.Clear();$compactDotsPanel.Visibility='Collapsed';return}
 $compactDotsPanel.Visibility='Visible'
 $wanted=New-Object 'Collections.Generic.Dictionary[string,object]' ([StringComparer]::Ordinal)
 foreach($task in $items){$id=[string]$task.Id;if($id -and -not $wanted.ContainsKey($id)){$wanted[$id]=$task}}
 $retained=New-Object 'Collections.Generic.HashSet[string]' ([StringComparer]::Ordinal)
 for($index=$compactDotsPanel.Children.Count-1;$index -ge 0;$index--){
  $button=$compactDotsPanel.Children[$index];$id=[string]$button.Tag
  if($button -isnot [Windows.Controls.Button] -or $button.Content -isnot [Windows.Controls.Border] -or
     -not $wanted.ContainsKey($id) -or -not $retained.Add($id)){$compactDotsPanel.Children.RemoveAt($index)}
 }
 foreach($task in $items){
  $id=[string]$task.Id
  if($wanted.ContainsKey($id) -and $retained.Add($id)){Add-CompactDot $task ($id -ceq $script:compactTaskId)}
 }
 foreach($button in $compactDotsPanel.Children){
  $task=$wanted[[string]$button.Tag]
  [Windows.Automation.AutomationProperties]::SetName($button,(Tr 'Показать задачу: ')+(Localized-TaskTitle $task -BaseOnly))
  $button.Content.Background=Brush $(if([string]$task.Id -ceq $script:compactTaskId){$script:accentHex}else{$script:palette.Scroll})
 }
}

function Prioritize-Tasks($tasks,$previous,[string]$selectedId) {
 $remappedSelection=$false
 if($selectedId -and -not @($tasks|Where-Object {[string]$_.Id -ceq $selectedId}).Count){
  foreach($task in @($tasks)){
   if(@(Prop $task 'RelatedAgentIds' @()) -ccontains $selectedId){$selectedId=[string]$task.Id;$remappedSelection=$true;break}
  }
 }
 $previousById=@{}; $present=@{}; $activated=New-Object Collections.Generic.List[object]
 foreach($task in @($previous)){$previousById[[string]$task.Id]=$task}
 foreach($task in @($tasks)){
  $id=[string]$task.Id; $present[$id]=$true
  if(-not $script:taskPriority.ContainsKey($id)){$script:taskPriority[$id]=0}
  $old=if($previousById.ContainsKey($id)){$previousById[$id]}else{$null}
  $newKey=[string](Prop $task "StartKey" ""); $oldKey=[string](Prop $old "StartKey" "")
  $newTurn=$newKey -and $newKey -cne $oldKey
  $started=[DateTime](Prop $task "Started" ([DateTime]::MinValue))
  $recentUnconfirmed=-not $task.Active -and [string](Prop $task "Status" "") -eq "Статус не подтверждён" -and $newKey -and $started -ne [DateTime]::MinValue -and $started.ToUniversalTime() -ge $script:monitorStartedUtc
  $recentWaiting=-not $task.Active -and [string](Prop $task "Status" "") -eq "Ожидает подтверждения" -and $newKey -and $started -ne [DateTime]::MinValue -and $started.ToUniversalTime() -ge $script:monitorStartedUtc
  if(-not $task.Active -and -not $recentUnconfirmed -and -not $recentWaiting){continue}
  $becameActive=$null -ne $old -and -not $old.Active -and (-not $newKey -or -not $oldKey)
  if($null -eq $old -or $newTurn -or ($task.Active -and $becameActive)){$activated.Add($task)}
 }
 foreach($id in @($script:taskPriority.Keys)){if(-not $present.ContainsKey($id)){[void]$script:taskPriority.Remove($id)}}
 $activatedByStart=@($activated | Sort-Object -Property @{
  Expression={
   $started=[DateTime](Prop $_ "Started" ([DateTime]::MinValue))
   if($started -eq [DateTime]::MinValue){$started=[DateTime](Prop $_ "Updated" ([DateTime]::MinValue))}
   if($started -eq [DateTime]::MinValue){$started}else{$started.ToUniversalTime()}
  }
 }, @{Expression={[string]$_.Id}})
 foreach($task in $activatedByStart){$script:taskPriorityCounter++;$script:taskPriority[[string]$task.Id]=$script:taskPriorityCounter}
 $ordered=@($tasks | Sort-Object -Property @{
  Expression={$script:taskPriority[[string]$_.Id]};Descending=$true
 }, @{
  Expression={if($_.Active){1}else{0}};Descending=$true
 }, @{
  Expression={[DateTime](Prop $_ "Updated" ([DateTime]::MinValue))};Descending=$true
 })
 $selectable=@(Compact-VisibleTasks $ordered)
 $activatedVisible=@(Compact-VisibleTasks $activatedByStart)
 if($activatedVisible.Count -gt 0 -and -not $remappedSelection){$selectedId=[string]$activatedVisible[$activatedVisible.Count-1].Id}
 elseif(-not @($selectable | Where-Object {[string]$_.Id -eq $selectedId}).Count){$selectedId=if($selectable.Count){[string]$selectable[0].Id}else{""}}
 return [PSCustomObject]@{Tasks=$ordered;SelectedId=$selectedId}
}

function Compact-VisibleTasks($tasks) {
 return @($tasks|Where-Object {
  -not [string](Prop $_ 'AgentNickname' '') -and
   ($_.Active -or [string](Prop $_ "Status" "") -in @("Статус не подтверждён","Ожидает подтверждения"))
 })
}

function Compact-ShowProviderLabels($tasks) {
 return @($tasks|ForEach-Object {[string](Prop $_ 'Provider' '')}|Where-Object {$_}|Select-Object -Unique).Count -ge 2
}

function Compact-HasHiddenAgentTasks($tasks) {
 return @($tasks|Where-Object {
  [string](Prop $_ 'AgentNickname' '') -and
   ($_.Active -or [string](Prop $_ 'Status' '') -in @('Статус не подтверждён','Ожидает подтверждения'))
 }).Count -gt 0
}

function Source-WarningGroups([string[]]$Unavailable,[string[]]$PartialConnection,[string[]]$PartialData,[bool]$CodexIncomplete=$false,[bool]$Compact=$false) {
 $coverage=$CodexIncomplete -and $Unavailable -ccontains 'Codex' -and $PartialData -cnotcontains 'Codex'
 $data=@($Unavailable | Where-Object {$PartialData -ccontains $_})
 $connection=@($Unavailable | Where-Object {$PartialConnection -ccontains $_ -and $data -cnotcontains $_})
 $full=@($Unavailable | Where-Object {$data -cnotcontains $_ -and $connection -cnotcontains $_ -and (-not $coverage -or $_ -cne 'Codex')})
 return [PSCustomObject]@{Full=$full;Connection=$connection;Data=$data}
}

function Source-WarningText([string[]]$Unavailable,[string[]]$PartialConnection,[string[]]$PartialData,[bool]$CodexIncomplete=$false,[bool]$Compact=$false) {
 $groups=Source-WarningGroups $Unavailable $PartialConnection $PartialData $CodexIncomplete $Compact
 $parts=New-Object 'Collections.Generic.List[string]'
 if($groups.Full.Count){$parts.Add((Tr 'Нет данных от ')+($groups.Full -join ', '))}
 if($groups.Connection.Count){$parts.Add((Tr 'Подключён частично')+': '+($groups.Connection -join ', '))}
 if($groups.Data.Count){$parts.Add((Tr 'Часть данных недоступна')+': '+($groups.Data -join ', '))}
 return ($parts -join '; ')
}

function Source-EmptyText([bool]$incomplete) {
 if($incomplete){return (Tr 'Нет отображаемых задач')}
 return (Tr 'Активных задач сейчас нет')
}

function Render-CompactTasks($tasks) {
 $compactTasksPanel.Children.Clear()
 $compactTasks=@(if(-not $script:compactWorkerError){Compact-VisibleTasks $tasks})
 $script:compactShowProviderLabels=Compact-ShowProviderLabels $compactTasks
 $visibleTasks=@($compactTasks|Select-Object -First 3)
 $compactTasksPanel.VerticalAlignment=if($visibleTasks.Count -gt 0){'Bottom'}else{'Top'}
 if($script:compactWorkerError){
  $warningText=Tr 'Не удалось обновить задачи'
 }else{
  $warningText=Source-WarningText $script:sourceErrors $script:sourcePartialConnections $script:sourcePartialData $script:sourceCodexIncomplete $true
 }
 if($visibleTasks.Count -eq 0){
  if(-not $script:compactWorkerError){$script:compactTaskId=""}
  $hiddenCodexPartial=$script:sourceErrors -ccontains 'Codex' -and $script:sourcePartialData -ccontains 'Codex'
  if($warningText){
   $emptyWarning=New-Object Windows.Controls.StackPanel;$emptyWarning.Margin=New-Object Windows.Thickness(0,5,0,5)
   Add-CompactSourceWarning $emptyWarning $warningText $true
   $compactTasksPanel.Children.Add($emptyWarning)|Out-Null
  }else{
   $compactEmpty=Text (Source-EmptyText ((Compact-HasHiddenAgentTasks $tasks) -or $hiddenCodexPartial -or $script:sourceCodexIncomplete -or [bool]$warningText)) 12.5 $script:palette.Activity
   $compactEmpty.Margin=New-Object Windows.Thickness(0,5,0,5)
   $compactTasksPanel.Children.Add($compactEmpty)|Out-Null
  }
  $script:compactScrollTaskId='';$compactContentScroll.ScrollToTop()
  Sync-CompactDots @()
 } else {
  $selected=@($visibleTasks|Where-Object {[string]$_.Id -eq $script:compactTaskId}|Select-Object -First 1)
  if($selected.Count -eq 0){$selected=@($visibleTasks[0]);$script:compactTaskId=[string]$visibleTasks[0].Id}
  if($script:compactScrollTaskId -cne [string]$selected[0].Id){$compactContentScroll.ScrollToTop();$script:compactScrollTaskId=[string]$selected[0].Id}
  Add-CompactTask $selected[0] $warningText
  Sync-CompactDots $visibleTasks
 }
 $hiddenCount=[Math]::Max(0,$compactTasks.Count-3)
 $compactMoreText.Visibility=$(if($hiddenCount -gt 0){"Visible"}else{"Collapsed"})
 $compactMoreText.Text=$(if($hiddenCount -gt 0){if($script:resolvedLanguage -eq 'en'){"$hiddenCount more tasks"}else{"Ещё $hiddenCount задач"}}else{""})
}

function Compact-Height([int]$activeCount,[bool]$hasSourceErrors=$false,[bool]$hasLoopWarning=$false,[bool]$hasUnconfirmedPlan=$false) {
 # Reserve the existing multi-source compact frame even when no tasks are shown.
 return 197
}

function Move-CompactWindow {
 $work=[Windows.SystemParameters]::WorkArea
 $window.UpdateLayout()
 $window.Left=$work.Right-$window.Width
 $window.Top=$work.Bottom-$window.Height
}

function Set-CompactMode([bool]$compact) {
 if($compact -eq $script:isCompact){return}
 if($compact){
  $script:expandedBounds=[PSCustomObject]@{Left=$window.Left;Top=$window.Top;Width=$window.Width;Height=$window.Height}
  $expandedView.Visibility="Collapsed"; $settingsView.Visibility="Collapsed"; $aboutView.Visibility="Collapsed"; $journalView.Visibility="Collapsed"; $compactView.Visibility="Visible"
  $script:showingSettings=$false; $script:showingAbout=$false; $script:showingJournal=$false
  $window.ResizeMode="NoResize"; $window.MinWidth=0; $window.MinHeight=0; $window.Width=390
  $compactTasks=@(Compact-VisibleTasks $script:lastAllTasks)
  $compactCount=$compactTasks.Count
  $script:compactShowProviderLabels=Compact-ShowProviderLabels $compactTasks
  $visibleTasks=@($compactTasks|Select-Object -First 3)
  $hasLoopWarning=@($visibleTasks|Where-Object {$null -ne (Get-LoopWarning $_)}).Count -gt 0
  $hasUnconfirmedPlan=@($visibleTasks|Where-Object {[bool](Plan-StatusNote $_)}).Count -gt 0
  $compactWarning=Source-WarningText $script:sourceErrors $script:sourcePartialConnections $script:sourcePartialData $script:sourceCodexIncomplete $true
  $window.Height=Compact-Height $compactCount ([bool]$compactWarning) $hasLoopWarning $hasUnconfirmedPlan
  $script:compactScrollTaskId='';$compactContentScroll.ScrollToTop()
  $windowFrame.Margin=New-Object Windows.Thickness(16)
  $script:isCompact=$true; $window.Topmost=$true; Move-CompactWindow
 }else{
  $compactView.Visibility="Collapsed"; $expandedView.Visibility="Visible"
  $window.ResizeMode="CanResize"; $window.MinWidth=500; $window.MinHeight=500
  $windowFrame.Margin=New-Object Windows.Thickness(28)
  if($null -ne $script:expandedBounds){$window.Left=$script:expandedBounds.Left;$window.Top=$script:expandedBounds.Top;$window.Width=$script:expandedBounds.Width;$window.Height=$script:expandedBounds.Height}else{$window.Width=590;$window.Height=760;$window.WindowStartupLocation="CenterScreen"}
  $script:isCompact=$false; $window.Topmost=$true
  Show-PendingUpdate
 }
}

function Show-PendingUpdate {
 if($script:isCompact -or $null -eq $script:availableUpdate -or $script:availableUpdate.Version -ceq $script:dismissedUpdate){return}
 $updateVersionText.Text=if($script:resolvedLanguage -eq 'en'){'Version '+$script:availableUpdate.Version+' is available to download'}else{'Версия '+$script:availableUpdate.Version+' доступна для скачивания'}
 $updateOpenError.Visibility='Collapsed';$updateOverlay.Visibility='Visible'
 $updateLaterButton.Focus()|Out-Null
}

function Hide-UpdateForSession {
 if($null -ne $script:availableUpdate){$script:dismissedUpdate=[string]$script:availableUpdate.Version}
 $updateOverlay.Visibility='Collapsed'
 [Windows.Input.Keyboard]::ClearFocus()|Out-Null
}

function Invoke-UpdateDownload {
 if($null -eq $script:availableUpdate){return}
 $url=[string]$script:availableUpdate.Url
 try{
  $uri=[Uri]$url;$parts=$uri.AbsolutePath.Split('/')
  if($parts.Count -ne 7 -or -not (Get-TrustedReleaseUrl $url $parts[5] $parts[6] 'windows')){throw 'Untrusted release URL'}
  $info=New-Object Diagnostics.ProcessStartInfo;$info.FileName=$url;$info.UseShellExecute=$true
  [void][Diagnostics.Process]::Start($info)
  Hide-UpdateForSession
 }catch{$updateOpenError.Visibility='Visible'}
}

function Invoke-UpdateCheckTick {
 if($script:isStoreEdition -or -not $script:releaseUpdatesAvailable){return}
 if($null -ne $script:updateParserRequest){
  if(-not $script:updateParserRequest.IsCompleted){return}
  $parsed=$null;$valid=$false
  try{
   $output=@($script:updateParser.EndInvoke($script:updateParserRequest))
   if($script:updateParser.Streams.Error.Count -ne 0 -or $output.Count -ne 1){throw 'Invalid update result.'}
   $parsed=$output[0]
   if($null -eq $parsed -or $null -eq $parsed.PSObject.Properties['Update']){throw 'Invalid update result.'}
   $valid=$true
  }catch{}finally{
   try{$script:updateParser.Dispose()}catch{};$script:updateParser=$null;$script:updateParserRequest=$null
  }
  $updateWall=[DateTimeOffset]::UtcNow
  $updateTick=[Diagnostics.Stopwatch]::GetTimestamp()
  Set-UpdateRetryResult $script:updateRetry $valid $script:updateTransportResult $updateTick $updateWall
  $script:updateTransportResult=$null
  if($valid -and $null -ne $parsed.Update){try{$script:availableUpdate=$parsed.Update;Show-PendingUpdate}catch{}}
  return
 }
 if($null -ne $script:updateRequest){
  if(-not $script:updateRequest.IsCompleted){return}
  $result=$null
  try{
   $result=$script:updateRequest.GetAwaiter().GetResult()
  }catch{}finally{
   $script:updateRequest=$null
   if($null -ne $script:updateCancellation){$script:updateCancellation.Dispose();$script:updateCancellation=$null}
  }
  if($null -eq $result -or -not $result.Success){
   $updateWall=[DateTimeOffset]::UtcNow
   $updateTick=[Diagnostics.Stopwatch]::GetTimestamp()
   Set-UpdateRetryResult $script:updateRetry $false $result $updateTick $updateWall
   return
  }
  try{
   $parser=[PowerShell]::Create();$script:updateParser=$parser
   $body={param([string]$module,[string]$json,[string]$version)
    $ErrorActionPreference='Stop'
    . $module
    if(-not (Test-ReleasePayload $json)){throw 'Invalid release metadata.'}
    [PSCustomObject]@{Update=(Find-PlatformUpdate $json $version 'windows')}
   }
   [void]$parser.AddScript($body.ToString()).AddArgument($script:releaseUpdatesPath).AddArgument($result.Json).AddArgument($script:currentVersion)
   $script:updateTransportResult=$result;$script:updateParserRequest=$parser.BeginInvoke()
  }catch{
   if($null -ne $script:updateParser){try{$script:updateParser.Dispose()}catch{};$script:updateParser=$null}
   $script:updateParserRequest=$null;$script:updateTransportResult=$null
   $updateWall=[DateTimeOffset]::UtcNow
   $updateTick=[Diagnostics.Stopwatch]::GetTimestamp()
   Set-UpdateRetryResult $script:updateRetry $false $result $updateTick $updateWall
  }
  return
 }
 if(-not (Test-UpdateRetryDue $script:updateRetry ([Diagnostics.Stopwatch]::GetTimestamp()))){return}
 try{
  $script:updateCancellation=[Threading.CancellationTokenSource]::new()
  $script:updateRequest=Start-UpdateTransport $script:updateCancellation.Token
 }catch{
  $script:updateRequest=$null
  if($null -ne $script:updateCancellation){$script:updateCancellation.Dispose();$script:updateCancellation=$null}
  $updateWall=[DateTimeOffset]::UtcNow
  $updateTick=[Diagnostics.Stopwatch]::GetTimestamp()
  Set-UpdateRetryResult $script:updateRetry $false $null $updateTick $updateWall
 }
}
function Stop-UpdateCheck {
 if($null -ne $script:updateCancellation){try{$script:updateCancellation.CancelAfter(1)}catch{}}
 if($null -ne $script:updateParser){
  try{
   if($null -ne $script:updateParserRequest -and $script:updateParserRequest.IsCompleted){$script:updateParser.Dispose()}
   else{[void]$script:updateParser.BeginStop($null,$null)}
  }catch{}
 }
}

function Show-SettingsView([bool]$keyboardNavigation = $false,[bool]$fromJournal = $false,[bool]$fromAbout = $false) {
 if($script:isCompact){Set-CompactMode $false}
 $expandedView.Visibility="Collapsed"
 $compactView.Visibility="Collapsed"
 $journalView.Visibility="Collapsed"
 $aboutView.Visibility="Collapsed"
 $settingsView.Visibility="Visible"
 $script:showingSettings=$true; $script:showingAbout=$false; $script:showingJournal=$false
 Update-SourceSettings
 Update-JournalSettings
 Update-ClaudeRetentionSettings
 Update-LoopSettings
 if($keyboardNavigation){if($fromJournal){$journalOpenButton.Focus()|Out-Null}elseif($fromAbout){$aboutSettingsButton.Focus()|Out-Null}else{$settingsBackButton.Focus()|Out-Null}}else{[Windows.Input.Keyboard]::ClearFocus()|Out-Null}
}

function Get-FeedbackUri {
 $subject=if($script:resolvedLanguage -eq 'en'){'AI Task Monitor feedback or suggestion'}else{'Отзыв или предложение об AI Task Monitor'}
 return 'mailto:truea.k.a.ru@gmail.com?subject='+[Uri]::EscapeDataString($subject)
}

function Open-FeedbackDraft {
 if($PreviewAboutUiTest){$script:previewFeedbackClicks++;return}
 try{
  $info=New-Object Diagnostics.ProcessStartInfo
  $info.FileName=Get-FeedbackUri; $info.UseShellExecute=$true
  [void][Diagnostics.Process]::Start($info)
  $feedbackError.Visibility="Collapsed"
 }catch{$feedbackError.Tag='Не удалось открыть почтовое приложение. Напишите на truea.k.a.ru@gmail.com.';$feedbackError.Text=Tr ([string]$feedbackError.Tag);$feedbackError.Visibility="Visible"}
}

function Copy-FeedbackEmail {
 try{
  $address=[Windows.Documents.TextRange]::new($feedbackEmailLink.ContentStart,$feedbackEmailLink.ContentEnd).Text.Trim()
  if(-not $address){throw 'The feedback address is unavailable.'}
  if($PreviewAboutUiTest -and $script:previewClipboardFailure){throw 'Simulated clipboard failure.'}
  if($PreviewAboutUiTest -and -not $PreviewClipboardUiTest){$script:previewClipboardText=$address}
  else{
   [Windows.Clipboard]::SetText($address)
   if($PreviewAboutUiTest){$script:previewClipboardText=[Windows.Clipboard]::GetText()}
  }
  $feedbackError.Visibility='Collapsed'
 }catch{
  $feedbackError.Tag='Не удалось скопировать адрес. Выделите его и скопируйте вручную.'
  $feedbackError.Text=Tr ([string]$feedbackError.Tag);$feedbackError.Visibility='Visible'
 }
}

function Show-TasksView([bool]$keyboardNavigation = $false) {
 $settingsView.Visibility="Collapsed"
 $aboutView.Visibility="Collapsed"
 $journalView.Visibility="Collapsed"
 $compactView.Visibility="Collapsed"
 $expandedView.Visibility="Visible"
 $script:showingSettings=$false; $script:showingAbout=$false; $script:showingJournal=$false
 if($keyboardNavigation){$settingsFooterButton.Focus()|Out-Null}else{[Windows.Input.Keyboard]::ClearFocus()|Out-Null}
}

function Show-AboutView([bool]$keyboardNavigation = $false) {
 if($script:isCompact){Set-CompactMode $false}
 $expandedView.Visibility="Collapsed"; $compactView.Visibility="Collapsed"
 $settingsView.Visibility="Collapsed"; $journalView.Visibility="Collapsed"; $aboutView.Visibility="Visible"
 $script:showingSettings=$false; $script:showingAbout=$true; $script:showingJournal=$false
 $aboutScroll.ScrollToTop()
 if($keyboardNavigation){$aboutBackButton.Focus()|Out-Null}else{[Windows.Input.Keyboard]::ClearFocus()|Out-Null}
}

function New-JournalComboItem([string]$label,$tag) {
 $item=New-Object Windows.Controls.ComboBoxItem
 $item.Content=$label; $item.Tag=$tag
 [Windows.Automation.AutomationProperties]::SetName($item,$label)
 $item.Add_SizeChanged({param($sender,$eventArgs)
  $probe=New-Object Windows.Controls.TextBlock
  $probe.Text=[string]$sender.Content; $probe.FontFamily=$sender.FontFamily; $probe.FontSize=$sender.FontSize; $probe.FontWeight=$sender.FontWeight
  $probe.Measure([Windows.Size]::new([double]::PositiveInfinity,[double]::PositiveInfinity))
  $sender.ToolTip=$(if($sender.ActualWidth -gt 0 -and $probe.DesiredSize.Width -gt [Math]::Max(0,$sender.ActualWidth-20)){[string]$sender.Content}else{$null})
 })
 return $item
}

function Update-JournalComboHint($combo) {
 if($null -eq $combo.SelectedItem -or $combo.ActualWidth -le 0){$combo.ToolTip=$null;return}
 $value=[string]$combo.SelectedItem.Content
 $probe=New-Object Windows.Controls.TextBlock
 $probe.Text=$value; $probe.FontFamily=$combo.FontFamily; $probe.FontSize=$combo.FontSize; $probe.FontWeight=$combo.FontWeight
 $probe.Measure([Windows.Size]::new([double]::PositiveInfinity,[double]::PositiveInfinity))
 $combo.ToolTip=$(if($probe.DesiredSize.Width -gt [Math]::Max(0,$combo.ActualWidth-38)){$value}else{$null})
}

function Update-JournalSettings {
 $script:updatingJournalControls=$true
 try{
  if($journalDaysCombo.Items.Count -eq 0){
   foreach($day in 1..7){$unit=if($script:resolvedLanguage -eq 'en'){if($day -eq 1){'day'}else{'days'}}elseif($day -eq 1){"день"}elseif($day -le 4){"дня"}else{"дней"};[void]$journalDaysCombo.Items.Add((New-JournalComboItem "$day $unit" $day))}
   foreach($size in 1..10){$unit=if($script:resolvedLanguage -eq 'en'){'MB'}else{'МБ'};[void]$journalSizeCombo.Items.Add((New-JournalComboItem "$size $unit" $size))}
  }
  $ready=$null -ne $script:diagnosticRuntime
  $journalDaysCombo.IsEnabled=$ready; $journalSizeCombo.IsEnabled=$ready; $journalOpenButton.IsEnabled=$ready; $journalClearButton.IsEnabled=$script:diagnosticModulesAvailable -and $journalClearConfirmation.Visibility -ne "Visible"
  if($ready){
   foreach($item in $journalDaysCombo.Items){if([int]$item.Tag -eq [int]$script:diagnosticRuntime.Settings.RetentionDays){$journalDaysCombo.SelectedItem=$item;break}}
   foreach($item in $journalSizeCombo.Items){if([int]$item.Tag -eq [int]$script:diagnosticRuntime.Settings.MaximumMB){$journalSizeCombo.SelectedItem=$item;break}}
  }
  $error=if($script:journalUiError){$script:journalUiError}elseif($script:diagnosticError){$script:diagnosticError}elseif(-not $ready){"Журнал недоступен"}else{""}
  $journalSettingsError.Text=Tr $error
  $journalSettingsError.Visibility=$(if($error){"Visible"}else{"Collapsed"})
 }finally{$script:updatingJournalControls=$false}
 Update-JournalComboHint $journalDaysCombo
 Update-JournalComboHint $journalSizeCombo
}

function Update-ClaudeRetentionSettings {
 $script:updatingClaudeRetentionControls=$true
 try{
  if($claudeRetentionDaysCombo.Items.Count -eq 0){
   foreach($day in 1..30){
    $last=$day%10;$lastTwo=$day%100
    $unit=if($script:resolvedLanguage -eq 'en'){if($day -eq 1){'day'}else{'days'}}elseif($lastTwo -ge 11 -and $lastTwo -le 14){'дней'}elseif($last -eq 1){'день'}elseif($last -ge 2 -and $last -le 4){'дня'}else{'дней'}
    [void]$claudeRetentionDaysCombo.Items.Add((New-JournalComboItem "$day $unit" $day))
   }
   foreach($size in 1..100){$unit=if($script:resolvedLanguage -eq 'en'){'MB'}else{'МБ'};[void]$claudeRetentionSizeCombo.Items.Add((New-JournalComboItem "$size $unit" $size))}
  }
  $policy=Load-ClaudeRetentionSettings
  $ready=$script:claudeRetentionAvailable -and $policy.Valid
  $claudeRetentionDaysCombo.IsEnabled=$ready;$claudeRetentionSizeCombo.IsEnabled=$ready
  if($ready){
   foreach($item in $claudeRetentionDaysCombo.Items){if([int]$item.Tag -eq $policy.Days){$claudeRetentionDaysCombo.SelectedItem=$item;break}}
   foreach($item in $claudeRetentionSizeCombo.Items){if([int]$item.Tag -eq $policy.MaximumMB){$claudeRetentionSizeCombo.SelectedItem=$item;break}}
  }
  $error=if($script:claudeRetentionUiError){$script:claudeRetentionUiError}elseif(-not $policy.Valid){'Настройки хранения Claude Code повреждены'}elseif(-not $script:claudeRetentionAvailable){'Очистка Claude Code недоступна'}elseif([AITaskMonitor.Claude.Retention]::Status -eq 'error'){'Не удалось очистить данные Claude Code'}else{''}
  $claudeRetentionError.Text=Tr $error;$claudeRetentionError.Visibility=$(if($error){'Visible'}else{'Collapsed'})
 }finally{$script:updatingClaudeRetentionControls=$false}
 Update-JournalComboHint $claudeRetentionDaysCombo
 Update-JournalComboHint $claudeRetentionSizeCombo
}

function Schedule-ClaudeRetention([bool]$force=$false) {
 if($PreviewActiveTasks -ge 0 -or $SnapshotFile -or -not $script:claudeRetentionAvailable){return}
 $policy=Load-ClaudeRetentionSettings
 if(-not $policy.Valid){
  if(-not $script:retentionPolicyInvalidated){[AITaskMonitor.Claude.Retention]::Invalidate();$script:retentionPolicyInvalidated=$true}
  return
 }
 $script:retentionPolicyInvalidated=$false
 if(-not $force -and [DateTime]::UtcNow -lt $script:nextClaudeRetention){return}
 try{
  [AITaskMonitor.Claude.Retention]::Schedule($dataDirectory,(Join-Path $env:USERPROFILE '.claude'),[int]$policy.Days,([long]$policy.MaximumMB*1000000))
  $script:nextClaudeRetention=[DateTime]::UtcNow.AddSeconds($(if($force -or [AITaskMonitor.Claude.Retention]::Status -in @('busy','cancelled')){10}else{300}))
 }catch{$script:claudeRetentionUiError='Не удалось очистить данные Claude Code';$script:nextClaudeRetention=[DateTime]::UtcNow.AddMinutes(1)}
}

function Save-ClaudeRetentionControls([string]$name,$combo) {
 if($script:updatingClaudeRetentionControls -or $null -eq $combo.SelectedItem){return}
 if(Save-ClaudeRetentionPreference $name ([int]$combo.SelectedItem.Tag)){
  $script:claudeRetentionUiError='';Schedule-ClaudeRetention $true
 }else{$script:claudeRetentionUiError='Не удалось сохранить настройки хранения Claude Code'}
 Update-ClaudeRetentionSettings
}

function Update-LoopSettings {
 $script:updatingLoopControls=$true
 try{
  if($loopThresholdCombo.Items.Count -eq 0){
   foreach($count in 3..10){[void]$loopThresholdCombo.Items.Add((New-JournalComboItem ([string]$count) $count))}
   foreach($minutes in 1..30){$unit=if($script:resolvedLanguage -eq 'en'){'min'}else{'мин'};[void]$loopWindowCombo.Items.Add((New-JournalComboItem "$minutes $unit" $minutes))}
  }
  $ready=$null -ne $script:diagnosticRuntime
  $loopThresholdCombo.IsEnabled=$ready; $loopWindowCombo.IsEnabled=$ready
  if($ready){
   foreach($item in $loopThresholdCombo.Items){if([int]$item.Tag -eq [int]$script:diagnosticRuntime.Settings.LoopThreshold){$loopThresholdCombo.SelectedItem=$item;break}}
   foreach($item in $loopWindowCombo.Items){if([int]$item.Tag -eq [int]$script:diagnosticRuntime.Settings.LoopWindowMinutes){$loopWindowCombo.SelectedItem=$item;break}}
  }
  $error=if($script:loopUiError){$script:loopUiError}elseif(-not $ready){"Настройка недоступна"}elseif($script:claudeLoopError){$script:claudeLoopError}else{""}
  $loopSettingsError.Text=Tr $error; $loopSettingsError.Visibility=$(if($error){"Visible"}else{"Collapsed"})
 }finally{$script:updatingLoopControls=$false}
 Update-JournalComboHint $loopThresholdCombo
 Update-JournalComboHint $loopWindowCombo
}

function Save-LoopControls {
 if($script:updatingLoopControls -or $null -eq $script:diagnosticRuntime -or $null -eq $loopThresholdCombo.SelectedItem -or $null -eq $loopWindowCombo.SelectedItem){return}
 try{
  Save-DiagnosticSettings -Directory $script:diagnosticDirectory -LoopThreshold ([int]$loopThresholdCombo.SelectedItem.Tag) -LoopWindowMinutes ([int]$loopWindowCombo.SelectedItem.Tag)
  $script:diagnosticRuntime.Settings=Get-DiagnosticSettings -Directory $script:diagnosticDirectory
  if($script:sourceWorkerActive -and -not (Send-SourceCommand 'diagnostic-settings' '' 'reload')){throw 'Diagnostic settings command unavailable.'}
  $script:loopUiError=""; $script:fingerprint=""
 }catch{$script:loopUiError="Не удалось сохранить настройки предупреждения"}
 Update-LoopSettings
}

function Reveal-JournalSettings {
 $window.UpdateLayout()
 $point=$journalSettingsSection.TranslatePoint([Windows.Point]::new(0,0),$settingsScroll)
 $target=[Math]::Max(0,$settingsScroll.VerticalOffset+$point.Y-40)
 $settingsScroll.ScrollToVerticalOffset($target)
 $window.Dispatcher.Invoke([Action]{},[Windows.Threading.DispatcherPriority]::ApplicationIdle)
 $window.UpdateLayout()
}

function Save-JournalControls {
 if($script:updatingJournalControls -or $null -eq $script:diagnosticRuntime -or $null -eq $journalDaysCombo.SelectedItem -or $null -eq $journalSizeCombo.SelectedItem){return}
 $days=[int]$journalDaysCombo.SelectedItem.Tag; $size=[int]$journalSizeCombo.SelectedItem.Tag
 try{
  Save-DiagnosticSettings -Directory $script:diagnosticDirectory -RetentionDays $days -MaximumMB $size
  $script:diagnosticRuntime.Settings=Get-DiagnosticSettings -Directory $script:diagnosticDirectory
  $script:journalUiError=""
 }catch{$script:journalUiError="Не удалось сохранить настройки журнала";Update-JournalSettings;return}
 try{
  if($script:sourceWorkerActive){
   if(-not (Send-SourceCommand 'diagnostic-settings' '' 'cleanup')){throw 'Diagnostic settings command unavailable.'}
  }else{
   $now=[DateTimeOffset]::UtcNow; $limit=[long]$size*1000000
   Remove-ExpiredDiagnosticEvents -Directory $script:diagnosticDirectory -Now $now -RetentionDays $days -MaximumBytes $limit
   $events=@(Read-DiagnosticEvents -Directory $script:diagnosticDirectory -Now $now -RetentionDays $days -MaximumBytes $limit)
   Set-DiagnosticNextCleanup $script:diagnosticRuntime $events
  }
  $script:journalFingerprint=""
 }catch{$script:journalUiError="Не удалось применить очистку журнала"}
 Update-JournalSettings
}

function Get-JournalTaskOptions($references) {
 $targetKeys=@{}
 foreach($reference in $references){$targetKeys[[string]$reference.Key]=[string]$reference.Provider}
 $known=@{}
 foreach($task in $script:lastAllTasks){
  $provider=[string](Prop $task "Provider" "");$id=[string](Prop $task "Id" "")
  if($provider -eq "claude" -and $id.StartsWith("claude:")){$id=$id.Substring(7)}
  if($provider -notin @("codex","claude") -or $id -notmatch '^[A-Za-z0-9_-]{1,128}$'){continue}
  $key=Get-DiagnosticTaskKey -Provider $provider -TaskId $id -Key $script:diagnosticRuntime.Key
  if($targetKeys.ContainsKey($key)){$known[$key]=[regex]::Replace(([string](Prop $task "Title" "")).Trim(),'\s+',' ')}
 }
 if(Test-Path -LiteralPath $sessionIndex){
  try{
   foreach($line in Get-Content -LiteralPath $sessionIndex -Encoding UTF8 -Tail 100){
    try{
     $session=$line|ConvertFrom-Json;$id=[string](Prop $session "id" "")
     if($id -notmatch '^[A-Za-z0-9_-]{1,128}$'){continue}
     $key=Get-DiagnosticTaskKey -Provider "codex" -TaskId $id -Key $script:diagnosticRuntime.Key
     if($targetKeys.ContainsKey($key) -and -not $known.ContainsKey($key)){$known[$key]=[regex]::Replace(([string](Prop $session "thread_name" "")).Trim(),'\s+',' ')}
    }catch{}
   }
  }catch{}
 }
 $labels=@{};$options=New-Object 'Collections.Generic.List[object]'
 foreach($reference in $references){
  $key=[string]$reference.Key
  $provider=[string]$reference.Provider
  $hasKnown=$known.ContainsKey($key) -and $known[$key]
  $label=if($hasKnown){[string]$known[$key]}elseif($provider -eq "claude"){Tr "Задача Claude Code"}else{Tr "Задача Codex"}
  if($provider -eq "claude" -and $label -ceq "Задача Claude Code"){$label=Tr $label}
  if($provider -eq "codex" -and $hasKnown){$label="$label (Codex)"}
  if($labels.ContainsKey($label)){$labels[$label]++;$label="$label $($labels[$label])"}else{$labels[$label]=1}
  $options.Add([PSCustomObject]@{Key=$key;Label=$label})
 }
 return $options.ToArray()
}

function Render-Journal {
 if(-not $script:showingJournal){return}
 if($null -eq $script:diagnosticRuntime){$journalEventsList.ItemsSource=$null;$journalEmptyText.Text=Tr "Журнал недоступен";$journalEmptyText.Visibility="Visible";return}
 try{
  $filter=if($null -ne $journalTaskFilter.SelectedItem){[string]$journalTaskFilter.SelectedItem.Tag}else{""}
  $path=Join-Path $script:diagnosticDirectory "diagnostic-events-v1.jsonl"
  $fileVersion=if(Test-Path -LiteralPath $path){$file=Get-Item -LiteralPath $path;[string]$file.Length+":"+[string]$file.LastWriteTimeUtc.Ticks}else{"none"}
  $titles=(($script:lastAllTasks|ForEach-Object{"$($_.Provider):$($_.Id):$($_.Title)"}) -join "|")
  $fingerprint=$fileVersion+"|"+$filter+"|"+$titles
  if($fingerprint -eq $script:journalFingerprint){return}
  $settings=$script:diagnosticRuntime.Settings
  $events=@(Read-DiagnosticEvents -Directory $script:diagnosticDirectory -Now ([DateTimeOffset]::UtcNow) -RetentionDays $settings.RetentionDays -MaximumBytes ([long]$settings.MaximumMB*1000000))
  # Storage returns chronological records; the journal displays the newest first.
  [Array]::Reverse($events)
  $references=@([AITaskMonitor.Diagnostics.Policy]::DistinctTasks($events))
  $options=@(Get-JournalTaskOptions $references)
  $script:updatingJournalControls=$true
  try{
   $journalTaskFilter.Items.Clear()
   [void]$journalTaskFilter.Items.Add((New-JournalComboItem (Tr "Все задачи") ""))
   $selected=0
   foreach($option in $options){[void]$journalTaskFilter.Items.Add((New-JournalComboItem $option.Label $option.Key));if($option.Key -eq $filter){$selected=$journalTaskFilter.Items.Count-1}}
   $journalTaskFilter.SelectedIndex=$selected
  }finally{$script:updatingJournalControls=$false}
  $filter=if($null -ne $journalTaskFilter.SelectedItem){[string]$journalTaskFilter.SelectedItem.Tag}else{""}
  $labels=@{
   task_observed="Задача обнаружена";task_started="Работа началась";task_completed="Работа завершена";task_interrupted="Работа прервана";task_unconfirmed="Статус не подтверждён"
   source_unavailable="Источник недоступен";source_recovered="Источник восстановлен";tool_started="Действие началось";tool_finished="Действие завершено";tool_failed="Ошибка действия"
  }
  foreach($key in @($labels.Keys)){$labels[$key]=Tr $labels[$key]}
  $rows=@([AITaskMonitor.Diagnostics.Policy]::MakeRows($events,$filter,$labels))
  $journalEventsList.ItemsSource=$rows
  $journalEmptyText.Text=Tr $(if($filter){"Нет событий для этой задачи"}else{"Пока нет событий"})
  $journalEmptyText.Visibility=$(if($rows.Count -eq 0){"Visible"}else{"Collapsed"})
  $script:journalFingerprint=$fileVersion+"|"+$filter+"|"+$titles
  Update-JournalComboHint $journalTaskFilter
 }catch{$journalEventsList.ItemsSource=$null;$journalEmptyText.Text=Tr "Не удалось открыть журнал";$journalEmptyText.Visibility="Visible"}
}

function Show-JournalView([bool]$keyboardNavigation = $false) {
 if($null -eq $script:diagnosticRuntime){return}
 $expandedView.Visibility="Collapsed";$compactView.Visibility="Collapsed";$settingsView.Visibility="Collapsed";$aboutView.Visibility="Collapsed";$journalView.Visibility="Visible"
 $script:showingSettings=$false;$script:showingAbout=$false;$script:showingJournal=$true;$script:journalFingerprint=""
 Render-Journal
 if($keyboardNavigation){$journalBackButton.Focus()|Out-Null}else{[Windows.Input.Keyboard]::ClearFocus()|Out-Null}
}

function Minimize-ToTaskbar {
 $window.WindowState=[Windows.WindowState]::Minimized
}

function Restore-Window {
 $window.WindowState=[Windows.WindowState]::Normal
 $window.Show()
 $window.Activate()
}

function Invoke-HiddenProviderSetup([string]$configScript,[ValidateSet("Install","Remove")][string]$mode) {
 $powerShell=Join-Path ([Environment]::GetFolderPath([Environment+SpecialFolder]::System)) "WindowsPowerShell\v1.0\powershell.exe"
 $start=New-Object Diagnostics.ProcessStartInfo
 $start.FileName=$powerShell
 $start.Arguments='-NoProfile -ExecutionPolicy Bypass -File "'+$configScript+'" -Mode '+$mode
 $start.WorkingDirectory=Split-Path -Parent $configScript
 $start.UseShellExecute=$false
 $start.CreateNoWindow=$true
 $start.WindowStyle=[Diagnostics.ProcessWindowStyle]::Hidden
 $process=[Diagnostics.Process]::Start($start)
 try{$process.WaitForExit();if($process.ExitCode -ne 0){throw "Configuration failed"}}finally{$process.Dispose()}
}

function Filtered-Tasks($tasks){
 if($script:selectedProvider -eq "all"){return @($tasks)}
 return @($tasks|Where-Object {[string]$_.Provider -eq $script:selectedProvider})
}

function Add-ProviderTab([string]$id,[string]$label,[int]$count){
 $button=New-Object Windows.Controls.Button
 $button.Style=$window.Resources["ProviderTabStyle"]
 $button.Tag=$id
 $surfaceGrid=New-Object Windows.Controls.Grid
 $tabShape=New-Object Windows.Shapes.Path
 $tabShape.IsHitTestVisible=$false
 $surfaceGrid.Children.Add($tabShape)|Out-Null
 $contentBorder=New-Object Windows.Controls.Border
 $contentBorder.Padding=New-Object Windows.Thickness(13,0,13,0)
 $content=New-Object Windows.Controls.Grid
 $content.HorizontalAlignment="Center"
 $labelColumn=New-Object Windows.Controls.ColumnDefinition;$labelColumn.Width=[Windows.GridLength]::Auto
 $countColumn=New-Object Windows.Controls.ColumnDefinition;$countColumn.Width=[Windows.GridLength]::Auto
 $content.ColumnDefinitions.Add($labelColumn);$content.ColumnDefinitions.Add($countColumn)
 $selected=$script:selectedProvider -eq $id
 $tabForeground=Brush $script:palette.Primary
 $button.Foreground=$tabForeground
 $labelText=Text $label 13 $script:palette.Secondary "SemiBold"
 $labelText.Foreground=$tabForeground;$labelText.VerticalAlignment="Center";$labelText.TextWrapping="NoWrap"
 $countText=Text $count.ToString() 11.5 $script:palette.Secondary "SemiBold"
 $countText.Foreground=$tabForeground;$countText.Margin=New-Object Windows.Thickness(3,-5,0,0);$countText.VerticalAlignment="Center"
 [Windows.Controls.Grid]::SetColumn($countText,1);$content.Children.Add($labelText)|Out-Null;$content.Children.Add($countText)|Out-Null
 $contentBorder.Child=$content
 $surfaceGrid.Children.Add($contentBorder)|Out-Null
 $button.Content=$surfaceGrid
 $button.DataContext=$tabShape
 $button.Add_SizeChanged({param($sender,$args) if($sender.ActualWidth -gt 0 -and $sender.ActualHeight -gt 0){$sender.DataContext.Data=Provider-TabGeometry $sender.ActualWidth $sender.ActualHeight $script:providerTabRadius}})
 $button.Add_GotKeyboardFocus({param($sender,$args) $sender.BringIntoView()})
 $button.Add_MouseEnter({param($sender,$args) if($script:selectedProvider -ne [string]$sender.Tag){$sender.DataContext.Fill=Brush $script:palette.Hover}})
 $button.Add_MouseLeave({param($sender,$args) if($script:selectedProvider -ne [string]$sender.Tag){$sender.DataContext.Fill=[Windows.Media.Brushes]::Transparent}})
 [Windows.Automation.AutomationProperties]::SetName($button,$(if($script:resolvedLanguage -eq 'en'){"Show tasks: $label, $count"}else{"Показать задачи: $label, $count"}))
 $tabShape.Fill=$(if($selected){Brush $script:palette.Surface}else{[Windows.Media.Brushes]::Transparent})
 $button.Add_Click({param($sender,$args) $script:selectedProvider=[string]$sender.Tag;$script:fingerprint="";Update-View})
 $providerTabsPanel.Children.Add($button)|Out-Null
}

function Update-ProviderTabSizing {
 if(-not $script:providerTabsEqualWidth -or $providerTabsPanel.Children.Count -ne 3 -or $providerTabsHost.ActualWidth -le 0){return}
 $spacing=4.0
 $usable=[Math]::Max(0,$providerTabsHost.ActualWidth-(2*$script:tabPadding)-($spacing*2))
 $width=$usable/3
 foreach($button in $providerTabsPanel.Children){$button.Width=$width}
}

function Render-ProviderTabs($tasks){
 $providers=@($tasks|ForEach-Object{[string]$_.Provider}|Where-Object{$_}|Sort-Object -Unique)
 $script:showProviderLabels=$providers.Count -ge 2
 $script:providerTabsEqualWidth=$providers.Count -eq 2
 if($providers.Count -lt 2){$providerTabsHost.Visibility="Collapsed";$script:selectedProvider="all";$script:providerTabsFingerprint="";return}
 if($script:selectedProvider -ne "all" -and $script:selectedProvider -notin $providers){$script:selectedProvider="all"}
 $definitions=@(@("codex","Codex"),@("claude","Claude Code"),@("kimi","Kimi Code"),@("deepseek","DeepSeek Harness"),@("hermes","Hermes Agent"),@("opencode","OpenCode"))
 $tabState=($definitions|ForEach-Object{if($_[0] -in $providers){$id=$_[0];"${id}:$(@($tasks|Where-Object {$_.Provider -eq $id}).Count)"}})-join '|'
 $tabFingerprint="$script:selectedProvider|$script:resolvedLanguage|$($script:palette.Surface)|$($script:palette.Primary)|$($script:palette.Hover)|$tabState"
 $providerTabsHost.Visibility="Visible"
 $oldOffset=$providerTabsScroll.HorizontalOffset
 if($script:providerTabsFingerprint -eq $tabFingerprint -and $providerTabsPanel.Children.Count -gt 0){return}
 $selectionChanged=$script:providerLastSelected -ne $script:selectedProvider
 $oldFocused=@($providerTabsPanel.Children|Where-Object {$_.IsKeyboardFocusWithin}|Select-Object -First 1)
 $focusedId=if($oldFocused.Count){[string]$oldFocused[0].Tag}else{""}
 $providerTabsPanel.Children.Clear()
 $script:providerTabsFingerprint=$tabFingerprint
 $script:providerLastSelected=$script:selectedProvider
 Add-ProviderTab "all" (Tr "Все") @($tasks).Count
 foreach($definition in $definitions){$id=$definition[0];if($id -in $providers){Add-ProviderTab $id $definition[1] @($tasks|Where-Object {$_.Provider -eq $id}).Count}}
 if($providerTabsPanel.Children.Count -gt 0){$providerTabsPanel.Children[$providerTabsPanel.Children.Count-1].Margin=New-Object Windows.Thickness(0)}
 Update-ProviderTabSizing
 $providerTabsHost.UpdateLayout()
 $providerTabsScroll.ScrollToHorizontalOffset($oldOffset)
 if($selectionChanged){$selectedTab=@($providerTabsPanel.Children|Where-Object {[string]$_.Tag -eq $script:selectedProvider}|Select-Object -First 1);if($selectedTab.Count){$selectedTab[0].BringIntoView()}}
 if($focusedId){$replacement=@($providerTabsPanel.Children|Where-Object {[string]$_.Tag -eq $focusedId}|Select-Object -First 1);if($replacement.Count){$replacement[0].Focus()|Out-Null}}
 Update-SquircleGeometry
}

$providerTabsHost.Add_SizeChanged({Update-ProviderTabSizing;Update-SquircleGeometry})

function Preview-Text([string]$russian,[string]$english) {
 if($script:resolvedLanguage -eq 'en'){return $english}
 return $russian
}

function Loop-VisualFingerprint($loop) {
 if($null -eq $loop){return ''}
 return ([string](Prop $loop 'Threshold' '')+':'+[string](Prop $loop 'WindowMinutes' '')+':'+[string](Prop $loop 'WarningId' ''))
}

function Related-AgentFingerprint($task) {
 $parts=New-Object 'Collections.Generic.List[string]'
 foreach($agent in @(Prop $task 'RelatedAgents' @())){
  $agentLoop=Get-LoopWarning $agent;$agentLoopState=Loop-VisualFingerprint $agentLoop
  foreach($value in @([string](Prop $agent 'Id' ''),[string](Prop $agent 'AgentNickname' ''),[string](Prop $agent 'Status' ''),
                     [string](Prop $agent 'Activity' ''),[string](Prop $agent 'AgentLastActivity' ''),[string][bool](Prop $agent 'Active' $false),[string][bool](Prop $agent 'Paused' $false),[string][bool](Prop $agent 'ActivityObserved' $false),[string][bool](Prop $agent 'ActivityIsLast' $false),$agentLoopState)){
   $parts.Add(([string]$value).Length.ToString()+':'+[string]$value)
  }
 }
 return ($parts -join '')
}

function New-SourceWarningRow([string]$message,[Windows.Thickness]$margin) {
 $row=New-Object Windows.Controls.Grid;$row.Margin=$margin
 $iconColumn=New-Object Windows.Controls.ColumnDefinition;$iconColumn.Width=New-Object Windows.GridLength(22);$row.ColumnDefinitions.Add($iconColumn)
 $messageColumn=New-Object Windows.Controls.ColumnDefinition;$messageColumn.Width=New-Object Windows.GridLength(1,'Star');$row.ColumnDefinitions.Add($messageColumn)
 $icon=New-LoopWarningIcon 'expanded-source-icon';$icon.VerticalAlignment='Top';$row.Children.Add($icon)|Out-Null
 $label=Text $message 14 $script:palette.Secondary
 [Windows.Automation.AutomationProperties]::SetAutomationId($label,'expanded-source-warning')
 [Windows.Controls.Grid]::SetColumn($label,1);$row.Children.Add($label)|Out-Null
 return $row
}

function Render-CurrentTasks($tasks,$allTasks) {
 $focusKey='';$focused=[Windows.Input.Keyboard]::FocusedElement
 if($focused -is [Windows.Controls.Button] -and $focused.IsKeyboardFocused -and $null -ne $focused.Tag -and
    $null -ne $focused.Tag.PSObject.Properties['Mode'] -and $null -ne $focused.Tag.PSObject.Properties['Id']){
  $focusKey=[string]$focused.Tag.Mode+'|'+[string]$focused.Tag.Id
 }
 $previousScrolls=[Collections.Hashtable]::new([StringComparer]::Ordinal)
 $viewers=Get-Variable -Scope Script -Name planScrollViewers -ErrorAction SilentlyContinue
 if($null -ne $viewers -and $null -ne $viewers.Value){
  foreach($entry in $viewers.Value.GetEnumerator()){
   $view=$entry.Value;$state=$view.Tag
   if($null -eq $state -or $null -eq $state.PSObject.Properties['StartKey']){continue}
   $offset=if([bool]$state.Loaded -and -not [bool]$state.Pending){[double]$view.VerticalOffset}else{[double]$state.Offset}
   $previousScrolls[[string]$entry.Key]=[PSCustomObject]@{StartKey=[string]$state.StartKey;Provider=[string]$state.Provider;SourcePath=[string]$state.SourcePath;SourceIdentity=[string]$state.SourceIdentity;ActiveIndex=[int]$state.ActiveIndex;AgentPrefix=[bool](Prop $state 'AgentPrefix' $false);PlanKey=[string]$state.PlanKey;WarningKeys=[string[]]@($state.WarningKeys);FocusWarningKey=[string]$state.FocusWarningKey;WarningIndex=[int]$state.WarningIndex;Expanded=[bool]$state.Expanded;Offset=$offset;BaseOffset=[double]$state.BaseOffset;AutoFocus=[bool]$state.AutoFocus;Pending=[bool]$state.Pending;Restored=[bool]$state.Restored}
  }
 }
 $script:planScrollPositions=$previousScrolls;$script:planScrollViewers=[Collections.Hashtable]::new([StringComparer]::Ordinal)
 $previousRelatedScrolls=[Collections.Hashtable]::new([StringComparer]::Ordinal)
 $relatedViewers=Get-Variable -Scope Script -Name relatedScrollViewers -ErrorAction SilentlyContinue
 if($null -ne $relatedViewers -and $null -ne $relatedViewers.Value){
  foreach($entry in $relatedViewers.Value.GetEnumerator()){
   $view=$entry.Value;$state=$view.Tag
   if($null -eq $state -or $null -eq $state.PSObject.Properties['StartKey']){continue}
   $offset=if([bool]$state.Loaded -and -not [bool]$state.Pending){[double]$view.VerticalOffset}else{[double]$state.Offset}
   $previousRelatedScrolls[[string]$entry.Key]=[PSCustomObject]@{StartKey=[string]$state.StartKey;Provider=[string]$state.Provider;SourcePath=[string]$state.SourcePath;SourceIdentity=[string]$state.SourceIdentity;WarningKeys=[string[]]@($state.WarningKeys);FocusWarningKey=[string]$state.FocusWarningKey;WarningIndex=[int]$state.WarningIndex;Offset=$offset;BaseOffset=[double]$state.BaseOffset;AutoFocus=[bool]$state.AutoFocus;Pending=[bool]$state.Pending;Restored=[bool]$state.Restored}
  }
 }
 $script:relatedScrollPositions=$previousRelatedScrolls;$script:relatedScrollViewers=[Collections.Hashtable]::new([StringComparer]::Ordinal)
 $script:relatedAgentButtons=@{};$tasksPanel.Children.Clear()
 $warningText=Source-WarningText $script:sourceErrors $script:sourcePartialConnections $script:sourcePartialData $script:sourceCodexIncomplete
 if($warningText){$warning=New-SourceWarningRow $warningText ([Windows.Thickness]::new(4,0,0,12));$tasksPanel.Children.Add($warning)|Out-Null}
 foreach($task in @($tasks)){Add-Card $task}
 if(@($tasks).Count -eq 0 -and -not $warningText){$empty=Text (Source-EmptyText $script:sourceCodexIncomplete) 14 $script:palette.Secondary; $empty.Margin=New-Object Windows.Thickness(4,24,0,0); $tasksPanel.Children.Add($empty)|Out-Null}
 Render-CompactTasks $allTasks
 if($focusKey -and $script:relatedAgentButtons.ContainsKey($focusKey)){[void]$script:relatedAgentButtons[$focusKey].Focus()}
}

function Get-SourceSnapshotForView([bool]$workerActive,[bool]$allowSynchronousFallback) {
 if($workerActive){return (Receive-SourceSnapshot)}
 if($allowSynchronousFallback){return (Source-Snapshot)}
 # The existing Update-View error presentation reports the missing source
 # worker without collecting potentially large journals on the UI thread.
 throw 'Source worker unavailable.'
}

function Update-View {
 try {
  if($PreviewCompactLayoutUiTest -and $script:previewCompactSourceFailure){throw 'Synthetic source collection failure.'}
  $previousAllTasks=@($script:lastAllTasks)
  $sourceSnapshot=if($PreviewActiveTasks -ge 0 -and -not $PreviewSourceWorker){
   $previewWarning=if($PreviewSourceWarning){@($(if($PreviewWarningProvider -eq 'codex'){'Codex'}else{'DeepSeek Harness'}))}else{@()}
   $previewIncomplete=($PreviewWarningProvider -eq 'codex' -and $PreviewSourceWarning -eq 'partial-data')
   [PSCustomObject]@{Tasks=@();Unavailable=$previewWarning;PartialConnection=$(if($PreviewSourceWarning -in @('partial-connection','partial-both')){$previewWarning}else{@()});PartialData=$(if(-not $previewIncomplete -and $PreviewSourceWarning -in @('partial-data','partial-both')){$previewWarning}else{@()});CodexIncomplete=$previewIncomplete}
  }else{
   $allowSynchronousFallback=(-not $PreviewSourceWorker -and [bool]$SnapshotFile)
   Get-SourceSnapshotForView $script:sourceWorkerActive $allowSynchronousFallback
  }
  $script:compactWorkerError=$false
  $allTasks=@($sourceSnapshot.Tasks)
  $script:sourceErrors=@($sourceSnapshot.Unavailable)
  $script:sourcePartialConnections=@($sourceSnapshot.PartialConnection)
  $script:sourcePartialData=@($sourceSnapshot.PartialData)
  $script:sourceCodexIncomplete=[bool](Prop $sourceSnapshot 'CodexIncomplete' $false)
  if($PreviewActiveTasks -ge 0 -and -not $PreviewSourceWorker){
   $previewTitles=@((Preview-Text 'Создать индикатор прогресса задач' 'Create a task progress indicator'),(Preview-Text 'Задача Claude Code' 'Claude Code task'),(Preview-Text 'Задача Claude Code' 'Claude Code task'),(Preview-Text 'Задача DeepSeek Harness' 'DeepSeek Harness task'),(Preview-Text 'Задача Hermes Agent' 'Hermes Agent task'),(Preview-Text 'Задача OpenCode' 'OpenCode task'))
   $previewActivities=@((Preview-Text 'Проверяю карточки планов, переключение источников и прокрутку этапов перед публикацией новой версии, светлую тему и поведение длинных описаний' 'Checking plan cards, source filters, scrolling, the light theme and long descriptions before release'),(Preview-Text 'Запускаю визуальную проверку' 'Running visual checks'),(Preview-Text 'Собираю данные для переноса' 'Preparing migration data'),(Preview-Text 'Проверяю план' 'Checking the plan'),(Preview-Text 'Проверяю данные' 'Checking data'),(Preview-Text 'Выполняю действие' 'Performing an action'))
   $previewProgress=@(50,33,$null,$null,$null,$null);$previewKinds=@("exact","exact","none","none","none","none");$previewProviders=@("codex","claude","claude","deepseek","hermes","opencode");$previewProviderNames=@("Codex","Claude Code","Claude Code","DeepSeek Harness","Hermes Agent","OpenCode")
   if($PreviewSourceWarning){
    if($PreviewWarningProvider -eq 'codex'){
     $previewProviders[0]='codex';$previewProviderNames[0]='Codex'
     $previewTitles[0]=Preview-Text 'Задача Codex' 'Codex task'
    }else{
     $previewProviders[0]='deepseek';$previewProviderNames[0]='DeepSeek Harness'
     $previewTitles[0]=Preview-Text 'Задача DeepSeek Harness' 'DeepSeek Harness task'
    }
   }
   if($PreviewManyProviders){
    $previewProviders[2]='kimi';$previewProviderNames[2]='Kimi Code'
    foreach($previewIndex in 2..5){
     $previewTitles[$previewIndex]=if($script:resolvedLanguage -eq 'en'){$previewProviderNames[$previewIndex]+' task'}else{'Задача '+$previewProviderNames[$previewIndex]}
     $previewActivities[$previewIndex]=Preview-Text 'Выполняет действие' 'Running an action'
    }
   }
   $allTasks=@()
   for($i=0;$i -lt $PreviewActiveTasks;$i++){
    $previewSteps=$(if($i -eq 0){
     @(
      [PSCustomObject]@{title=(Preview-Text 'Синхронизировать список задач' 'Synchronize the task list');status="done"},
      [PSCustomObject]@{title=(Preview-Text 'Восстановить карточки планов' 'Restore plan cards');status="done"},
      [PSCustomObject]@{title=(Preview-Text 'Исправить прокрутку этапов' 'Fix step scrolling');status="done"},
      [PSCustomObject]@{title=(Preview-Text 'Применить системный акцент' 'Apply the system accent');status="done"},
      [PSCustomObject]@{title=(Preview-Text 'Проверить скругления и фокус' 'Check corners and focus');status="active"},
      [PSCustomObject]@{title=(Preview-Text 'Снять тёмный и светлый экран' 'Capture dark and light screens');status="pending"},
      [PSCustomObject]@{title=(Preview-Text 'Провести финальную проверку' 'Run final checks');status="pending"},
      [PSCustomObject]@{title=(Preview-Text 'Опубликовать исходники' 'Publish the source');status="pending"}
     )
    }elseif($i -eq 1){
     @(
      [PSCustomObject]@{title=(Preview-Text 'Проверить локальное окружение' 'Check the local environment');status="done"},
      [PSCustomObject]@{title=(Preview-Text 'Подготовить тестовые данные' 'Prepare test data');status="done"},
      [PSCustomObject]@{title=(Preview-Text 'Запустить визуальную проверку' 'Run visual checks');status="active"},
      [PSCustomObject]@{title=(Preview-Text 'Проверить светлую тему' 'Check the light theme');status="pending"},
      [PSCustomObject]@{title=(Preview-Text 'Зафиксировать результат' 'Record the result');status="pending"},
      [PSCustomObject]@{title=(Preview-Text 'Очистить временные данные' 'Clear temporary data');status="pending"}
     )
    }else{@()})
    $previewIsUnconfirmed=$PreviewUnconfirmed -and $i -eq 0
    $previewActivity=if($previewIsUnconfirmed){"Статус не подтверждён"}else{$previewActivities[$i]}
    $previewStatus=if($previewIsUnconfirmed){"Статус не подтверждён"}else{"В работе"}
    $previewValue=$previewProgress[$i];$previewKind=$previewKinds[$i]
    if($i -eq 0 -and $PreviewScenario -ne "default"){
     $previewActivity=Preview-Text 'Проверяю стабильность снимков' 'Checking screenshot stability'
     if($PreviewScenario -eq "unplanned"){$previewSteps=@();$previewValue=$null;$previewKind="none"}
    }
    $previewTime=[DateTime]::Now.AddSeconds(-$i)
    $previewObserved=($previewIsUnconfirmed -and $PreviewSourceWarning -and $PreviewWarningProvider -eq 'codex')
    $allTasks += [PSCustomObject]@{Id="preview-$i";Title=$previewTitles[$i];Activity=$previewActivity;ActivityGenerated=($PreviewManyProviders -and $i -ge 2);ActivityObserved=[bool]$previewObserved;Active=(-not $previewIsUnconfirmed);Paused=$false;Progress=$previewValue;ProgressKind=$previewKind;Provider=$previewProviders[$i];ProviderName=$previewProviderNames[$i];Status=$previewStatus;Updated=$previewTime;Started=$previewTime;StartKey="preview-$i";Steps=$previewSteps;Source="Предпросмотр";PlanConfirmed=(-not ($PreviewPlanUnconfirmed -and $i -eq 0))}
   }
   if($PreviewRootLastActivity){
    $allTasks[0].Activity=''
    $allTasks[0]|Add-Member -MemberType NoteProperty -Name TaskLastActivity -Value (Preview-Text 'Проверка компонентов Figma' 'Checking Figma components') -Force
   }
   if($PreviewRelatedAgents){
    $parent='10000000-0000-0000-0000-000000000001';$first='10000000-0000-0000-0000-000000000002'
    $second='10000000-0000-0000-0000-000000000003';$nested='10000000-0000-0000-0000-000000000004'
    $rootTask=$allTasks[0].PSObject.Copy();$rootTask.Id=$parent
    $rootTask.Title=if($PreviewRelatedAgentsNamedTitle -or $PreviewRelatedAgentsShowcase){Preview-Text 'Проверка загрузки событий' 'Check event loading'}else{Preview-Text 'Проверить корректность отображения длинного названия основной задачи в компактном и полном режиме' 'Check a long parent task title in compact and expanded views'}
    if($PreviewPlanLongSteps){
     $rootTask.Steps=@(
      [PSCustomObject]@{title=(Preview-Text 'Подготовить исходные материалы для проверки работы приложения и сохранения результатов' 'Prepare the source material for checking the application and its saved results');status='done'},
      [PSCustomObject]@{title=(Preview-Text 'Проверить корректность отображения задач и работы помощников при обновлении данных' 'Check task display and helper activity while the data is being updated');status='active'},
      [PSCustomObject]@{title=(Preview-Text 'Сравнить итоговые результаты в светлой и тёмной темах приложения' 'Compare the final results in the light and dark application themes');status='pending'}
     )
     if($PreviewPlanNoActiveStep){$rootTask.Steps[1].status='pending'}
    }
    if($PreviewRelatedAgentsLongActivity){$rootTask.Activity=Preview-Text 'Проверяю обработку событий, загрузку данных, повторные запросы, сохранение результатов, сообщения об ошибках и отображение состояния на разных экранах приложения' 'Checking event handling, data loading, retries, saved results, error messages and status display across the application screens'}
    if($PreviewRelatedAgentsShowcase){
     $rootTask.Activity=Preview-Text 'Проверяю обработку событий' 'Checking event processing'
     $rootTask.Steps=@(
      [PSCustomObject]@{title=(Preview-Text 'Изучить обработку событий' 'Review event processing');status='done'},
      [PSCustomObject]@{title=(Preview-Text 'Проверить загрузку данных' 'Check data loading');status='done'},
      [PSCustomObject]@{title=(Preview-Text 'Проверить обработку ошибок' 'Check error handling');status='active'},
      [PSCustomObject]@{title=(Preview-Text 'Сравнить результаты' 'Compare results');status='pending'}
     )
     $allTasks[1].Title=Preview-Text 'Обновить настройки уведомлений' 'Update notification settings'
     $allTasks[1].Activity=Preview-Text 'Проверяю работу уведомлений' 'Checking notifications'
     $allTasks[1].Steps=@();$allTasks[1].Progress=$null;$allTasks[1].ProgressKind='none'
    }
    if($PreviewSharedScrollUiTest){
     if($PreviewRelatedAgentsShowcase){$rootTask.Steps[2].status='pending'}
     $fixtureTitles=@((Preview-Text 'Проверить загрузку данных' 'Check data loading'),(Preview-Text 'Проверить обработку ошибок' 'Check error handling'),(Preview-Text 'Сверить сохранённые результаты' 'Review saved results'),(Preview-Text 'Проверить итоговый экран' 'Check the final screen'),(Preview-Text 'Завершить проверку' 'Complete the review'))
     foreach($fixtureTitle in @($fixtureTitles|Select-Object -First (8-@($rootTask.Steps).Count))){$rootTask.Steps+=@([PSCustomObject]@{title=$fixtureTitle;status='pending'})}
     $done=@($rootTask.Steps|Where-Object {$_.status -eq 'done'}).Count
     $rootTask.Progress=[int][Math]::Round(100.0*$done/@($rootTask.Steps).Count)
    }
    $previewTasks=@($rootTask)
    $agentIndex=0
    $previewAgentIds=New-Object 'Collections.Generic.List[string]'
    for($previewAgentIndex=0;$previewAgentIndex -lt $PreviewRelatedAgentCount;$previewAgentIndex++){
     $previewAgentIds.Add(('10000000-0000-0000-0000-{0:D12}' -f ($previewAgentIndex+2)))
    }
    foreach($agentId in $previewAgentIds){
     $agent=$rootTask.PSObject.Copy();$agent.Id=$agentId;$agent.Active=$false;$agent.Status='Статус не подтверждён'
     $agent.Activity='Статус не подтверждён';$agent.Progress=$null;$agent.ProgressKind='none';$agent.Steps=@();$agent.PlanConfirmed=$false
     if($null -ne $agent.PSObject.Properties['TaskLastActivity']){$agent.TaskLastActivity=''}
     $previewTextIndex=$agentIndex%3
     $agent|Add-Member -MemberType NoteProperty -Name AgentNickname -Value $(if($agentIndex -lt 3){@('Atlas','Boreal','Cedar')[$previewTextIndex]}else{'Synthetic '+($agentIndex+1)}) -Force
     # Synthetic snapshots represent helpers that were working before a
     # temporarily unavailable source, so their approved count remains visible.
     $agent|Add-Member -MemberType NoteProperty -Name AgentLastKnownActive -Value $true -Force
     $agent|Add-Member -MemberType NoteProperty -Name AgentLastActivity -Value (@((Preview-Text 'Проверка исходных данных' 'Checking source data'),(Preview-Text 'Проверка сохранения результатов' 'Checking saved results'),(Preview-Text 'Сравнение результатов' 'Comparing results'))[$previewTextIndex]) -Force
     if($agentIndex -eq 0){$agent.Activity=Preview-Text 'Проверяю исходные данные' 'Checking source data';$agent.ActivityObserved=$true}
     if($PreviewRelatedAgentsShowcase){
      if($agentIndex -lt 3){$agent.AgentNickname=@('Curie','Averroes','Noether')[$previewTextIndex]}
      $agent.Activity=@((Preview-Text 'Проверка обработки ошибок' 'Checking error handling'),(Preview-Text 'Проверка загрузки данных' 'Checking data loading'),(Preview-Text 'Сравнение результатов проверок' 'Comparing check results'))[$previewTextIndex]
      $agent.Active=$false;$agent.Status='Статус не подтверждён';$agent.ActivityObserved=$true
     }
     if($PreviewSharedScrollUiTest){$agent.AgentNickname=@('Curie','Averroes','Noether','Lovelace','Atlas','Boreal','Cedar','Dirac','Turing','Hopper','Euler','Gauss','Faraday','Ada','Fermi','Nash','Bohr','Sagan','Kovalevskaya','Meitner','Feynman','Godel','Kepler','Galileo')[$agentIndex]}
     if($PreviewRelatedAgentsLongActivity -and $agentIndex -eq 0){
      $agent.AgentNickname='Synthetic-agent-with-a-very-long-name-for-truncation'
      $agent.AgentLastActivity=Preview-Text 'Проверка длинного описания последнего действия помощника и сохранения полного текста в подсказке' 'Checking a long agent action and preserving the complete text in its hint'
     }
     $agentIndex++
     $previewTasks+=@($agent)
    }
    $previewLinks=@{};$previewLinks[$parent]=[PSCustomObject]@{IsRoot=$true}
    foreach($agentId in $previewAgentIds){$previewLinks[$agentId]=[PSCustomObject]@{ParentThreadId=$(if($agentId -ceq $nested){$first}else{$parent})}}
    $previewTitlesById=@{};$previewTitlesById[$parent]=$rootTask.Title
    if($PreviewRelatedAgentsShowcase){$previewTasks+=@($allTasks[1])}
    $allTasks=@(Group-CodexTasks $previewTasks $previewLinks $previewTitlesById)
    $previewParent=@($allTasks|Where-Object {[string]$_.Id -eq $parent})
    if($allTasks.Count -ne $(if($PreviewRelatedAgentsShowcase){2}else{1}) -or $previewParent.Count -ne 1 -or [int](Prop $previewParent[0] 'RelatedAgentCount' 0) -ne $PreviewRelatedAgentCount){throw 'Synthetic grouping preview failed.'}
    if($PreviewRelatedAgentsExpanded -and $PreviewRelatedAgentCount -gt 0 -and $null -eq (Get-Variable -Scope Script -Name previewRelatedExpandedInitialized -ErrorAction SilentlyContinue)){
     $script:relatedAgentsExpanded[$parent]=$true;$script:previewRelatedExpandedInitialized=$true
    }
   }
   if($PreviewCloudTask -and $script:codexCloudModulesAvailable){
    $fixture=[PSCustomObject]@{Id='codex-cloud:synthetic';Title=(Preview-Text 'Тестовая облачная задача' 'Synthetic cloud task');State='pending';Updated=[DateTimeOffset]::UtcNow}
    $allTasks+=@(ConvertTo-CodexCloudMonitorTasks @($fixture) (Tr 'Облако: ') (Tr 'Задача Codex') 'Статус не подтверждён')
   }
   if($PreviewKimiTask -and $script:externalProviderModulesAvailable){
    if(-not ('AITaskMonitor.ExternalProviders.StateStore' -as [type])){
     Add-Type -AssemblyName System.Web.Extensions -ErrorAction Stop
     Add-Type -Path @((Join-Path $PSScriptRoot 'integrations\ProviderEventState.cs'),(Join-Path $PSScriptRoot 'integrations\ProviderEventChannel.cs')) -ReferencedAssemblies System.Web.Extensions -ErrorAction Stop
    }
    $state=[AITaskMonitor.ExternalProviders.StateStore]::new()
    $event=[AITaskMonitor.ExternalProviders.EventParser]::Parse('{"version":1,"provider":"kimi","session":"synthetic","kind":"started"}')
    if($null -eq $event -or -not $state.Apply($event,[DateTimeOffset]::UtcNow)){throw 'Kimi task preview could not be prepared.'}
    $allTasks+=@(Convert-ExternalProviderStates -States @($state.Snapshot([DateTimeOffset]::UtcNow)) -Language $script:resolvedLanguage)
   }
  }
  $selectionBeforeRefresh=$script:compactTaskId
  $ordered=Prioritize-Tasks $allTasks $previousAllTasks $script:compactTaskId
  if($script:sourceWorkerActive -and ($script:compactManualSelectionPending -or $script:compactSelectionRevision -gt $script:sourceSnapshotSelectionRevision) -and $selectionBeforeRefresh -and
     @((Compact-VisibleTasks $allTasks)|Where-Object {[string]$_.Id -ceq $selectionBeforeRefresh}).Count -gt 0){$ordered.SelectedId=$selectionBeforeRefresh}
  if($script:sourceWorkerActive -and $script:sourceSnapshotFresh){$script:compactManualSelectionPending=$false}
  $allTasks=@($ordered.Tasks);$script:compactTaskId=[string]$ordered.SelectedId
  $script:lastAllTasks=$allTasks
  Sync-ClaudeLoopChannel
  if(-not $script:sourceWorkerActive){$diagnosticTasks=if($PreviewActiveTasks -ge 0){$allTasks}else{@($sourceSnapshot.DiagnosticTasks)};Refresh-Diagnostics $diagnosticTasks}
  Render-ProviderTabs $allTasks
  $tasks=@(Filtered-Tasks $allTasks)
  $script:lastTasks=$tasks
  $next=$script:selectedProvider+"|"+$script:compactTaskId+"|"+($script:sourceErrors -join ",")+"|"+($script:sourcePartialConnections -join ",")+"|"+($script:sourcePartialData -join ",")+"|"+$script:sourceCodexIncomplete+"|"+(($allTasks|ForEach-Object{$stepState=(@($_.Steps)|ForEach-Object{"$(Prop $_ 'title' '')=$(Prop $_ 'status' '')"})-join","; $loop=Get-LoopWarning $_;$loopState=Loop-VisualFingerprint $loop; "$($_.Id):$($_.Provider):$($_.Title):$(Prop $_ 'RelatedAgentCount' 0):$(Prop $_ 'RelatedAgentsUnconfirmed' $false):$(Related-AgentFingerprint $_):$($_.Active):$($_.ProgressKind):$(Prop $_ 'ProgressBasis' ''):$($_.Progress):$(Prop $_ 'PlanConfirmed' $true):$(Prop $_ 'RetainedPlanIncomplete' $false):$($_.Status):$($_.Activity):$(Prop $_ 'TaskLastActivity' ''):$(Prop $_ 'ActivityObserved' $false):$(Prop $_ 'ActivityIsLast' $false):$stepState`:$loopState"})-join"|")
  if($next -ne $script:fingerprint){
   $script:fingerprint=$next
   Render-CurrentTasks $tasks $allTasks
  }
  if($script:showingJournal){Render-Journal}
  if($script:showingSettings -and -not $journalDaysCombo.IsDropDownOpen -and -not $journalSizeCombo.IsDropDownOpen){Update-JournalSettings}
  if($script:showingSettings -and -not $claudeRetentionDaysCombo.IsDropDownOpen -and -not $claudeRetentionSizeCombo.IsDropDownOpen){Update-ClaudeRetentionSettings}
  if($script:showingSettings -and -not $loopThresholdCombo.IsDropDownOpen -and -not $loopWindowCombo.IsDropDownOpen){Update-LoopSettings}
 } catch {
  $providerTabsHost.Visibility='Collapsed'
  $tasksPanel.Children.Clear()
  $errorText=New-SourceWarningRow (Tr "Не удалось обновить задачи") ([Windows.Thickness]::new(4,24,0,0))
  $tasksPanel.Children.Add($errorText)|Out-Null
  $script:compactWorkerError=$true;$script:fingerprint=''
  try{Render-CompactTasks $script:lastAllTasks}catch{}
 }
}

$window.Add_MouseLeftButtonDown({if($_.ButtonState -eq [Windows.Input.MouseButtonState]::Pressed){$window.DragMove()}})
$pinButton.Add_Click({$window.Topmost=$true})
$minimizeButton.Add_Click({Set-CompactMode $true})
$expandButton.Add_Click({Set-CompactMode $false})
$taskbarMinimizeButton.Add_Click({Minimize-ToTaskbar})
$compactTaskbarMinimizeButton.Add_Click({Minimize-ToTaskbar})
$settingsTaskbarMinimizeButton.Add_Click({Minimize-ToTaskbar})
$aboutTaskbarMinimizeButton.Add_Click({Minimize-ToTaskbar})
$journalTaskbarMinimizeButton.Add_Click({Minimize-ToTaskbar})
$settingsFooterButton.Add_PreviewMouseLeftButtonDown({$script:navigationByKeyboard=$false;[Windows.Input.Keyboard]::ClearFocus()|Out-Null})
$settingsBackButton.Add_PreviewMouseLeftButtonDown({$script:navigationByKeyboard=$false;[Windows.Input.Keyboard]::ClearFocus()|Out-Null})
$settingsFooterButton.Add_PreviewKeyDown({param($sender,$eventArgs) if($eventArgs.Key -in @([Windows.Input.Key]::Enter,[Windows.Input.Key]::Space)){$script:navigationByKeyboard=$true}})
$settingsBackButton.Add_PreviewKeyDown({param($sender,$eventArgs) if($eventArgs.Key -in @([Windows.Input.Key]::Enter,[Windows.Input.Key]::Space)){$script:navigationByKeyboard=$true}})
$journalOpenButton.Add_PreviewMouseLeftButtonDown({$script:navigationByKeyboard=$false;[Windows.Input.Keyboard]::ClearFocus()|Out-Null})
$journalBackButton.Add_PreviewMouseLeftButtonDown({$script:navigationByKeyboard=$false;[Windows.Input.Keyboard]::ClearFocus()|Out-Null})
$journalOpenButton.Add_PreviewKeyDown({param($sender,$eventArgs) if($eventArgs.Key -in @([Windows.Input.Key]::Enter,[Windows.Input.Key]::Space)){$script:navigationByKeyboard=$true}})
$journalBackButton.Add_PreviewKeyDown({param($sender,$eventArgs) if($eventArgs.Key -in @([Windows.Input.Key]::Enter,[Windows.Input.Key]::Space)){$script:navigationByKeyboard=$true}})
$settingsFooterButton.Add_Click({Show-SettingsView $script:navigationByKeyboard;$script:navigationByKeyboard=$false})
$settingsBackButton.Add_Click({Show-TasksView $script:navigationByKeyboard;$script:navigationByKeyboard=$false})
$aboutSettingsButton.Add_PreviewMouseLeftButtonDown({$script:navigationByKeyboard=$false;[Windows.Input.Keyboard]::ClearFocus()|Out-Null})
$aboutSettingsButton.Add_PreviewKeyDown({param($sender,$eventArgs) if($eventArgs.Key -in @([Windows.Input.Key]::Enter,[Windows.Input.Key]::Space)){$script:navigationByKeyboard=$true}})
$aboutSettingsButton.Add_Click({Show-AboutView $script:navigationByKeyboard;$script:navigationByKeyboard=$false})
$feedbackEmailLink.Add_Click({Open-FeedbackDraft})
$feedbackCopyButton.Add_Click({Copy-FeedbackEmail})
$aboutBackButton.Add_PreviewMouseLeftButtonDown({$script:navigationByKeyboard=$false;[Windows.Input.Keyboard]::ClearFocus()|Out-Null})
$aboutBackButton.Add_PreviewKeyDown({param($sender,$eventArgs) if($eventArgs.Key -in @([Windows.Input.Key]::Enter,[Windows.Input.Key]::Space)){$script:navigationByKeyboard=$true}})
$aboutBackButton.Add_Click({Show-SettingsView $script:navigationByKeyboard $false $true;$script:navigationByKeyboard=$false})
$updateLaterButton.Add_Click({Hide-UpdateForSession})
$updateDownloadButton.Add_Click({Invoke-UpdateDownload})
$updateOverlay.Add_PreviewKeyDown({param($sender,$eventArgs) if($eventArgs.Key -eq [Windows.Input.Key]::Escape){Hide-UpdateForSession;$eventArgs.Handled=$true}})
$updateDialog.Add_SizeChanged({if($updateDialog.ActualWidth -gt 0 -and $updateDialog.ActualHeight -gt 0){$updateDialogShape.Data=Squircle-Geometry $updateDialog.ActualWidth $updateDialog.ActualHeight 16 0.5}})
$journalOpenButton.Add_Click({$journalClearConfirmation.Visibility="Collapsed";Show-JournalView $script:navigationByKeyboard;$script:navigationByKeyboard=$false})
$journalBackButton.Add_Click({Show-SettingsView $script:navigationByKeyboard $true;$script:navigationByKeyboard=$false})
$journalDaysCombo.Add_SelectionChanged({Save-JournalControls})
$journalSizeCombo.Add_SelectionChanged({Save-JournalControls})
$claudeRetentionDaysCombo.Add_SelectionChanged({Save-ClaudeRetentionControls 'claudeRetentionDays' $claudeRetentionDaysCombo})
$claudeRetentionSizeCombo.Add_SelectionChanged({Save-ClaudeRetentionControls 'claudeMaximumMB' $claudeRetentionSizeCombo})
$loopThresholdCombo.Add_SelectionChanged({Save-LoopControls})
$loopWindowCombo.Add_SelectionChanged({Save-LoopControls})
$journalTaskFilter.Add_SelectionChanged({if(-not $script:updatingJournalControls){$script:journalFingerprint="";Render-Journal}})
foreach($combo in @($journalDaysCombo,$journalSizeCombo,$journalTaskFilter,$loopThresholdCombo,$loopWindowCombo,$claudeRetentionDaysCombo,$claudeRetentionSizeCombo)){$combo.Add_SizeChanged({param($sender,$eventArgs) Update-JournalComboHint $sender})}
$journalClearButton.Add_Click({$journalClearConfirmation.Visibility="Visible";Update-JournalSettings;Reveal-JournalSettings})
$journalCancelClearButton.Add_Click({$journalClearConfirmation.Visibility="Collapsed";Update-JournalSettings})
$journalConfirmClearButton.Add_Click({
 try{
  if($script:sourceWorkerActive){
   if(-not (Send-SourceCommand 'diagnostic-clear')){throw 'Diagnostic clear command unavailable.'}
  }else{
   Clear-DiagnosticEvents -Directory $script:diagnosticDirectory
   if($null -ne $script:diagnosticRuntime){$script:diagnosticRuntime.NextCleanup=[DateTimeOffset]::MaxValue}
   else{
    try{$script:diagnosticRuntime=New-DiagnosticRuntime -Directory $script:diagnosticDirectory -Since ([DateTimeOffset]$script:monitorStartedUtc) -Now ([DateTimeOffset]::UtcNow);$script:diagnosticError=""}
    catch{$script:diagnosticError="Журнал очищен, но недоступен"}
   }
  }
  $script:journalUiError="";$script:journalFingerprint=""
 }
 catch{$script:journalUiError="Не удалось очистить журнал"}
 $journalClearConfirmation.Visibility="Collapsed";Update-JournalSettings
})
$systemThemeButton.Add_Click({Apply-Theme "system" $true;Update-View})
$darkThemeButton.Add_Click({Apply-Theme "dark" $true;Update-View})
$lightThemeButton.Add_Click({Apply-Theme "light" $true;Update-View})
$systemLanguageButton.Add_Click({Apply-Language 'system' $true})
$russianLanguageButton.Add_Click({Apply-Language 'ru' $true})
$englishLanguageButton.Add_Click({Apply-Language 'en' $true})
$codexCloudSourceAction.Add_Click({
 if(-not $script:codexCloudModulesAvailable){return}
 $enable=-not $script:codexCloudController.Enabled
 if($enable){
  if(Save-DisplayPreference 'codexCloudEnabled' $true){
   $script:codexCloudPreferenceError=''
   if($script:sourceWorkerActive){
    if(Send-SourceCommand 'cloud' '' 'enabled'){$script:codexCloudController.Enabled=$true;$script:codexCloudController.Scanned=$false;$script:codexCloudController.LastError=''}else{[void](Save-DisplayPreference 'codexCloudEnabled' $false);$script:codexCloudPreferenceError='Не удалось сохранить настройку облака.'}
   }else{Set-CodexCloudControllerEnabled $script:codexCloudController $true}
  }else{$script:codexCloudPreferenceError='Не удалось сохранить настройку облака.'}
 }else{
  $disabled=$true
  if($script:sourceWorkerActive){
   $disabled=Send-SourceCommand 'cloud' '' 'disabled'
   if($disabled){$script:codexCloudController.Enabled=$false;$script:codexCloudController.Scanned=$false;$script:codexCloudController.LastError=''}
  }else{Set-CodexCloudControllerEnabled $script:codexCloudController $false}
  if(-not $disabled){$script:codexCloudPreferenceError='Не удалось сохранить настройку облака.'}
  elseif(Save-DisplayPreference 'codexCloudEnabled' $false){$script:codexCloudPreferenceError=''}
  else{$script:codexCloudPreferenceError='Не удалось сохранить настройку. Облако может включиться после перезапуска.'}
 }
 Update-CodexCloudSourceSettings
 Update-View
})
$claudeSourceAction.Add_Click({
 $mode=[string]$claudeSourceAction.Tag
 $configScript=Join-Path $PSScriptRoot "Configure-ClaudeIntegration.ps1"
 if(-not (Test-Path -LiteralPath $configScript)){$claudeSourceStatus.Text=Tr "Файл настройки не найден";return}
 try{
  Invoke-HiddenProviderSetup $configScript $mode
  if($script:sourceWorkerActive){[void](Send-SourceCommand 'invalidate')}
  Update-SourceSettings
  Update-View
 }catch{$claudeSourceStatus.Text=Tr "Ошибка подключения"}
})
$openCodeSourceAction.Add_Click({
 $mode=[string]$openCodeSourceAction.Tag
 if($mode -notin @('Install','Remove')){return}
 $configScript=Join-Path $PSScriptRoot 'Configure-OpenCodeIntegration.ps1'
 if(-not (Test-Path -LiteralPath $configScript)){$openCodeSourceStatus.Text=Tr 'Файл настройки не найден';return}
 try{
  Invoke-HiddenProviderSetup $configScript $mode
  if($script:sourceWorkerActive){[void](Send-SourceCommand 'invalidate')}
  Update-SourceSettings
  Update-View
 }catch{$openCodeSourceStatus.Text=Tr 'Ошибка подключения';$openCodeSourceAction.ToolTip=Tr 'Не удалось подтвердить установку или совместимость OpenCode'}
})
$kimiSourceAction.Add_Click({
 if(-not $kimiSourceAction.IsEnabled){return}
 try{
  $path=[IO.Path]::GetFullPath((Join-Path $PSScriptRoot 'integrations\kimi-plugin'))
  if(-not [IO.Directory]::Exists($path)){throw 'Plugin folder unavailable.'}
  if($PreviewSources){$script:kimiPreviewCopied=$path}else{[Windows.Clipboard]::SetText($path)}
  $script:kimiCopyError=''
 }catch{$script:kimiCopyError='Не удалось скопировать путь.'}
 Update-KimiSourceSettings
})
$deepSeekProfileCombo.Add_SelectionChanged({
 if(-not $script:updatingDeepSeekControls){
  if($null -ne $script:deepSeekController){$script:deepSeekController.ActionError='';if($script:sourceWorkerActive){[void](Send-SourceCommand 'deepseek-clear')}}
  Update-DeepSeekSourceSettings
 }
})
$deepSeekSourceAction.Add_Click({
 $mode=[string]$deepSeekSourceAction.Tag
 $profile=[string]$deepSeekProfileCombo.SelectedItem
 if($mode -notin @('Install','Remove') -or -not $profile -or $null -eq $script:deepSeekController){return}
 try{
  if($script:sourceWorkerActive){
   $action=if($mode -eq 'Install'){'connect'}else{'disconnect'}
   if(-not (Send-SourceCommand 'deepseek' $profile $action)){throw 'Source command unavailable.'}
   $script:deepSeekController.Request=[PSCustomObject]@{Action=$action}
  }else{Request-DeepSeekProfileConnection $script:deepSeekController $profile ($mode -eq 'Install')}
 }
 catch{$script:deepSeekController.ActionError='operation-failed'}
 Update-DeepSeekSourceSettings
})
$hermesProfileCombo.Add_SelectionChanged({
 if(-not $script:updatingHermesControls){
  $script:hermesCopyError=''
  if($null -ne $script:hermesController){$script:hermesController.ActionError='';if($script:sourceWorkerActive){[void](Send-SourceCommand 'hermes-clear')}}
  Update-HermesSourceSettings
 }
})
foreach($control in @($hermesEnableCommand,$hermesDisableCommand)){
 $copyBinding=[Windows.Input.CommandBinding]::new([Windows.Input.ApplicationCommands]::Copy)
 $copyBinding.Add_CanExecute({
  param($sender,$eventArgs)
  $eventArgs.CanExecute=$sender.IsReadOnly -and -not $sender.Selection.IsEmpty -and [bool]$sender.Selection.Text.TrimEnd([char[]]"`r`n")
  $eventArgs.Handled=$true
 })
 $copyBinding.Add_Executed({
  param($sender,$eventArgs)
  $value=[string]$sender.Selection.Text
  $value=$value.TrimEnd([char[]]"`r`n")
  try{
   if($value){
    if($PreviewSources){$script:hermesPreviewCopiedCommand=$value}else{[Windows.Clipboard]::SetText($value)}
    $script:hermesCopyError=''
   }
  }catch{$script:hermesCopyError='Не удалось скопировать команду.'}
  $eventArgs.Handled=$true
  Update-HermesSourceSettings
 })
 [void]$control.CommandBindings.Add($copyBinding)
}
$hermesSourceAction.Add_Click({
 if(-not $hermesSourceAction.IsEnabled -or $null -eq $script:hermesController){return}
 $selected=[string]$hermesProfileCombo.SelectedItem
 $matches=@($script:hermesController.Profiles | Where-Object {(Test-HermesUiProfile $_) -and [string]$_.Name -ceq $selected -and [string]$_.State -ceq 'absent'})
 if($matches.Count -ne 1){return}
 $profileId=[string]$matches[0].Id
 try{
  if($PreviewSources){$script:hermesPreviewRequest=$profileId}
  elseif($script:sourceWorkerActive){if(-not (Send-SourceCommand 'hermes' $profileId)){throw 'Source command unavailable.'};$script:hermesController.Request=[PSCustomObject]@{Action='prepare'}}
  else{Request-HermesProfilePrepare $script:hermesController $profileId}
 }catch{$script:hermesController.ActionError='operation-failed'}
 Update-HermesSourceSettings
})
$closeButton.Add_Click({$window.Close()})
$compactCloseButton.Add_Click({$window.Close()})
$settingsCloseButton.Add_Click({$window.Close()})
$aboutCloseButton.Add_Click({$window.Close()})
$journalCloseButton.Add_Click({$window.Close()})
$windowFrame.Add_SizeChanged({Update-SquircleGeometry})
$tray=New-Object Windows.Forms.NotifyIcon; $tray.Icon=if($null -ne $script:applicationIcon){$script:applicationIcon}else{[Drawing.SystemIcons]::Application}; $tray.Text="AI task monitor"; $tray.Visible=$true; $tray.Add_DoubleClick({Restore-Window})
$menu=New-Object Windows.Forms.ContextMenuStrip; $script:trayShowMenu=$menu.Items.Add("Развернуть"); $script:trayExitMenu=$menu.Items.Add("Выход"); $script:trayShowMenu.Add_Click({Restore-Window;Set-CompactMode $false}); $script:trayExitMenu.Add_Click({$window.Close()}); $tray.ContextMenuStrip=$menu
$timer=New-Object Windows.Threading.DispatcherTimer; $timer.Interval=[TimeSpan]::FromSeconds(2); $timer.Add_Tick({if($script:sourceWorkerActive){[void]$script:sourceMailbox.RequestRefresh($script:compactSelectionRevision)};Refresh-SystemTheme;Refresh-ActivityMotion;Update-View;if(-not $SnapshotFile -and $PreviewActiveTasks -lt 0){Schedule-ClaudeRetention;Invoke-UpdateCheckTick}}); $timer.Start()
$sourceTimer=New-Object Windows.Threading.DispatcherTimer;$sourceTimer.Interval=[TimeSpan]::FromMilliseconds(150)
$sourceTimer.Add_Tick({if($script:sourceWorkerActive -and ($script:sourceMailbox.HasReady -or $script:sourceHandle.IsCompleted)){Update-View;if($script:sourceHandle.IsCompleted){$sourceTimer.Stop()}}});$sourceTimer.Start()
$window.Add_Closed({
 $timer.Stop();$sourceTimer.Stop();$workerOwned=$script:sourceWorkerActive
 if($workerOwned){Stop-SourceWorker}else{
  $cursorVariable=Get-Variable -Scope Script -Name unindexedCursor -ErrorAction SilentlyContinue;if($null -ne $cursorVariable -and $null -ne $cursorVariable.Value -and $null -ne $cursorVariable.Value.Enumerator){try{$cursorVariable.Value.Enumerator.Dispose()}catch{}}
  if($null -ne $script:externalProviderController){try{Stop-ExternalProviderController $script:externalProviderController}catch{}}
  if($script:kimiModulesAvailable){Stop-KimiMonitorController $script:kimiController}
  if($script:deepSeekModulesAvailable){try{Stop-DeepSeekMonitorController $script:deepSeekController}catch{}}
  if($script:hermesModulesAvailable -and -not $PreviewSources){try{Stop-HermesMonitorController $script:hermesController}catch{}}
  if($script:codexCloudModulesAvailable){Set-CodexCloudControllerEnabled $script:codexCloudController $false}
  foreach($name in @('codexTitleReader','codexRolloutReader','codexRecentEventObserver','codexRootEvidenceReader')){
   $reader=Get-Variable -Scope Script -Name $name -ErrorAction SilentlyContinue
   if($null -ne $reader -and $null -ne $reader.Value){try{$reader.Value.Dispose()}catch{}}
  }
 }
 if($script:claudeRetentionAvailable){[AITaskMonitor.Claude.Retention]::WaitForStop(2000)};Stop-UpdateCheck
 if($null -ne $script:claudeLoopChannel){try{$script:claudeLoopChannel.Dispose()}catch{};$script:claudeLoopChannel=$null}
 $script:claudeLoopStates.Clear();$tray.Visible=$false;$tray.Dispose();if($null -ne $script:applicationIcon){$script:applicationIcon.Dispose()}
})
if($script:codexCloudModulesAvailable -and -not $SnapshotFile -and $PreviewActiveTasks -lt 0 -and (Load-CodexCloudEnabled)){Set-CodexCloudControllerEnabled $script:codexCloudController $true}
$initialTheme=if($ThemeOverride){$ThemeOverride}else{Load-ThemeMode}
Apply-Theme $initialTheme $false
if($script:diagnosticModulesAvailable -and (($PreviewActiveTasks -lt 0 -and -not $SnapshotFile) -or $DiagnosticDirectory)){
 try{$script:diagnosticRuntime=New-DiagnosticRuntime -Directory $script:diagnosticDirectory -Since ([DateTimeOffset]$script:monitorStartedUtc) -Now ([DateTimeOffset]::UtcNow);$script:diagnosticError=""}
 catch{$script:diagnosticError="Журнал недоступен";if($PreviewStartupReadyFile){$script:previewDiagnosticFailure=$_.Exception.ToString()}}
}
$initialLanguage=if($LanguageOverride){$LanguageOverride}elseif($SnapshotFile -or $PreviewActiveTasks -ge 0){'ru'}else{Load-LanguageMode}
Write-PreviewStartupStage 'worker-before'
if(($PreviewActiveTasks -lt 0 -and -not $SnapshotFile) -or $PreviewSourceWorker){
 $script:resolvedLanguage=Resolve-Language $initialLanguage
 try{Start-SourceWorker}catch{$script:sourceWorkerActive=$false;$script:sourceWorkerError=$true}
}
Write-PreviewStartupStage 'worker-after'
Apply-Language $initialLanguage $false
Schedule-ClaudeRetention
if($PreviewStartupReadyFile){
 Write-PreviewStartupStage 'ready-before'
 $probe=[IO.File]::Open($probePath,[IO.FileMode]::CreateNew,[IO.FileAccess]::Write,[IO.FileShare]::Read)
 try{$probe.WriteByte(1)}finally{$probe.Dispose()}
 Write-PreviewStartupStage 'ready-after'
 Start-Sleep -Milliseconds $PreviewStartupDelayMilliseconds
}
Refresh-ActivityMotion
Update-View
if($PreviewStartupReadyFile){
 $previewResult=[ordered]@{
  diagnosticModulesAvailable=$script:diagnosticModulesAvailable;diagnosticRuntimeAvailable=($null -ne $script:diagnosticRuntime)
  diagnosticFailure=$script:previewDiagnosticFailure;diagnosticStatus=$script:diagnosticError;claudeReaderAvailable=[bool]("AITaskMonitor.Claude.Reader" -as [type]);claudeReaderFailure=$script:previewReaderFailure
  claudeTaskCount=$script:lastClaudeTasks.Count;codexTaskCount=$script:lastCodexTasks.Count;sourceErrors=@($script:sourceErrors)
 }
 [IO.File]::WriteAllText(($probePath+".result.json"),($previewResult|ConvertTo-Json -Compress -Depth 4),[Text.UTF8Encoding]::new($false))
}
function Write-PreviewWorkerStage([string]$stage) {
 if(-not $PreviewCompactPendingSourceUiTest -or -not $PreviewSourceWorker -or -not $PreviewSourceFixtureRoot){return}
 try{
  $path=[IO.Path]::Combine($PreviewSourceFixtureRoot,'worker-stage.log')
  if([IO.File]::Exists($path) -and (([IO.File]::GetAttributes($path) -band [IO.FileAttributes]::ReparsePoint) -ne 0)){return}
  [IO.File]::AppendAllText($path,($stage+"`n"),[Text.UTF8Encoding]::new($false))
 }catch{}
}
if($CompactMode){Write-PreviewWorkerStage 'compact-before';Set-CompactMode $true;Write-PreviewWorkerStage 'compact-after'}
if($PreviewAbout){Show-AboutView}
if($PreviewUpdate){$script:availableUpdate=[PSCustomObject]@{Version='0.3.0-alpha';Url='https://github.com/trueakaru-stack/ai-task-monitor/releases/download/v0.3.0-alpha/AITaskMonitor.exe'};Show-PendingUpdate}
if ($SnapshotFile) {
 if($PreviewOffscreen){$window.WindowStartupLocation="Manual";$window.Left=-10000;$window.Top=-10000;$window.ShowActivated=$false;$window.ShowInTaskbar=$false}
 if($PreviewRelatedAgentLoopNarrow){$window.Width=500}
 Write-PreviewWorkerStage 'show-before';$window.Show();Write-PreviewWorkerStage 'show-after'
 Write-PreviewWorkerStage 'layout-before';$window.UpdateLayout();Write-PreviewWorkerStage 'layout-after'
  if($PreviewCompactLayoutUiTest){
   function Find-CompactLayoutElement($parent,[string]$automationId){
    if($parent -is [Windows.DependencyObject] -and [Windows.Automation.AutomationProperties]::GetAutomationId($parent) -ceq $automationId){return $parent}
    for($childIndex=0;$childIndex -lt [Windows.Media.VisualTreeHelper]::GetChildrenCount($parent);$childIndex++){
     $child=Find-CompactLayoutElement ([Windows.Media.VisualTreeHelper]::GetChild($parent,$childIndex)) $automationId
     if($null -ne $child){return $child}
    }
    return $null
   }
   function Save-CompactLayoutFrame([string]$name){
    $width=[Math]::Max(1,[int][Math]::Ceiling($window.ActualWidth));$height=[Math]::Max(1,[int][Math]::Ceiling($window.ActualHeight))
    $bitmap=[Windows.Media.Imaging.RenderTargetBitmap]::new($width,$height,96,96,[Windows.Media.PixelFormats]::Pbgra32);$bitmap.Render($window)
    $encoder=New-Object Windows.Media.Imaging.PngBitmapEncoder;$encoder.Frames.Add([Windows.Media.Imaging.BitmapFrame]::Create($bitmap))
    $path=Join-Path ([IO.Path]::GetDirectoryName($SnapshotFile)) ('compact-'+$name+'.png')
    $stream=[IO.File]::Open($path,[IO.FileMode]::CreateNew,[IO.FileAccess]::Write,[IO.FileShare]::Read)
    try{$encoder.Save($stream)}finally{$stream.Dispose()}
   }
   $window.Top=[Windows.SystemParameters]::WorkArea.Bottom-$window.Height
   $layoutTop=$window.Top;$layoutHeight=$window.Height
   if($layoutHeight -ne 197){throw 'The compact window did not use the agreed fixed frame.'}
   $referenceDotAxis=$null;$referenceTitleAxis=$null;$referenceActivityAxis=$null;$savedCompactCounts=@{}
   foreach($count in @(0,1,2,4,2,4)){
    $PreviewActiveTasks=$count;$script:fingerprint='';Update-View
    if($count -gt 0){$script:compactTaskId='preview-0';Render-CompactTasks $script:lastAllTasks}
    $window.UpdateLayout()
    if($window.Height -ne $layoutHeight -or $window.Top -ne $layoutTop){throw 'Changing task count moved or resized the compact window.'}
    if($compactContentScroll.ComputedVerticalScrollBarVisibility -eq 'Visible' -or $compactContentScroll.ScrollableHeight -gt 0.5){throw ('A normal compact task state overflowed: '+$count+' viewport='+$compactContentScroll.ViewportHeight+' extent='+$compactContentScroll.ExtentHeight+' overflow='+$compactContentScroll.ScrollableHeight)}
    $expectedDots=if($count -gt 1){[Math]::Min($count,3)}else{0}
    if($compactDotsPanel.Children.Count -ne $expectedDots){throw 'The compact task dots do not match the visible tasks.'}
    if($count -gt 0){
     $title=Find-CompactLayoutElement $compactTasksPanel 'task-title'
     $activity=Find-CompactLayoutElement $compactTasksPanel 'compact-task-activity'
     if($null -eq $title -or $null -eq $activity){throw 'The compact title or activity is missing.'}
     $titleAxis=$title.TranslatePoint([Windows.Point]::new(0,0),$window).Y
     $activityAxis=$activity.TranslatePoint([Windows.Point]::new(0,0),$window).Y
     if($null -eq $referenceTitleAxis){$referenceTitleAxis=$titleAxis;$referenceActivityAxis=$activityAxis}
     elseif([Math]::Abs($titleAxis-$referenceTitleAxis) -gt 1 -or [Math]::Abs($activityAxis-$referenceActivityAxis) -gt 1){throw 'Changing task count or source labels moved the compact task lines.'}
     if($title.FontSize -ne 13.5 -or $activity.FontSize -ne 11.5){throw 'The compact title and activity sizes are incorrect.'}
     if($title.TextTrimming -ne 'CharacterEllipsis' -or $activity.TextTrimming -ne 'CharacterEllipsis' -or
        [string]$title.Tag.Text -cne [string]$title.Text -or [string]$activity.Tag.Text -cne [string]$activity.Text){throw 'The compact task lines lost their ellipsis or full-text hints.'}
     foreach($element in @($title,$activity)){
      $origin=$element.TranslatePoint([Windows.Point]::new(0,0),$compactContentScroll)
      if($origin.Y -lt -0.5 -or $origin.Y+$element.ActualHeight -gt $compactContentScroll.ViewportHeight+0.5){throw 'A compact task line is clipped.'}
     }
     if($count -le 2){
      $taskContainer=@($compactTasksPanel.Children|Where-Object {$_ -is [Windows.Controls.Grid]}|Select-Object -First 1)
      $progress=@($taskContainer[0].Children|Where-Object {$_ -is [Windows.Controls.ProgressBar]})
      if($progress.Count -ne 1){throw 'The compact planned-task progress disappeared.'}
      $barOrigin=$progress[0].TranslatePoint([Windows.Point]::new(0,0),$compactContentScroll)
      if($barOrigin.Y+$progress[0].ActualHeight -gt $compactContentScroll.ViewportHeight+0.5){throw 'The compact progress is clipped.'}
     }
     if($count -ge 2 -and (-not $script:compactShowProviderLabels -or $compactTasksPanel.Children[0] -isnot [Windows.Controls.TextBlock])){throw 'The compact source label disappeared.'}
    }
    if($count -gt 1){
     $dotOrigin=$compactDotsPanel.TranslatePoint([Windows.Point]::new(0,0),$window)
     if($dotOrigin.Y -lt 0 -or $dotOrigin.Y+$compactDotsPanel.ActualHeight -gt $window.ActualHeight){throw 'The compact task dots are clipped.'}
     if($null -eq $referenceDotAxis){$referenceDotAxis=$dotOrigin.Y}
     elseif([Math]::Abs($dotOrigin.Y-$referenceDotAxis) -gt 0.5){throw 'The compact task dots moved when the number of tasks changed.'}
     $dot=$compactDotsPanel.Children[0].Content
     $dotInFrame=$dot.TranslatePoint([Windows.Point]::new(0,0),$windowFrame)
     $dotBottomGap=$windowFrame.ActualHeight-($dotInFrame.Y+$dot.ActualHeight)
     if($dotBottomGap -lt 14 -or $dotBottomGap -gt 20){throw ('The compact dots have an incorrect bottom gap: '+$dotBottomGap)}
    }
    if($count -gt 3){
     if($compactMoreText.Visibility -ne 'Visible'){throw 'The additional-task count disappeared.'}
     $moreOrigin=$compactMoreText.TranslatePoint([Windows.Point]::new(0,0),$window)
     if($moreOrigin.X+$compactMoreText.ActualWidth -gt $dotOrigin.X+0.5){throw 'The additional-task count overlaps the compact task dots.'}
    }
    if(-not $savedCompactCounts.ContainsKey([string]$count)){Save-CompactLayoutFrame ('tasks-'+$count);$savedCompactCounts[[string]$count]=$true}
   }
   # Two tasks from one source reproduce the short no-plan layout.
   $sameSourceFirst=@($script:lastAllTasks|Where-Object {[string]$_.Id -ceq 'preview-0'})[0].PSObject.Copy()
   $sameSourceFirst.Id='same-source-1';$sameSourceFirst.Steps=@();$sameSourceFirst.Progress=$null;$sameSourceFirst.ProgressKind='none'
   $sameSourceFirst.Title=Preview-Text 'Подготовить материалы для публикации' 'Prepare materials for publication'
   $sameSourceFirst.Activity=Preview-Text 'Проверяю описание и изображения' 'Checking the description and images'
   $sameSourceSecond=$sameSourceFirst.PSObject.Copy();$sameSourceSecond.Id='same-source-2'
   $script:compactTaskId=[string]$sameSourceFirst.Id;Render-CompactTasks @($sameSourceFirst,$sameSourceSecond);$window.UpdateLayout()
   $shortTitle=Find-CompactLayoutElement $compactTasksPanel 'task-title'
   $shortActivity=Find-CompactLayoutElement $compactTasksPanel 'compact-task-activity'
   if($null -eq $shortTitle -or $null -eq $shortActivity -or $script:compactShowProviderLabels -or $compactDotsPanel.Children.Count -ne 2){throw 'The same-source no-plan fixture is incomplete.'}
   $shortTitleY=$shortTitle.TranslatePoint([Windows.Point]::new(0,0),$window).Y
   $shortActivityOrigin=$shortActivity.TranslatePoint([Windows.Point]::new(0,0),$window)
   $shortDotOrigin=$compactDotsPanel.Children[0].Content.TranslatePoint([Windows.Point]::new(0,0),$window)
   $activityDotGap=$shortDotOrigin.Y-($shortActivityOrigin.Y+$shortActivity.ActualHeight)
   if([Math]::Abs($shortTitleY-$referenceTitleAxis) -gt 1 -or [Math]::Abs($shortActivityOrigin.Y-$referenceActivityAxis) -gt 1){throw 'The compact task lines moved when the plan disappeared.'}
   if($activityDotGap -lt 16 -or $activityDotGap -gt 30){throw ('The gap after a short compact action is incorrect: '+$activityDotGap)}
   if($compactContentScroll.ComputedVerticalScrollBarVisibility -eq 'Visible' -or $compactContentScroll.ScrollableHeight -gt 0.5){throw 'The same-source no-plan task overflowed.'}
   Save-CompactLayoutFrame 'same-source-no-plan'
   # A single Claude task can contain both a plan note and a progress bar.
   # Keep that dense state visible without borrowing the dots' row.
   $claudeTask=@($script:lastAllTasks|Where-Object {[string]$_.Id -ceq 'preview-1'})[0].PSObject.Copy()
   $savedErrors=$script:sourceErrors;$savedConnections=$script:sourcePartialConnections;$savedData=$script:sourcePartialData;$savedIncomplete=$script:sourceCodexIncomplete
   foreach($claudeCase in @('planned','source-warning','unconfirmed-plan')){
    $claudeTask.PlanConfirmed=($claudeCase -ne 'unconfirmed-plan')
    $script:sourceErrors=@();if($claudeCase -eq 'source-warning'){$script:sourceErrors=@('Claude Code')}
    $script:sourcePartialConnections=@();$script:sourcePartialData=@();$script:sourceCodexIncomplete=$false
    $script:compactTaskId=[string]$claudeTask.Id;Render-CompactTasks @($claudeTask);$window.UpdateLayout()
    if($compactContentScroll.ComputedVerticalScrollBarVisibility -eq 'Visible' -or $compactContentScroll.ScrollableHeight -gt 0.5){throw ('A single Claude task overflowed: '+$claudeCase)}
    if($compactDotsPanel.Children.Count -ne 0 -or $window.Height -ne $layoutHeight){throw 'A single Claude task changed the compact frame.'}
    $claudeContainer=@($compactTasksPanel.Children|Where-Object {$_ -is [Windows.Controls.Grid]}|Select-Object -First 1)
    $claudeBars=@($claudeContainer[0].Children|Where-Object {$_ -is [Windows.Controls.ProgressBar]})
    if(($claudeCase -eq 'unconfirmed-plan' -and $claudeBars.Count -ne 0) -or ($claudeCase -ne 'unconfirmed-plan' -and $claudeBars.Count -ne 1)){throw 'The single Claude task lost its expected plan progress.'}
    $claudeNotes=@($claudeContainer[0].Children|Where-Object {$_ -is [Windows.Controls.StackPanel] -and [Windows.Controls.Grid]::GetRow($_) -eq 2}|ForEach-Object {$_.Children}|Where-Object {$_ -is [Windows.Controls.TextBlock]})
    if($claudeNotes.Count -ne 1 -or [string]$claudeNotes[0].Text -cne (Plan-StatusNote $claudeTask)){throw 'The single Claude task plan note is missing.'}
    $noteOrigin=$claudeNotes[0].TranslatePoint([Windows.Point]::new(0,0),$compactContentScroll)
    if($noteOrigin.Y -lt -0.5 -or $noteOrigin.Y+$claudeNotes[0].ActualHeight -gt $compactContentScroll.ViewportHeight+0.5){throw 'The single Claude task plan note is clipped.'}
    foreach($bar in $claudeBars){
     $barOrigin=$bar.TranslatePoint([Windows.Point]::new(0,0),$compactContentScroll)
     if($barOrigin.Y+$bar.ActualHeight -gt $compactContentScroll.ViewportHeight+0.5){throw 'The single Claude task progress is clipped.'}
     if($barOrigin.Y -lt $noteOrigin.Y+$claudeNotes[0].ActualHeight-0.5){throw 'The single Claude task note overlaps its progress.'}
    }
    $claudeWarning=Find-CompactLayoutElement $compactTasksPanel 'compact-source-warning'
    if($claudeCase -eq 'source-warning' -and $null -eq $claudeWarning){throw 'The single Claude task source warning is missing.'}
    if($claudeCase -ne 'source-warning' -and ($null -ne $claudeWarning -or $null -eq (Find-CompactLayoutElement $compactTasksPanel 'compact-task-activity'))){throw 'The single Claude task action was replaced by an unexpected warning.'}
    Save-CompactLayoutFrame ('claude-'+$claudeCase)
   }
   $script:sourceErrors=$savedErrors;$script:sourcePartialConnections=$savedConnections;$script:sourcePartialData=$savedData;$script:sourceCodexIncomplete=$savedIncomplete
   $codexTask=@($script:lastAllTasks|Where-Object {[string]$_.Id -ceq 'preview-0'})[0]
   foreach($claudeCase in @('planned','source-warning','unconfirmed-plan')){
    $claudeTask.PlanConfirmed=($claudeCase -ne 'unconfirmed-plan')
    $script:sourceErrors=@();if($claudeCase -eq 'source-warning'){$script:sourceErrors=@('Claude Code')}
    $script:sourcePartialConnections=@();$script:sourcePartialData=@();$script:sourceCodexIncomplete=$false
    $script:compactTaskId=[string]$claudeTask.Id;Render-CompactTasks @($codexTask,$claudeTask);$window.UpdateLayout()
    Save-CompactLayoutFrame ('claude-mixed-'+$claudeCase)
    if(-not $script:compactShowProviderLabels -or $compactDotsPanel.Children.Count -ne 2 -or
       $compactContentScroll.ComputedVerticalScrollBarVisibility -eq 'Visible' -or $compactContentScroll.ScrollableHeight -gt 0.5){throw ('A Claude task overflowed when another source was present: '+$claudeCase+'; overflow='+$compactContentScroll.ScrollableHeight)}
    $claudeContainer=@($compactTasksPanel.Children|Where-Object {$_ -is [Windows.Controls.Grid]}|Select-Object -First 1)
    $claudeNotes=@($claudeContainer[0].Children|Where-Object {$_ -is [Windows.Controls.StackPanel] -and [Windows.Controls.Grid]::GetRow($_) -eq 2}|ForEach-Object {$_.Children}|Where-Object {$_ -is [Windows.Controls.TextBlock]})
    if($claudeNotes.Count -ne 1 -or [string]$claudeNotes[0].Text -cne (Plan-StatusNote $claudeTask)){throw 'The mixed-source Claude plan note is missing.'}
    if($claudeNotes[0].TextWrapping -ne 'NoWrap' -or $claudeNotes[0].TextTrimming -ne 'CharacterEllipsis' -or [string]$claudeNotes[0].Tag.Text -cne [string]$claudeNotes[0].Text){throw 'The compact plan note lost its ellipsis or full-text hint.'}
    $mixedTitle=Find-CompactLayoutElement $compactTasksPanel 'task-title'
    $mixedAction=if($claudeCase -eq 'source-warning'){Find-CompactLayoutElement $compactTasksPanel 'compact-source-warning'}else{Find-CompactLayoutElement $compactTasksPanel 'compact-task-activity'}
    if($null -eq $mixedTitle -or $null -eq $mixedAction -or [Math]::Abs($mixedTitle.TranslatePoint([Windows.Point]::new(0,0),$window).Y-$referenceTitleAxis) -gt 1 -or [Math]::Abs($mixedAction.TranslatePoint([Windows.Point]::new(0,0),$window).Y-$referenceActivityAxis) -gt 1){throw 'Switching to Claude or its warning moved the compact task lines.'}
    $noteOrigin=$claudeNotes[0].TranslatePoint([Windows.Point]::new(0,0),$compactContentScroll)
    if($noteOrigin.Y+$claudeNotes[0].ActualHeight -gt $compactContentScroll.ViewportHeight+0.5){throw 'The mixed-source Claude plan note is clipped.'}
    $claudeBars=@($claudeContainer[0].Children|Where-Object {$_ -is [Windows.Controls.ProgressBar]})
    if(($claudeCase -eq 'unconfirmed-plan' -and $claudeBars.Count -ne 0) -or ($claudeCase -ne 'unconfirmed-plan' -and $claudeBars.Count -ne 1)){throw 'The mixed-source Claude progress is incorrect.'}
    foreach($bar in $claudeBars){$barOrigin=$bar.TranslatePoint([Windows.Point]::new(0,0),$compactContentScroll);if($barOrigin.Y+$bar.ActualHeight -gt $compactContentScroll.ViewportHeight+0.5){throw 'The mixed-source Claude progress is clipped.'};if($barOrigin.Y -lt $noteOrigin.Y+$claudeNotes[0].ActualHeight-0.5){throw 'The mixed-source Claude note overlaps its progress.'}}
   }
   $script:sourceErrors=$savedErrors;$script:sourcePartialConnections=$savedConnections;$script:sourcePartialData=$savedData;$script:sourceCodexIncomplete=$savedIncomplete
   $script:lastAllTasks=@($script:lastAllTasks|Sort-Object -Property Id)
   $script:compactTaskId='preview-0';Render-CompactTasks $script:lastAllTasks;$window.UpdateLayout()
   function Compact-PreviewCenterY($element){
    $origin=$element.TranslatePoint([Windows.Point]::new(0,0),$window)
    return $origin.Y+$element.ActualHeight/2
   }
   function Assert-CompactSourceLine($label,[double]$baseline){
    $icon=Find-CompactLayoutElement $compactTasksPanel 'compact-source-icon'
    if($null -eq $label -or $null -eq $icon -or $null -ne (Find-CompactLayoutElement $compactTasksPanel 'compact-source-dismiss') -or
       $null -ne (Find-CompactLayoutElement $compactTasksPanel 'task-activity-indicator')){throw 'The compact source warning must use a red icon without a dismiss button or animation.'}
    if($icon.ActualWidth -ne 16 -or $icon.ActualHeight -ne 16 -or $icon.Text -cne [string][char]0xE783 -or
       $icon.Foreground.Color -ne (Brush $script:palette.Critical).Color){throw 'The compact source warning icon is incorrect.'}
    if($baseline -ge 0 -and ([Math]::Abs((Compact-PreviewCenterY $label)-$baseline) -gt 0.5 -or
       [Math]::Abs((Compact-PreviewCenterY $icon)-$baseline) -gt 0.5)){throw 'The compact source warning moved from the action line.'}
   }
   function Assert-CompactLoopLine($label,[double]$baseline){
    $icon=Find-CompactLayoutElement $compactTasksPanel 'compact-loop-icon'
    if($null -eq $label -or $null -eq $icon -or
       $null -ne (Find-CompactLayoutElement $compactTasksPanel 'compact-loop-dismiss') -or
       $null -ne (Find-CompactLayoutElement $compactTasksPanel 'task-activity-indicator')){throw 'The compact loop must show a warning icon without a dismiss button or activity animation.'}
    if($icon.ActualWidth -ne 16 -or $icon.ActualHeight -ne 16 -or $icon.Text -cne [string][char]0xE783 -or
       $icon.FontFamily.Source -cne 'Segoe Fluent Icons' -or $icon.Foreground.Color -ne (Brush $script:palette.Critical).Color){throw 'The compact loop icon is not the 16 by 16 red system warning symbol.'}
    if([Math]::Abs((Compact-PreviewCenterY $label)-$baseline) -gt 0.5 -or
       [Math]::Abs((Compact-PreviewCenterY $icon)-$baseline) -gt 0.5){throw 'The compact loop label or icon moved from the action line.'}
   }
   $normalActivity=Find-CompactLayoutElement $compactTasksPanel 'compact-task-activity'
   $normalIndicator=Find-CompactLayoutElement $compactTasksPanel 'task-activity-indicator'
   if($null -eq $normalActivity -or $null -eq $normalIndicator){throw 'The normal compact action line is missing.'}
   $activityCenter=Compact-PreviewCenterY $normalActivity
   if([Math]::Abs((Compact-PreviewCenterY $normalIndicator)-$activityCenter) -gt 1.5){throw 'The compact activity indicator is not centered on its text.'}
   Save-CompactLayoutFrame 'normal-action'
   $first=@($compactDotsPanel.Children|Where-Object {[string]$_.Tag -ceq 'preview-0'})
   $other=@($compactDotsPanel.Children|Where-Object {[string]$_.Tag -cne 'preview-0'}|Select-Object -First 1)
   if($first.Count -ne 1 -or $other.Count -ne 1){throw 'The compact switch fixture has missing dots.'}
   $dotAxis=$compactDotsPanel.TranslatePoint([Windows.Point]::new(0,0),$window).Y
   $watch=[Diagnostics.Stopwatch]::StartNew();$other[0].RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Button]::ClickEvent));$watch.Stop()
   $window.UpdateLayout()
   if($script:compactTaskId -cne [string]$other[0].Tag -or $window.Height -ne $layoutHeight -or $window.Top -ne $layoutTop -or
      [Math]::Abs($compactDotsPanel.TranslatePoint([Windows.Point]::new(0,0),$window).Y-$dotAxis) -gt 0.5){throw 'Switching the compact task moved the window or dots, or failed.'}
   $clickMilliseconds=$watch.ElapsedMilliseconds
   $script:taskPriorityCounter++;$script:taskPriority['preview-0']=$script:taskPriorityCounter
   $script:compactTaskId='preview-0';Render-CompactTasks $script:lastAllTasks;$window.UpdateLayout()
   $previousIds=(@($script:lastAllTasks|ForEach-Object {[string]$_.Id}) -join '|')
   $script:previewCompactSourceFailure=$true;Update-View;$window.UpdateLayout()
   $workerWarning=Find-CompactLayoutElement $compactTasksPanel 'compact-source-warning'
   if(-not $script:compactWorkerError -or $null -eq $workerWarning -or $workerWarning.Text -cne (Tr 'Не удалось обновить задачи') -or
      (@($script:lastAllTasks|ForEach-Object {[string]$_.Id}) -join '|') -cne $previousIds){throw 'A failed collector lost the prior tasks or compact error.'}
   Assert-CompactSourceLine $workerWarning -1
   if($compactTasksPanel.Children.Count -ne 1 -or $compactContentScroll.ScrollableHeight -gt 0.5 -or
      $compactDotsPanel.Children.Count -ne 0 -or $compactMoreText.Visibility -eq 'Visible' -or
      $window.Height -ne $layoutHeight -or $window.Top -ne $layoutTop){throw 'A failed collector exposed stale tasks, dots or overflow.'}
   Save-CompactLayoutFrame 'worker-failed'
   Update-View;$window.UpdateLayout()
   if($null -eq (Find-CompactLayoutElement $compactTasksPanel 'compact-source-warning') -or
      $null -ne (Find-CompactLayoutElement $compactTasksPanel 'compact-task-activity')){throw 'A persistent collector error exposed a stale action.'}
   $script:previewCompactSourceFailure=$false;Update-View;$window.UpdateLayout()
   if($script:compactWorkerError -or $script:compactTaskId -cne 'preview-0' -or $compactDotsPanel.Children.Count -ne 3 -or
      $null -eq (Find-CompactLayoutElement $compactTasksPanel 'compact-task-activity')){throw ('The collector recovery did not restore the selected task and dots: error='+$script:compactWorkerError+' selected='+$script:compactTaskId+' dots='+$compactDotsPanel.Children.Count+' activity='+($null -ne (Find-CompactLayoutElement $compactTasksPanel 'compact-task-activity')))}
   $script:previewCompactSourceFailure=$true;Update-View;$window.UpdateLayout()
   if($null -eq (Find-CompactLayoutElement $compactTasksPanel 'compact-source-warning')){throw 'A renewed collector failure stayed hidden.'}
   $script:previewCompactSourceFailure=$false;Update-View;$window.UpdateLayout()
   $PreviewActiveTasks=2;$script:fingerprint='';Update-View;$window.UpdateLayout()
   $PreviewLoopWarning=$true;$script:previewLoopDismissed=$false
   $script:taskPriorityCounter++;$script:taskPriority['preview-0']=$script:taskPriorityCounter
   $script:lastAllTasks=@($script:lastAllTasks|Sort-Object -Property Id)
   $script:compactTaskId='preview-0';Render-CurrentTasks $script:lastTasks $script:lastAllTasks;$window.UpdateLayout()
   if($null -eq (Find-CompactLayoutElement $compactTasksPanel 'compact-loop-warning')){throw 'The completed-worker fixture did not begin with a visible loop warning.'}
   $compactView.Visibility='Collapsed';$expandedView.Visibility='Visible';$window.Width=590;$window.Height=760;$windowFrame.Margin=[Windows.Thickness]::new(28);$window.UpdateLayout()
   if(-not $providerTabsHost.IsVisible -or $providerTabsPanel.Children.Count -ne 3 -or
      $null -eq (Find-CompactLayoutElement $tasksPanel 'expanded-loop-warning')){throw 'The two-source expanded worker fixture is incomplete.'}
   $previousIds=(@($script:lastAllTasks|ForEach-Object {[string]$_.Id}) -join '|')
   if(-not ('AITaskMonitor.Snapshots.SnapshotMailbox' -as [type])){Add-Type -Path (Join-Path $PSScriptRoot 'SnapshotMailbox.cs') -ErrorAction Stop}
   $completedMailbox=[AITaskMonitor.Snapshots.SnapshotMailbox]::new()
   $completedWorker=[PowerShell]::Create()
   [void]$completedWorker.AddScript('$null=1')
   $completedHandle=$completedWorker.BeginInvoke()
   if(-not $completedHandle.AsyncWaitHandle.WaitOne(5000) -or -not $completedHandle.IsCompleted){throw 'The isolated source worker did not complete.'}
   $priorPreviewSourceWorker=$PreviewSourceWorker;$priorSourceWorkerActive=$script:sourceWorkerActive;$priorSourceWorkerError=$script:sourceWorkerError
   $priorSourceMailbox=Get-Variable -Scope Script -Name sourceMailbox -ValueOnly -ErrorAction SilentlyContinue
   $priorSourceHandle=Get-Variable -Scope Script -Name sourceHandle -ValueOnly -ErrorAction SilentlyContinue
   try{
    $script:sourceMailbox=$completedMailbox;$script:sourceHandle=$completedHandle
    $script:sourceWorkerActive=$true;$script:sourceWorkerError=$false;$PreviewSourceWorker=$true
    Update-View;$window.UpdateLayout()
    $completedWarning=Find-CompactLayoutElement $compactTasksPanel 'compact-source-warning'
    if(-not $script:compactWorkerError -or -not $script:sourceWorkerError -or $null -eq $completedWarning -or
       $null -ne (Find-CompactLayoutElement $compactTasksPanel 'compact-loop-warning') -or
       $compactTasksPanel.Children.Count -ne 1 -or $compactDotsPanel.Children.Count -ne 0 -or $compactMoreText.Visibility -eq 'Visible' -or
       $providerTabsHost.IsVisible -or $providerTabsHost.Visibility -ne 'Collapsed' -or $tasksPanel.Children.Count -ne 1 -or
       $null -eq (Find-CompactLayoutElement $tasksPanel 'expanded-source-warning') -or
       $null -ne (Find-CompactLayoutElement $tasksPanel 'task-title') -or
       $completedWarning.Text -cne (Tr 'Не удалось обновить задачи') -or
       (@($script:lastAllTasks|ForEach-Object {[string]$_.Id}) -join '|') -cne $previousIds){
     throw 'A completed collector exposed stale tasks or did not display its error.'
    }
    Assert-CompactSourceLine $completedWarning -1
    Save-CompactLayoutFrame 'worker-full-failed'
    Update-View;$window.UpdateLayout()
    if($null -ne (Find-CompactLayoutElement $compactTasksPanel 'compact-task-activity') -or -not $script:sourceHandle.IsCompleted -or
       $null -eq (Find-CompactLayoutElement $compactTasksPanel 'compact-source-warning') -or
       $null -ne (Find-CompactLayoutElement $compactTasksPanel 'compact-loop-warning')){throw 'A completed collector revived stale activity or lost its error.'}
   }finally{
    $PreviewSourceWorker=$priorPreviewSourceWorker;$script:sourceWorkerActive=$priorSourceWorkerActive;$script:sourceWorkerError=$priorSourceWorkerError
    $script:sourceMailbox=$priorSourceMailbox;$script:sourceHandle=$priorSourceHandle
    $completedMailbox.Close()
    try{$completedWorker.EndInvoke($completedHandle)|Out-Null}finally{$completedWorker.Dispose()}
    $script:fingerprint='';Update-View;$window.UpdateLayout()
   }
   $allTab=@($providerTabsPanel.Children|Where-Object {[string]$_.Tag -ceq 'all'})
   $codexTab=@($providerTabsPanel.Children|Where-Object {[string]$_.Tag -ceq 'codex'})
   $claudeTab=@($providerTabsPanel.Children|Where-Object {[string]$_.Tag -ceq 'claude'})
   if(-not $providerTabsHost.IsVisible -or $allTab.Count -ne 1 -or $codexTab.Count -ne 1 -or $claudeTab.Count -ne 1 -or
      -not [Windows.Automation.AutomationProperties]::GetName($allTab[0]).EndsWith(', 2') -or
      -not [Windows.Automation.AutomationProperties]::GetName($codexTab[0]).EndsWith(', 1') -or
      -not [Windows.Automation.AutomationProperties]::GetName($claudeTab[0]).EndsWith(', 1') -or
      $null -ne (Find-CompactLayoutElement $tasksPanel 'expanded-source-warning')){throw 'Recovery did not restore the two-source tabs and accurate counts.'}
   Save-CompactLayoutFrame 'worker-full-recovered'
   $expandedView.Visibility='Collapsed';$compactView.Visibility='Visible';$window.Width=390;$window.Height=$layoutHeight;$window.Top=$layoutTop;$windowFrame.Margin=[Windows.Thickness]::new(16);$window.UpdateLayout()
   if($script:compactWorkerError -or $script:compactTaskId -cne 'preview-0' -or $compactDotsPanel.Children.Count -ne 2 -or
      $null -eq (Find-CompactLayoutElement $compactTasksPanel 'compact-loop-warning')){throw 'The compact loop warning did not return after the isolated collector recovered.'}
   $PreviewLoopWarning=$false;$PreviewActiveTasks=4;$script:fingerprint='';Update-View
   $script:taskPriorityCounter++;$script:taskPriority['preview-0']=$script:taskPriorityCounter
   $script:compactTaskId='preview-0';Render-CompactTasks $script:lastAllTasks;$window.UpdateLayout()
   if(
      [string](Find-CompactLayoutElement $compactTasksPanel 'compact-task-activity').Text -ceq ''){throw 'The compact view did not recover after the isolated completed-worker fixture.'}
   $first=@($compactDotsPanel.Children|Where-Object {[string]$_.Tag -ceq 'preview-0'})
   $other=@($compactDotsPanel.Children|Where-Object {[string]$_.Tag -cne 'preview-0'}|Select-Object -First 1)
   if($first.Count -ne 1 -or $other.Count -ne 1){throw 'Recovered compact task switches are missing.'}
   $script:lastAllTasks=@($script:lastAllTasks|Sort-Object -Property Id)
   $script:compactTaskId='preview-0';$PreviewLoopWarning=$false
   $script:sourceErrors=@('DeepSeek Harness','OpenCode','Kimi Code','Hermes Agent');$script:sourcePartialData=@($script:sourceErrors);$script:sourcePartialConnections=@()
   Render-CompactTasks $script:lastAllTasks;$window.UpdateLayout()
   $sourceOnlyOverflow=[Math]::Max(0,$compactContentScroll.ExtentHeight-$compactContentScroll.ViewportHeight)
   $sourceOnlyWarning=Find-CompactLayoutElement $compactTasksPanel 'compact-source-warning'
   if($null -eq $sourceOnlyWarning -or $null -ne (Find-CompactLayoutElement $compactTasksPanel 'compact-task-activity') -or $compactDotsPanel.Children.Count -ne 3){throw 'The source warning did not replace the compact action or its dots.'}
   Assert-CompactSourceLine $sourceOnlyWarning $activityCenter
   $sourceCenter=Compact-PreviewCenterY $sourceOnlyWarning;$sourceIconCenter=Compact-PreviewCenterY (Find-CompactLayoutElement $compactTasksPanel 'compact-source-icon')
   Update-ConditionalHint $sourceOnlyWarning
   if($sourceOnlyWarning.TextTrimming -ne 'CharacterEllipsis' -or $sourceOnlyWarning.ToolTip -isnot [Windows.Controls.ToolTip] -or [string]$sourceOnlyWarning.ToolTip.Content -cne [string]$sourceOnlyWarning.Text){throw 'The full compact source warning is not available in its hint.'}
   if($sourceOnlyOverflow -gt 0.5 -or $compactContentScroll.ComputedVerticalScrollBarVisibility -eq 'Visible'){throw 'A compact source warning with four tasks overflowed.'}
   Save-CompactLayoutFrame 'source-warning-only'
   $script:sourceErrors=@();$script:sourcePartialData=@();$script:sourcePartialConnections=@()
   $script:compactTaskId='preview-0';$PreviewLoopWarning=$true;Render-CompactTasks $script:lastAllTasks;$window.UpdateLayout()
   $loopLabel=Find-CompactLayoutElement $compactTasksPanel 'compact-loop-warning'
   $loopDismiss=Find-CompactLayoutElement $compactTasksPanel 'compact-loop-dismiss'
   if($null -eq $loopLabel -or $null -ne $loopDismiss -or $null -ne (Find-CompactLayoutElement $compactTasksPanel 'compact-task-activity')){throw 'The compact loop warning did not replace the task action.'}
   Assert-CompactLoopLine $loopLabel $activityCenter
   $loopCenter=Compact-PreviewCenterY $loopLabel;$loopIcon=Find-CompactLayoutElement $compactTasksPanel 'compact-loop-icon';$loopIconCenter=Compact-PreviewCenterY $loopIcon
   Update-ConditionalHint $loopLabel
   if($loopLabel.TextTrimming -ne 'CharacterEllipsis' -or $loopLabel.ToolTip -isnot [Windows.Controls.ToolTip] -or [string]$loopLabel.ToolTip.Content -cne [string]$loopLabel.Text){throw 'The full compact loop warning is not available in its hint.'}
   foreach($element in @($loopLabel,$loopIcon)){
    $origin=$element.TranslatePoint([Windows.Point]::new(0,0),$compactContentScroll)
    if($origin.Y -lt -0.5 -or $origin.Y+$element.ActualHeight -gt $compactContentScroll.ViewportHeight+0.5){throw 'The compact loop warning or its icon is clipped.'}
   }
   if($compactContentScroll.ComputedVerticalScrollBarVisibility -eq 'Visible' -or $compactContentScroll.ScrollableHeight -gt 0.5){throw ('A compact loop warning with four tasks overflowed by '+[Math]::Round($compactContentScroll.ScrollableHeight,2)+' DIP.')}
   Save-CompactLayoutFrame 'loop'
   $other[0].RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Button]::ClickEvent));$window.UpdateLayout()
   if($script:compactTaskId -cne [string]$other[0].Tag -or $null -eq (Find-CompactLayoutElement $compactTasksPanel 'compact-task-activity')){throw 'Switching away from a warning failed.'}
   $first[0].RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Button]::ClickEvent));$window.UpdateLayout()
   if($script:compactTaskId -cne 'preview-0' -or $null -eq (Find-CompactLayoutElement $compactTasksPanel 'compact-loop-warning')){throw 'Switching back to a warning failed.'}
   $script:taskPriorityCounter++;$script:taskPriority['preview-0']=$script:taskPriorityCounter
   $PreviewSourceWarning='partial-connection';$PreviewWarningProvider='codex';$script:fingerprint='';Update-View
   $script:lastAllTasks=@($script:lastAllTasks|Sort-Object -Property Id);$script:compactTaskId='preview-0';Render-CompactTasks $script:lastAllTasks;$window.UpdateLayout()
   $overflow=[Math]::Max(0,$compactContentScroll.ExtentHeight-$compactContentScroll.ViewportHeight)
   $sourceLabel=Find-CompactLayoutElement $compactTasksPanel 'compact-source-warning'
   if($null -ne (Find-CompactLayoutElement $compactTasksPanel 'compact-loop-warning') -or $null -eq $sourceLabel){throw 'The source warning did not take priority over the compact loop.'}
   Assert-CompactSourceLine $sourceLabel $activityCenter
   if($overflow -gt 0.5 -or $compactContentScroll.ComputedVerticalScrollBarVisibility -eq 'Visible'){throw 'Combined compact warnings overflowed.'}
   if($window.Height -ne $layoutHeight -or $window.Top -ne $layoutTop){throw 'A compact warning moved or resized the window.'}
   Save-CompactLayoutFrame 'combined-warnings'
   $other[0].RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Button]::ClickEvent));$window.UpdateLayout()
   if($script:compactTaskId -cne [string]$other[0].Tag -or $null -eq (Find-CompactLayoutElement $compactTasksPanel 'compact-source-warning')){throw 'Switching tasks lost the source warning.'}
   $first[0].RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Button]::ClickEvent));$window.UpdateLayout()
   if($script:compactTaskId -cne 'preview-0' -or $null -eq (Find-CompactLayoutElement $compactTasksPanel 'compact-source-warning')){throw 'Switching back changed the source-warning priority.'}
   $sourceLabel=Find-CompactLayoutElement $compactTasksPanel 'compact-source-warning'
   $initialWarningText=[string]$sourceLabel.Text
   Update-View;$window.UpdateLayout()
   if(-not [object]::ReferenceEquals($sourceLabel,(Find-CompactLayoutElement $compactTasksPanel 'compact-source-warning'))){throw 'An unchanged source snapshot rebuilt the compact warning.'}
   foreach($iteration in 1..3){
    $script:fingerprint='';Update-View;$window.UpdateLayout()
    $sourceLabel=Find-CompactLayoutElement $compactTasksPanel 'compact-source-warning'
    if($null -eq $sourceLabel -or [string]$sourceLabel.Text -cne $initialWarningText -or
       $null -ne (Find-CompactLayoutElement $compactTasksPanel 'compact-loop-warning')){throw 'An unchanged source warning flickered or lost priority.'}
    if($window.Height -ne $layoutHeight -or $window.Top -ne $layoutTop -or
       [Math]::Abs($compactDotsPanel.TranslatePoint([Windows.Point]::new(0,0),$window).Y-$dotAxis) -gt 0.5){throw 'A source refresh moved the compact window or dots.'}
   }
   $originalLanguage=$script:resolvedLanguage;$otherLanguage=if($originalLanguage -ceq 'ru'){'en'}else{'ru'}
   Apply-Language $otherLanguage $false;$window.UpdateLayout()
   if($null -eq (Find-CompactLayoutElement $compactTasksPanel 'compact-source-warning')){throw 'Changing language hid the active source warning.'}
   Apply-Language $originalLanguage $false;$window.UpdateLayout()
   $expandedWarning=Source-WarningText $script:sourceErrors $script:sourcePartialConnections $script:sourcePartialData $script:sourceCodexIncomplete
   $expandedSource=@($tasksPanel.Children|Where-Object {$_ -is [Windows.Controls.Grid] -and @($_.Children|Where-Object {$_ -is [Windows.Controls.TextBlock] -and [Windows.Automation.AutomationProperties]::GetAutomationId($_) -ceq 'expanded-source-warning' -and $_.Text -ceq $expandedWarning}).Count -eq 1})
   if(-not $expandedWarning -or $expandedSource.Count -ne 1){throw 'The expanded source warning disappeared while a loop was present.'}
   $PreviewSourceWarning='';$script:fingerprint='';Update-View;$window.UpdateLayout()
   $pendingLoop=Find-CompactLayoutElement $compactTasksPanel 'compact-loop-warning'
   if($null -eq $pendingLoop -or $null -ne (Find-CompactLayoutElement $compactTasksPanel 'compact-source-warning')){throw 'Source recovery did not reveal the pending loop.'}
   Assert-CompactLoopLine $pendingLoop $activityCenter
   Save-CompactLayoutFrame 'loop-after-source'
   $PreviewSourceWarning='unavailable';$script:fingerprint='';Update-View;$window.UpdateLayout()
   $changedWarning=Find-CompactLayoutElement $compactTasksPanel 'compact-source-warning'
   if($null -eq $changedWarning -or [string]$changedWarning.Text -ceq $initialWarningText -or
      $null -ne (Find-CompactLayoutElement $compactTasksPanel 'compact-loop-warning')){throw 'A new source failure did not return ahead of the loop.'}
   $PreviewSourceWarning='partial-connection';$script:fingerprint='';Update-View;$window.UpdateLayout()
   if($null -eq (Find-CompactLayoutElement $compactTasksPanel 'compact-source-warning')){throw 'A restored source warning did not appear after a different message.'}
   $PreviewLoopWarning=$false;$script:fingerprint='';Update-View;$window.UpdateLayout()
   if($null -eq (Find-CompactLayoutElement $compactTasksPanel 'compact-source-warning')){throw 'Resolving the loop hid the still-active source warning.'}
   $PreviewSourceWarning='';$script:fingerprint='';Update-View;$window.UpdateLayout()
   if($null -eq (Find-CompactLayoutElement $compactTasksPanel 'compact-task-activity') -or
      $null -ne (Find-CompactLayoutElement $compactTasksPanel 'compact-source-warning')){throw 'The task action did not return after source recovery.'}
   if([Math]::Abs((Compact-PreviewCenterY (Find-CompactLayoutElement $compactTasksPanel 'compact-task-activity'))-$activityCenter) -gt 0.5 -or
      [Math]::Abs($compactDotsPanel.TranslatePoint([Windows.Point]::new(0,0),$window).Y-$dotAxis) -gt 0.5){throw 'Warning transitions moved the task action or dots.'}
   $PreviewSourceWarning='partial-connection';$PreviewActiveTasks=0;$script:fingerprint='';Update-View;$window.UpdateLayout()
   $emptyWarning=Find-CompactLayoutElement $compactTasksPanel 'compact-source-warning'
   if($null -eq $emptyWarning -or $compactDotsPanel.Children.Count -ne 0){throw 'The compact empty source-warning state is incomplete.'}
   Assert-CompactSourceLine $emptyWarning -1
   Save-CompactLayoutFrame 'empty-source-warning'
   $script:sourceErrors=@('DeepSeek Harness','OpenCode','Kimi Code','Hermes Agent');$script:sourcePartialData=@($script:sourceErrors);$script:sourcePartialConnections=@()
   Render-CompactTasks @();$window.UpdateLayout()
   $emptyLongWarning=Find-CompactLayoutElement $compactTasksPanel 'compact-source-warning'
   Assert-CompactSourceLine $emptyLongWarning -1
   Update-ConditionalHint $emptyLongWarning
   if($emptyLongWarning.TextTrimming -ne 'CharacterEllipsis' -or $emptyLongWarning.ToolTip -isnot [Windows.Controls.ToolTip] -or
      [string]$emptyLongWarning.ToolTip.Content -cne [string]$emptyLongWarning.Text){throw 'A long empty source warning lost its full hover hint.'}
   Save-CompactLayoutFrame 'empty-source-warning-long'
   $PreviewSourceWarning='';$script:fingerprint='';Update-View;$window.UpdateLayout()
   if(@($compactTasksPanel.Children|Where-Object {$_ -is [Windows.Controls.TextBlock] -and $_.Text -ceq (Tr 'Активных задач сейчас нет')}).Count -ne 1){throw 'The compact no-task state did not return after source recovery.'}
   $script:previewCompactSourceFailure=$true;Update-View;$window.UpdateLayout()
   $emptyWorkerWarning=Find-CompactLayoutElement $compactTasksPanel 'compact-source-warning'
   if($null -eq $emptyWorkerWarning -or $emptyWorkerWarning.Text -cne (Tr 'Не удалось обновить задачи')){throw 'A collector failure disappeared from the compact empty state.'}
   Assert-CompactSourceLine $emptyWorkerWarning -1
   $script:previewCompactSourceFailure=$false;Update-View;$window.UpdateLayout()
   if($script:compactWorkerError -or @($compactTasksPanel.Children|Where-Object {$_ -is [Windows.Controls.TextBlock] -and $_.Text -ceq (Tr 'Активных задач сейчас нет')}).Count -ne 1){throw 'The compact empty state did not recover after a collector error.'}
   $PreviewSourceWarning='partial-connection';$script:fingerprint='';Update-View;$window.UpdateLayout()
   if($null -eq (Find-CompactLayoutElement $compactTasksPanel 'compact-source-warning')){throw 'A recurring source warning remained hidden in the empty state.'}
   $PreviewSourceWarning='';$script:fingerprint='';Update-View
   $PreviewActiveTasks=4;$PreviewLoopWarning=$false;$script:fingerprint='';Update-View;$window.UpdateLayout()
   $script:lastAllTasks=@($script:lastAllTasks|Sort-Object -Property Id)
   $script:claudeLoopStates['preview-1']=[PSCustomObject]@{Threshold=5;WindowMinutes=10;Warning=$true;WarningId='aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa';Dismissed=$false}
   $script:compactTaskId='preview-1';Render-CompactTasks $script:lastAllTasks;$window.UpdateLayout()
   $claudeWarning=Find-CompactLayoutElement $compactTasksPanel 'compact-loop-warning'
   $claudeDismiss=Find-CompactLayoutElement $compactTasksPanel 'compact-loop-dismiss'
   if($null -eq $claudeWarning -or $null -ne $claudeDismiss -or $null -ne (Find-CompactLayoutElement $compactTasksPanel 'compact-task-activity')){throw 'A confirmed Claude loop did not replace its compact action.'}
   Assert-CompactLoopLine $claudeWarning $activityCenter
   $script:claudeLoopStates['preview-1'].Warning=$false;Render-CompactTasks $script:lastAllTasks;$window.UpdateLayout()
   if($null -eq (Find-CompactLayoutElement $compactTasksPanel 'compact-task-activity') -or $null -ne (Find-CompactLayoutElement $compactTasksPanel 'compact-loop-warning')){throw 'A resolved Claude loop did not restore the action.'}
   if($window.Height -ne $layoutHeight -or $window.Top -ne $layoutTop){throw 'The Claude loop moved or resized the compact window.'}
   $childParent=@($script:lastAllTasks|Where-Object {[string]$_.Id -ceq 'preview-0'})[0].PSObject.Copy()
   $childA=[PSCustomObject]@{Id='agent-a';Provider='codex';Active=$true;Paused=$false;Status='running';AgentNickname='Synthetic Assistant A'}
   $childB=[PSCustomObject]@{Id='agent-b';Provider='codex';Active=$true;Paused=$false;Status='running';AgentNickname='Synthetic Assistant B'}
   $childLoopA=[PSCustomObject]@{Warning=$true;WarningId='aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa';Dismissed=$false;VerifiedSource=$false;Threshold=3;WindowMinutes=10}
   $childLoopB=[PSCustomObject]@{Warning=$true;WarningId='bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb';Dismissed=$false;VerifiedSource=$false;Threshold=7;WindowMinutes=10}
   $script:diagnosticRuntime.LoopStates['codex:agent-a']=$childLoopA;$script:diagnosticRuntime.LoopStates['codex:agent-b']=$childLoopB
   $childParent|Add-Member NoteProperty RelatedAgents @($childB,$childA) -Force
   $childParent|Add-Member NoteProperty RelatedAgentCount 2 -Force
   $childTasks=@($childParent)+@($script:lastAllTasks|Where-Object {[string]$_.Id -cne 'preview-0'})
   $script:compactTaskId='preview-0';Render-CompactTasks $childTasks;$window.UpdateLayout()
   $childLabel=Find-CompactLayoutElement $compactTasksPanel 'compact-loop-warning'
   if($null -eq $childLabel -or $childLabel.Text -cne (Loop-WarningMessage $childLoopA) -or
      $null -ne (Find-CompactLayoutElement $compactTasksPanel 'related-agent-name')){throw 'A child-only loop did not appear on the compact parent without the agent name.'}
   Assert-CompactLoopLine $childLabel $activityCenter
   $script:sourceErrors=@('OpenCode');$script:sourcePartialData=@('OpenCode');$script:sourcePartialConnections=@()
   Render-CompactTasks $childTasks;$window.UpdateLayout()
   $childSource=Find-CompactLayoutElement $compactTasksPanel 'compact-source-warning'
   if($null -eq $childSource -or $null -ne (Find-CompactLayoutElement $compactTasksPanel 'compact-loop-warning')){throw 'A source failure did not take priority over a child loop.'}
   Assert-CompactSourceLine $childSource $activityCenter
   $script:sourceErrors=@();$script:sourcePartialData=@();Render-CompactTasks $childTasks;$window.UpdateLayout()
   $childLabel=Find-CompactLayoutElement $compactTasksPanel 'compact-loop-warning'
   if($null -eq $childLabel -or $childLabel.Text -cne (Loop-WarningMessage $childLoopA)){throw 'The child loop did not return after source recovery.'}
   if($compactContentScroll.ScrollableHeight -gt 0.5 -or [Math]::Abs($compactDotsPanel.TranslatePoint([Windows.Point]::new(0,0),$window).Y-$dotAxis) -gt 0.5){throw 'A child warning moved the compact dots or overflowed.'}
   Save-CompactLayoutFrame 'agent-loop'
   $childParent.RelatedAgents=@($childA,$childB);Render-CompactTasks $childTasks;$window.UpdateLayout()
   if([string](Find-CompactLayoutElement $compactTasksPanel 'compact-loop-warning').Text -cne (Loop-WarningMessage $childLoopA)){throw 'Reordering agents changed the compact warning.'}
   $childLoopA.Warning=$false;Render-CompactTasks $childTasks;$window.UpdateLayout()
   if([string](Find-CompactLayoutElement $compactTasksPanel 'compact-loop-warning').Text -cne (Loop-WarningMessage $childLoopB)){throw 'The next child warning was lost.'}
   $PreviewLoopWarning=$true;Render-CompactTasks $childTasks;$window.UpdateLayout()
   if([string](Find-CompactLayoutElement $compactTasksPanel 'compact-loop-warning').Text -cne (Loop-WarningMessage (Get-LoopWarning $childParent))){throw 'The parent loop did not take priority over its child loop.'}
   $PreviewLoopWarning=$false;$childLoopB.Warning=$false;Render-CompactTasks $childTasks;$window.UpdateLayout()
   if($null -eq (Find-CompactLayoutElement $compactTasksPanel 'compact-task-activity') -or $null -ne (Find-CompactLayoutElement $compactTasksPanel 'compact-loop-warning')){throw 'The task action did not return after child loops resolved.'}
   [void]$script:diagnosticRuntime.LoopStates.Remove('codex:agent-a');[void]$script:diagnosticRuntime.LoopStates.Remove('codex:agent-b')
   Write-Output ('Compact layout UI: 0/1/2/4 tasks, title, activity, dots, Codex/Claude loop resolution and bottom-edge geometry verified; click-ms='+$clickMilliseconds+'; action-dot-gap-dip='+[Math]::Round($activityDotGap,2)+'; action-center-dip='+[Math]::Round($activityCenter,2)+'; source-center-dip='+[Math]::Round($sourceCenter,2)+'; source-icon-center-dip='+[Math]::Round($sourceIconCenter,2)+'; loop-center-dip='+[Math]::Round($loopCenter,2)+'; loop-icon-center-dip='+[Math]::Round($loopIconCenter,2)+'; source-only-overflow-dip='+[Math]::Round($sourceOnlyOverflow,2)+'; combined-overflow-dip='+[Math]::Round($overflow,2))
  }
 if($PreviewSourceWorker){
  function Wait-PreviewSource([long]$generation) {
   Write-PreviewWorkerStage 'wait-enter'
   # GetNewClosure uses a private script scope; retain references to the
   # application's actual variables rather than reading $script: in its tick.
   $activeVar=Get-Variable -Scope Script -Name sourceWorkerActive
   $errorVar=Get-Variable -Scope Script -Name sourceWorkerError
   $snapshotVar=Get-Variable -Scope Script -Name sourceSnapshotGeneration
   $mailbox=$script:sourceMailbox;$handle=$script:sourceHandle
   $firstTick=[PSCustomObject]@{Logged=$false}
   $frame=New-Object Windows.Threading.DispatcherFrame;$watch=[Diagnostics.Stopwatch]::StartNew()
   $poll=New-Object Windows.Threading.DispatcherTimer;$poll.Interval=[TimeSpan]::FromMilliseconds(25)
   $poll.Add_Tick(({param($sender,$eventArgs)
    if($PreviewCompactPendingSourceUiTest -and -not $firstTick.Logged){
     $firstTick.Logged=$true
     try{
      $active=[bool]$activeVar.Value;$errorPresent=[bool]$errorVar.Value
      $completed=($null -ne $handle -and [bool]$handle.IsCompleted)
      $ready=($null -ne $mailbox -and [bool]$mailbox.HasReady)
      $currentGeneration=if($null -ne $mailbox){[long]$mailbox.Generation}else{[long]-1}
      Write-PreviewWorkerStage ("first-tick active=$active error=$errorPresent completed=$completed ready=$ready generation=$currentGeneration snapshot=$([long]$snapshotVar.Value)")
     }catch{Write-PreviewWorkerStage 'first-tick-state-unavailable'}
    }
    if($errorVar.Value -or $snapshotVar.Value -ge $generation -or $watch.ElapsedMilliseconds -ge 12000){$sender.Stop();$frame.Continue=$false}
   }).GetNewClosure())
   $poll.Start();Write-PreviewWorkerStage 'timer-started';[Windows.Threading.Dispatcher]::PushFrame($frame);Write-PreviewWorkerStage 'wait-exit'
   if($script:sourceWorkerError -or $script:sourceSnapshotGeneration -lt $generation){throw 'The synthetic source snapshot did not arrive.'}
  }
  Wait-PreviewSource 0;$window.UpdateLayout()
  if($PreviewCompactPendingSourceUiTest){
   # Fixture events are emitted after the monitor starts. The first snapshot
   # may precede them; wait for both actual synthetic sources to be rendered.
   $fixtureTasksVar=Get-Variable -Scope Script -Name lastAllTasks
   $fixtureErrorVar=Get-Variable -Scope Script -Name sourceWorkerError
   $fixtureDots=$compactDotsPanel;$fixtureResult=[PSCustomObject]@{Ready=$false;Error='';Ticks=0}
   $fixtureFrame=New-Object Windows.Threading.DispatcherFrame;$fixtureWatch=[Diagnostics.Stopwatch]::StartNew()
   $fixturePoll=New-Object Windows.Threading.DispatcherTimer;$fixturePoll.Interval=[TimeSpan]::FromMilliseconds(25)
   $fixturePoll.Add_Tick(({param($sender,$eventArgs)
    try{
     $fixtureResult.Ticks++
     $codexCount=0;$claudeCount=0
     foreach($task in $fixtureTasksVar.Value){
      if($null -eq $task){continue};$provider=$task.PSObject.Properties['Provider']
      if($null -eq $provider){continue}
      if([string]$provider.Value -ceq 'codex'){$codexCount++}elseif([string]$provider.Value -ceq 'claude'){$claudeCount++}
     }
     if($fixtureResult.Ticks -eq 1){Write-PreviewWorkerStage ('fixture-first-tick codex='+$codexCount+' claude='+$claudeCount+' dots='+$fixtureDots.Children.Count)}
     if($codexCount -gt 0 -and $claudeCount -gt 0 -and $fixtureDots.Children.Count -eq 2){$fixtureResult.Ready=$true}
     if($fixtureResult.Ready -or $fixtureErrorVar.Value -or $fixtureWatch.ElapsedMilliseconds -ge 15000){$sender.Stop();$fixtureFrame.Continue=$false}
    }catch{
     $fixtureResult.Error=$_.Exception.GetType().Name
     try{Write-PreviewWorkerStage ('fixture-tick-error '+$fixtureResult.Error)}catch{}
     $sender.Stop();$fixtureFrame.Continue=$false
    }
   }).GetNewClosure())
   Write-PreviewWorkerStage 'fixture-sources-wait';$fixturePoll.Start();[Windows.Threading.Dispatcher]::PushFrame($fixtureFrame);Write-PreviewWorkerStage 'fixture-sources-wait-end'
   if($fixtureResult.Error){throw ('The synthetic fixture wait failed: '+$fixtureResult.Error)}
   if(-not $fixtureResult.Ready){Write-PreviewWorkerStage 'fixture-sources-timeout'}
  }
 }
 if($PreviewPlanStepUiTest){
  function Find-PlanPreviewLabels($parent) {
   if($parent -is [Windows.Controls.TextBlock] -and [Windows.Automation.AutomationProperties]::GetAutomationId($parent) -ceq 'plan-step-title'){$parent}
   for($index=0;$index -lt [Windows.Media.VisualTreeHelper]::GetChildrenCount($parent);$index++){Find-PlanPreviewLabels ([Windows.Media.VisualTreeHelper]::GetChild($parent,$index))}
  }
  $labels=@(Find-PlanPreviewLabels $tasksPanel)
  if($labels.Count -ne 3){throw 'The synthetic completed, active and pending plan steps were not all rendered.'}
  foreach($label in $labels){
   if($label.FontSize -ne 15 -or $label.FontWeight -ne [Windows.FontWeights]::SemiBold -or $label.TextTrimming -ne [Windows.TextTrimming]::CharacterEllipsis -or $label.ActualHeight -gt $label.Parent.ActualHeight){throw 'A plan step lost its size, weight or clipping protection.'}
   $markerCanvas=$label.Parent.Children[0]
   if($markerCanvas -isnot [Windows.Controls.Grid] -or $markerCanvas.ActualWidth -ne 16 -or $markerCanvas.ActualHeight -ne 16 -or $markerCanvas.Children.Count -ne 1){throw 'A plan marker lost its 16 by 16 canvas.'}
   $marker=$markerCanvas.Children[0]
   $markerCenter=$marker.TranslatePoint([Windows.Point]::new(0,$marker.ActualHeight/2),$label.Parent).Y
   $labelCenter=$label.TranslatePoint([Windows.Point]::new(0,$label.ActualHeight/2),$label.Parent).Y
   if([Math]::Abs($markerCenter-$labelCenter) -gt 0.5 -or $marker.ActualWidth -ne 14 -or $marker.ActualHeight -ne 14){throw 'A plan marker is not centered or changed size.'}
   Update-ConditionalHint $label
   if($PreviewPlanLongSteps -and ($label.ToolTip -isnot [Windows.Controls.ToolTip] -or [string]$label.ToolTip.Content -cne [string]$label.Text)){throw 'A long plan step lost its full hover hint.'}
   foreach($sibling in $label.Parent.Children){
    if($sibling -is [Windows.Controls.Button]){
     $labelRight=$label.TranslatePoint([Windows.Point]::new($label.ActualWidth,0),$label.Parent).X
     $buttonLeft=$sibling.TranslatePoint([Windows.Point]::new(0,0),$label.Parent).X
     if(($buttonLeft-$labelRight) -lt 5.5){throw 'The plan title is too close to its agent count.'}
     $count=$sibling.Content.Children[0]
     if($count.Tag -cne 'related-agent-count' -or $count.FontSize -ge $label.FontSize -or $count.Foreground.Color -ne (Brush $script:palette.Secondary).Color){throw 'The plan agent count must be smaller and use the secondary text color.'}
     $countCenter=$count.TranslatePoint([Windows.Point]::new(0,$count.ActualHeight/2),$label.Parent).Y
     if([Math]::Abs($countCenter-$markerCenter) -gt 0.5){throw 'The plan agent count is not vertically aligned with its marker.'}
    }
   }
  }
  function Find-PlanPreviewElement($parent,[string]$id) {
   if($parent -is [Windows.FrameworkElement] -and [Windows.Automation.AutomationProperties]::GetAutomationId($parent) -ceq $id){return $parent}
   for($index=0;$index -lt [Windows.Media.VisualTreeHelper]::GetChildrenCount($parent);$index++){$found=Find-PlanPreviewElement ([Windows.Media.VisualTreeHelper]::GetChild($parent,$index)) $id;if($null -ne $found){return $found}}
   return $null
  }
  $parentActivity=Find-PlanPreviewElement $tasksPanel 'related-parent-activity'
  $activityIndicator=Find-PlanPreviewElement $tasksPanel 'task-activity-indicator'
  $stepLeft=$labels[0].TranslatePoint([Windows.Point]::new(0,0),$tasksPanel).X
  if($null -eq $parentActivity -or [Math]::Abs($parentActivity.TranslatePoint([Windows.Point]::new(0,0),$tasksPanel).X-$stepLeft) -gt 0.5){throw 'The task activity is not aligned with the plan title.'}
  $markerCanvas=$labels[0].Parent.Children[0]
  if($null -eq $activityIndicator -or $activityIndicator.ActualWidth -ne 16 -or $activityIndicator.ActualHeight -ne 16 -or [Math]::Abs($activityIndicator.TranslatePoint([Windows.Point]::new(0,0),$tasksPanel).X-$markerCanvas.TranslatePoint([Windows.Point]::new(0,0),$tasksPanel).X) -gt 0.5){throw 'The task activity and plan markers do not share a 16 by 16 column.'}
  if($PreviewRelatedAgentsExpanded){
   $agentName=Find-PlanPreviewElement $tasksPanel 'related-agent-name'
   $agentAction=Find-PlanPreviewElement $tasksPanel 'related-agent-action'
   if($null -eq $agentName -or $null -eq $agentAction -or [Math]::Abs($agentName.TranslatePoint([Windows.Point]::new(0,0),$tasksPanel).X-$stepLeft) -gt 0.5){throw 'The agent name is not aligned with the plan title.'}
   $expectedColor=$script:palette.Primary
   if($agentName.FontWeight -ne [Windows.FontWeights]::SemiBold -or $agentName.Text.EndsWith(':') -or $agentName.Foreground.Color -ne (Brush $expectedColor).Color -or $agentAction.Foreground.Color -ne (Brush $script:palette.Activity).Color){throw 'The agent name or secondary action style changed.'}
   if(-not $PreviewPlanNoActiveStep){
    if($agentName.Foreground.Color -ne $labels[1].Foreground.Color){throw 'The agent name does not match the active plan title color.'}
    $agentList=Find-PlanPreviewElement $tasksPanel 'related-agent-actions'
    if($agentList -isnot [Windows.Controls.StackPanel] -or $agentList.Children.Count -eq 0){throw 'The expanded plan agent list is missing or has a nested scroll.'}
    $agentRows=$agentList.Children;$firstName=$agentRows[0].Children[0];$lastName=$agentRows[$agentRows.Count-1].Children[0]
    $beforeGap=$firstName.TranslatePoint([Windows.Point]::new(0,0),$tasksPanel).Y-$labels[1].TranslatePoint([Windows.Point]::new(0,$labels[1].ActualHeight),$tasksPanel).Y
    $afterGap=$labels[2].TranslatePoint([Windows.Point]::new(0,0),$tasksPanel).Y-$lastName.TranslatePoint([Windows.Point]::new(0,$lastName.ActualHeight),$tasksPanel).Y
    if($agentList.Margin.Top -ne 0 -or $agentList.Margin.Bottom -ne 5 -or [Math]::Abs(($afterGap-$beforeGap)-5) -gt 0.5){throw 'The expanded plan agent list is not closer to its own step than to the next step.'}
    Write-Output ('Expanded plan agent gaps: before='+[Math]::Round($beforeGap,2)+' px; after='+[Math]::Round($afterGap,2)+' px.')
   }else{
    $agentList=Find-PlanPreviewElement $tasksPanel 'related-agent-actions'
    if($agentList -isnot [Windows.Controls.StackPanel] -or $agentList.Margin.Top -ne 0 -or $agentList.Margin.Bottom -ne 5 -or $agentList.Parent.Margin.Top -ne 5){throw 'Agent spacing changed when there is no active plan step.'}
   }
  }
  function Find-PlanPreviewScroll($parent) {
   if($parent -is [Windows.Controls.ScrollViewer] -and [Windows.Automation.AutomationProperties]::GetAutomationId($parent) -ceq 'plan-steps-scroll'){return $parent}
   for($index=0;$index -lt [Windows.Media.VisualTreeHelper]::GetChildrenCount($parent);$index++){$found=Find-PlanPreviewScroll ([Windows.Media.VisualTreeHelper]::GetChild($parent,$index));if($null -ne $found){return $found}}
   return $null
  }
  $planScroll=Find-PlanPreviewScroll $tasksPanel
  if($null -eq $planScroll){throw 'The plan scroll container is missing.'}
  if($planScroll.ScrollableHeight -gt 0.5 -and $planScroll.ComputedVerticalScrollBarVisibility -ne [Windows.Visibility]::Visible){throw 'An overflowing plan did not show its vertical scrollbar.'}
  if($planScroll.ScrollableHeight -le 0.5 -and $planScroll.ComputedVerticalScrollBarVisibility -eq [Windows.Visibility]::Visible){throw 'A fitting plan showed an unnecessary vertical scrollbar.'}
  if($PreviewRelatedAgentsExpanded -and -not $PreviewPlanNoActiveStep){
   $originalOffset=$planScroll.VerticalOffset
   if($planScroll.ScrollableHeight -le 0){throw 'The expanded plan did not expose its overflow.'}
   $planScroll.ScrollToTop();$window.UpdateLayout()
   $firstTop=$labels[0].TranslatePoint([Windows.Point]::new(0,0),$planScroll).Y
   if($firstTop -lt -0.5 -or ($firstTop+$labels[0].ActualHeight) -gt ($planScroll.ViewportHeight+0.5)){throw 'The completed step cannot be reached at the top of the plan.'}
   $planScroll.ScrollToBottom();$window.UpdateLayout()
   $planBar=$planScroll.Template.FindName('PART_VerticalScrollBar',$planScroll)
   if($null -eq $planBar -or $planBar.Visibility -ne [Windows.Visibility]::Visible -or [Math]::Abs($planBar.Value-$planBar.Maximum) -gt 0.5){throw 'The plan scrollbar does not indicate the bottom scroll position.'}
   $lastTop=$labels[$labels.Count-1].TranslatePoint([Windows.Point]::new(0,0),$planScroll).Y
   if($lastTop -lt -0.5 -or ($lastTop+$labels[$labels.Count-1].ActualHeight) -gt ($planScroll.ViewportHeight+0.5)){throw 'The pending step cannot be reached at the bottom of the plan.'}
   $beforeWheel=$planScroll.VerticalOffset
   $wheel=[Windows.Input.MouseWheelEventArgs]::new([Windows.Input.Mouse]::PrimaryDevice,0,120);$wheel.RoutedEvent=[Windows.UIElement]::MouseWheelEvent
   $planScroll.RaiseEvent($wheel);$window.UpdateLayout()
   if($planScroll.VerticalOffset -ge $beforeWheel){throw 'Mouse-wheel navigation did not move toward the completed step.'}
   if($PreviewPlanScrollBottom){$planScroll.ScrollToBottom()}else{$planScroll.ScrollToVerticalOffset($originalOffset)};$window.UpdateLayout()
  }
  Write-Output 'Plan steps: completed, active and pending titles, truncation, hints and agent count verified.'
 }
 if($PreviewCompactPendingSourceUiTest){
  $fixtureTasks=@($script:lastAllTasks|Where-Object {$null -ne $_})
  $fixtureCodex=@($fixtureTasks|Where-Object {[string](Prop $_ 'Provider' '') -ceq 'codex'}).Count
  $fixtureClaude=@($fixtureTasks|Where-Object {[string](Prop $_ 'Provider' '') -ceq 'claude'}).Count
  $fixtureVisible=@(Compact-VisibleTasks $fixtureTasks).Count
  Write-PreviewWorkerStage ('fixture-count codex='+$fixtureCodex+' claude='+$fixtureClaude+' visible='+$fixtureVisible+' dots='+$compactDotsPanel.Children.Count)
  if($compactDotsPanel.Children.Count -ne 2){throw 'The synthetic source fixture did not create two compact task dots.'}
  $initialId=[string]$script:compactTaskId
  $other=@($compactDotsPanel.Children|Where-Object {[string]$_.Tag -cne $initialId})
  if($other.Count -ne 1){throw 'The synthetic compact selection is ambiguous.'}
  $otherId=[string]$other[0].Tag
  $script:sourceFixtureEntered.Reset();$script:sourceFixtureRelease.Reset()
  Write-PreviewWorkerStage 'block-enqueue-before';[void]$script:sourceMailbox.Enqueue('fixture-block','','',$script:compactSelectionRevision);Write-PreviewWorkerStage 'block-enqueue-after'
  Write-PreviewWorkerStage 'block-wait-before';if(-not $script:sourceFixtureEntered.Wait(5000)){throw 'The synthetic source collection did not block.'};Write-PreviewWorkerStage 'block-wait-after'
  try{
   function Find-CompactTaskTitle($parent){
    if($parent -is [Windows.Controls.TextBlock] -and [Windows.Automation.AutomationProperties]::GetAutomationId($parent) -ceq 'task-title'){return $parent}
    for($index=0;$index -lt [Windows.Media.VisualTreeHelper]::GetChildrenCount($parent);$index++){$found=Find-CompactTaskTitle ([Windows.Media.VisualTreeHelper]::GetChild($parent,$index));if($null -ne $found){return $found}}
    return $null
   }
   $previousTitle=Find-CompactTaskTitle $compactTasksPanel
   $target=@($script:lastAllTasks|Where-Object {[string]$_.Id -ceq $otherId})
   if($null -eq $previousTitle -or $target.Count -ne 1){throw 'The synthetic compact task title is unavailable.'}
   $priorText=[string]$previousTitle.Text;$expectedText=Localized-TaskTitle $target[0] -BaseOnly
   if($priorText -ceq $expectedText){throw 'The two synthetic compact titles must be distinct.'}
   $priorOrigin=$previousTitle.TranslatePoint([Windows.Point]::new(0,0),$window);$priorWidth=$previousTitle.ActualWidth;$priorHeight=$previousTitle.ActualHeight
   $captureWidth=[Math]::Max(1,[int][Math]::Ceiling($window.ActualWidth));$captureHeight=[Math]::Max(1,[int][Math]::Ceiling($window.ActualHeight))
   Write-PreviewWorkerStage 'capture-before-start';$beforeBitmap=[Windows.Media.Imaging.RenderTargetBitmap]::new($captureWidth,$captureHeight,96,96,[Windows.Media.PixelFormats]::Pbgra32);$beforeBitmap.Render($window);Write-PreviewWorkerStage 'capture-before-finish'
   $watch=[Diagnostics.Stopwatch]::StartNew()
   $other[0].RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Button]::ClickEvent));$window.UpdateLayout()
   $currentTitle=Find-CompactTaskTitle $compactTasksPanel
   Write-PreviewWorkerStage 'capture-after-start';$afterBitmap=[Windows.Media.Imaging.RenderTargetBitmap]::new($captureWidth,$captureHeight,96,96,[Windows.Media.PixelFormats]::Pbgra32);$afterBitmap.Render($window);Write-PreviewWorkerStage 'capture-after-finish'
   $watch.Stop()
   if($null -eq $currentTitle -or [string]$currentTitle.Text -cne $expectedText -or $script:compactTaskId -cne $otherId -or $script:sourceFixtureRelease.IsSet -or $watch.ElapsedMilliseconds -ge 250){throw 'The compact task did not visually switch while source collection was blocked.'}
   $currentOrigin=$currentTitle.TranslatePoint([Windows.Point]::new(0,0),$window)
   $left=[Math]::Max(0,[int][Math]::Floor([Math]::Min($priorOrigin.X,$currentOrigin.X)))
   $top=[Math]::Max(0,[int][Math]::Floor([Math]::Min($priorOrigin.Y,$currentOrigin.Y)))
   $right=[Math]::Min($captureWidth,[int][Math]::Ceiling([Math]::Max($priorOrigin.X+$priorWidth,$currentOrigin.X+$currentTitle.ActualWidth)))
   $bottom=[Math]::Min($captureHeight,[int][Math]::Ceiling([Math]::Max($priorOrigin.Y+$priorHeight,$currentOrigin.Y+$currentTitle.ActualHeight)))
   $rect=[Windows.Int32Rect]::new($left,$top,($right-$left),($bottom-$top));$stride=$rect.Width*4
   $beforePixels=[byte[]]::new($stride*$rect.Height);$afterPixels=[byte[]]::new($stride*$rect.Height)
   $beforeBitmap.CopyPixels($rect,$beforePixels,$stride,0);$afterBitmap.CopyPixels($rect,$afterPixels,$stride,0)
   $pixelsChanged=$false;for($pixel=0;$pixel -lt $beforePixels.Length;$pixel++){if($beforePixels[$pixel] -ne $afterPixels[$pixel]){$pixelsChanged=$true;break}}
   if(-not $pixelsChanged -or $script:sourceFixtureRelease.IsSet){throw 'The compact task title did not change in the rendered frame while collection was blocked.'}
   foreach($entry in @(@($beforeBitmap,'pending-before.png'),@($afterBitmap,'pending-after.png'))){
    $encoder=New-Object Windows.Media.Imaging.PngBitmapEncoder;$encoder.Frames.Add([Windows.Media.Imaging.BitmapFrame]::Create($entry[0]))
    $output=[IO.File]::Create((Join-Path $PreviewSourceFixtureRoot $entry[1]));try{$encoder.Save($output)}finally{$output.Dispose()}
   }
   Apply-Language 'en' $false
   if($script:compactTaskId -cne $otherId){throw 'Changing settings lost the compact selection during a pending source collection.'}
   $expectedGeneration=$script:sourceMailbox.Generation
  }finally{$script:sourceFixtureRelease.Set()}
  Wait-PreviewSource $expectedGeneration;$window.UpdateLayout()
  if($script:compactTaskId -cne $otherId -or $script:sourceMailbox.MaxConcurrent -ne 1 -or $script:sourceSnapshotGeneration -ne $expectedGeneration){throw 'A stale source snapshot, overlapping collection or lost compact selection was observed.'}
  if($null -eq $script:diagnosticRuntime -or $script:diagnosticError){throw 'The synthetic background diagnostics did not remain available.'}
  Write-Output ('Pending source UI: compact click and rendered title switch '+$watch.ElapsedMilliseconds+' ms; settings generation, selection and single collector verified.')
 }
 if($PreviewAgentCountUiTest){
  # This fixture drives Update-View explicitly. An overdue timer tick would
  # recreate the original synthetic plan during the scripted transition.
  $timer.Stop()
  function Collect-PreviewAgentCountText($parent,$collector){
   if($parent -is [Windows.Controls.TextBlock] -and $parent.IsVisible){$collector.Add($parent)}
   for($index=0;$index -lt [Windows.Media.VisualTreeHelper]::GetChildrenCount($parent);$index++){
    Collect-PreviewAgentCountText ([Windows.Media.VisualTreeHelper]::GetChild($parent,$index)) $collector
   }
  }
  $previewParent=@($script:lastAllTasks|Where-Object {[string](Prop $_ 'Id' '') -ceq '10000000-0000-0000-0000-000000000001'})
  if($previewParent.Count -ne 1 -or [int](Prop $previewParent[0] 'RelatedAgentCount' 0) -ne $PreviewRelatedAgentCount){throw 'Synthetic agent count did not reach the rendered task.'}
  $previewTexts=New-Object 'Collections.Generic.List[object]'
  $previewSurface=if($CompactMode){$compactTasksPanel}else{$tasksPanel}
  Collect-PreviewAgentCountText $previewSurface $previewTexts
  $suffix=Localized-TaskTitle $previewParent[0] -SuffixOnly
  if($PreviewRelatedAgentCount -eq 0){
   $previewMode=if($CompactMode){'compact'}else{'expanded'}
   $previewButtonKey=$previewMode+'|'+[string]$previewParent[0].Id
   if($suffix -or $script:relatedAgentButtons.ContainsKey($previewButtonKey) -or
      @($previewTexts|Where-Object {$_.Tag -ceq 'related-agent-count' -or $_.Text -match '(?i)(?:^|\D)0\s+(?:agents?|агент(?:а|ов)?)'}).Count -gt 0){
    throw 'An agent-count label was displayed for zero agents.'
   }
  }else{
   $expected=if($CompactMode){$suffix}elseif(Related-AgentCountAtStep $previewParent[0]){Related-AgentActionText $previewParent[0]}else{$suffix}
   if(-not $expected -or @($previewTexts|Where-Object {$_.Text.Contains($expected)}).Count -eq 0){throw 'The current synthetic agent count was not visible.'}
  }
  function Find-CountPreviewElement($parent,[string]$id){
   if($parent -is [Windows.FrameworkElement] -and [Windows.Automation.AutomationProperties]::GetAutomationId($parent) -ceq $id){return $parent}
   for($index=0;$index -lt [Windows.Media.VisualTreeHelper]::GetChildrenCount($parent);$index++){
    $found=Find-CountPreviewElement ([Windows.Media.VisualTreeHelper]::GetChild($parent,$index)) $id
    if($null -ne $found){return $found}
   }
   return $null
  }
  function Find-CountProgressBar($parent){
   if($parent -is [Windows.Controls.ProgressBar]){return $parent}
   for($index=0;$index -lt [Windows.Media.VisualTreeHelper]::GetChildrenCount($parent);$index++){
    $found=Find-CountProgressBar ([Windows.Media.VisualTreeHelper]::GetChild($parent,$index))
    if($null -ne $found){return $found}
   }
   return $null
  }
  $hasPlan=@(Prop $previewParent[0] 'Steps' @()).Count -gt 0
  if(-not $CompactMode -and ($hasPlan -or
     -not $PreviewRelatedAgentsExpanded -or $PreviewRelatedAgentCount -eq 0)){
   $parentActivity=Find-CountPreviewElement $previewSurface 'related-parent-activity'
   $progressBar=Find-CountProgressBar $previewSurface
   if($null -eq $parentActivity -or $null -eq $progressBar){throw 'The synthetic task activity or progress is missing.'}
   $activityBottom=$parentActivity.TranslatePoint([Windows.Point]::new(0,$parentActivity.ActualHeight),$previewSurface).Y
   $progressTop=$progressBar.TranslatePoint([Windows.Point]::new(0,0),$previewSurface).Y
   if([Math]::Abs(($progressTop-$activityBottom)-14) -gt 1){throw 'Task activity and progress spacing changed with agent count.'}
  }
  if(-not $CompactMode -and $PreviewRelatedAgentsExpanded -and $PreviewRelatedAgentCount -gt 0){
   $agentList=Find-CountPreviewElement $previewSurface 'related-agent-actions'
   if($hasPlan){
    $agentScroll=Find-CountPreviewElement $previewSurface 'plan-steps-scroll'
    if($agentScroll -isnot [Windows.Controls.ScrollViewer] -or $agentList -isnot [Windows.Controls.StackPanel] -or
       $agentList.Children.Count -ne $PreviewRelatedAgentCount){throw 'Agents in a plan must share its existing scroll viewport.'}
    $agentRows=$agentList.Children
   }else{
    if($agentList -isnot [Windows.Controls.ScrollViewer]){throw 'Agents without an active step lost their separate scroll viewport.'}
    $agentScroll=$agentList;$agentRows=$agentList.Content.Children
   }
   if($PreviewRelatedAgentCount -gt 5){
     $originalOffset=$agentScroll.VerticalOffset
     $agentScroll.ScrollToTop();$window.UpdateLayout()
     $viewport=$agentScroll.Template.FindName('PART_ScrollContentPresenter',$agentScroll)
     $lastAgent=$agentRows[$agentRows.Count-1]
     if($null -eq $viewport){throw 'The shared plan viewport is missing.'}
     $point=$lastAgent.TranslatePoint([Windows.Point]::new(0,0),$viewport)
     $agentOffset=[Math]::Max(0,$point.Y+$lastAgent.ActualHeight-$viewport.ActualHeight)
     $agentScroll.ScrollToVerticalOffset($agentOffset);$window.UpdateLayout()
     $point=$lastAgent.TranslatePoint([Windows.Point]::new(0,0),$viewport)
     if($point.Y -lt -0.5 -or $point.Y+$lastAgent.ActualHeight -gt $viewport.ActualHeight+0.5){throw 'The last agent cannot be reached through the shared plan scrollbar.'}
     if($agentScroll.ScrollableHeight -gt 0.5){
      $agentScroll.ScrollToBottom();$window.UpdateLayout();$bottomOffset=$agentScroll.VerticalOffset
      $wheel=[Windows.Input.MouseWheelEventArgs]::new([Windows.Input.Mouse]::PrimaryDevice,0,120);$wheel.RoutedEvent=[Windows.UIElement]::MouseWheelEvent
      $agentScroll.RaiseEvent($wheel);$window.UpdateLayout()
      if($agentScroll.VerticalOffset -ge $bottomOffset){throw 'The agent scrollbar did not respond to the mouse wheel.'}
      $agentScroll.ScrollToBottom();$window.UpdateLayout()
     }
     $bottomOffset=$agentScroll.VerticalOffset
     $firstAgent=@(Prop $previewParent[0] 'RelatedAgents' @())[0]
     $previousActivity=[string](Prop $firstAgent 'AgentLastActivity' '')
     $firstAgent.AgentLastActivity=$previousActivity+' updated'
     Render-CurrentTasks $script:lastTasks $script:lastAllTasks
     Render-CurrentTasks $script:lastTasks $script:lastAllTasks
     $window.Dispatcher.Invoke([Action]{},[Windows.Threading.DispatcherPriority]::ApplicationIdle);$window.UpdateLayout()
     $scrollId=if($hasPlan){'plan-steps-scroll'}else{'related-agent-actions'}
     $agentScroll=Find-CountPreviewElement $previewSurface $scrollId
     if($null -eq $agentScroll -or [Math]::Abs($agentScroll.VerticalOffset-$bottomOffset) -gt 0.5){throw 'The agent scroll position was lost when activity refreshed.'}
     Set-CompactMode $true
     Render-CurrentTasks $script:lastTasks $script:lastAllTasks
     Set-CompactMode $false
     $window.Dispatcher.Invoke([Action]{},[Windows.Threading.DispatcherPriority]::ApplicationIdle);$window.UpdateLayout()
     $agentScroll=Find-CountPreviewElement $previewSurface $scrollId
     if($null -eq $agentScroll -or [Math]::Abs($agentScroll.VerticalOffset-$bottomOffset) -gt 0.5){throw 'The agent scroll position was lost while the full view was hidden.'}
     $firstAgent.AgentLastActivity=$previousActivity
     Render-CurrentTasks $script:lastTasks $script:lastAllTasks
     $window.Dispatcher.Invoke([Action]{},[Windows.Threading.DispatcherPriority]::ApplicationIdle);$window.UpdateLayout()
     $agentScroll=Find-CountPreviewElement $previewSurface $scrollId
     $beforeView=$agentScroll;$previousLongActivity=[bool]$PreviewRelatedAgentsLongActivity
     $PreviewRelatedAgentsLongActivity=-not $previousLongActivity
     Update-View
     $window.Dispatcher.Invoke([Action]{},[Windows.Threading.DispatcherPriority]::ApplicationIdle);$window.UpdateLayout()
     $agentScroll=Find-CountPreviewElement $previewSurface $scrollId
     if($null -eq $agentScroll -or [Object]::ReferenceEquals($agentScroll,$beforeView) -or
        [Math]::Abs($agentScroll.VerticalOffset-$bottomOffset) -gt 0.5){throw 'The agent scroll position was lost during a source view update.'}
     $PreviewRelatedAgentsLongActivity=$previousLongActivity
     Update-View
     $window.Dispatcher.Invoke([Action]{},[Windows.Threading.DispatcherPriority]::ApplicationIdle);$window.UpdateLayout()
     $agentScroll=Find-CountPreviewElement $previewSurface $scrollId
     $previewParent=@($script:lastAllTasks|Where-Object {[string](Prop $_ 'Id' '') -ceq '10000000-0000-0000-0000-000000000001'})
     $agentScroll.ScrollToVerticalOffset($originalOffset);$window.UpdateLayout()
   }
  }
  if($PreviewAgentCountWarningIndex -ge 0){
   if($null -eq $script:diagnosticRuntime){throw 'The synthetic agent warning is unavailable.'}
   $atActiveStep=Related-AgentCountAtStep $previewParent[0]
   $scrollId=if($hasPlan){'plan-steps-scroll'}else{'related-agent-actions'}
   $warningAgent=@(Prop $previewParent[0] 'RelatedAgents' @())[$PreviewAgentCountWarningIndex]
   $warningKey='codex:'+[string](Prop $warningAgent 'Id' '')
   $script:diagnosticRuntime.LoopStates[$warningKey]=[PSCustomObject]@{Warning=$true;Dismissed=$false;Threshold=5;WindowMinutes=10;VerifiedSource=$false;WarningId='preview-agent-warning'}
   $agentScroll=Find-CountPreviewElement $previewSurface $scrollId
   if($agentScroll -isnot [Windows.Controls.ScrollViewer]){throw 'The agent viewport is missing.'}
   $agentScroll.ScrollToTop();$window.UpdateLayout()
   Render-CurrentTasks $script:lastTasks $script:lastAllTasks
   $window.Dispatcher.Invoke([Action]{},[Windows.Threading.DispatcherPriority]::ApplicationIdle);$window.UpdateLayout()
   $agentScroll=Find-CountPreviewElement $previewSurface $scrollId
   $agentList=Find-CountPreviewElement $previewSurface 'related-agent-actions'
   if($agentScroll -isnot [Windows.Controls.ScrollViewer]){throw 'The agent viewport was not restored.'}
   if($hasPlan){
    if($agentList -isnot [Windows.Controls.StackPanel]){throw 'The shared plan agent list was not restored.'}
    $agentRows=$agentList.Children
   }else{
    if($agentList -isnot [Windows.Controls.ScrollViewer]){throw 'The separate agent viewport was not restored.'}
    $agentRows=$agentList.Content.Children
   }
   $viewport=$agentScroll.Template.FindName('PART_ScrollContentPresenter',$agentScroll)
   $warningRow=$agentRows[$PreviewAgentCountWarningIndex]
   $warningIcons=@($warningRow.Children|Where-Object {[Windows.Automation.AutomationProperties]::GetAutomationId($_) -ceq 'related-agent-loop-icon'})
   if($null -eq $viewport -or $warningIcons.Count -ne 1){throw 'The synthetic agent warning is missing from its row.'}
   $point=$warningRow.TranslatePoint([Windows.Point]::new(0,0),$viewport)
   if($point.Y -lt -0.5 -or $point.Y+$warningRow.ActualHeight -gt $viewport.ActualHeight+0.5){throw 'The agent warning was clipped by the shared plan viewport.'}
   if($atActiveStep){
    $steps=@(Prop $previewParent[0] 'Steps' @());$activeIndex=-1
    for($index=0;$index -lt $steps.Count;$index++){if([string](Prop $steps[$index] 'status' '') -eq 'active'){$activeIndex=$index;break}}
    if($activeIndex -lt 0){throw 'The synthetic active step is missing.'}
    $agentScroll.ScrollToVerticalOffset([double]($activeIndex*22));$window.UpdateLayout()
    $stageTexts=New-Object 'Collections.Generic.List[object]';Collect-PreviewAgentCountText $previewSurface $stageTexts
    $activeTitle=[string](Prop $steps[$activeIndex] 'title' '')
    $activeLabels=@($stageTexts|Where-Object {[Windows.Automation.AutomationProperties]::GetAutomationId($_) -ceq 'plan-step-title' -and $_.Text -ceq $activeTitle})
    if($activeLabels.Count -ne 1){throw 'The active step cannot be found after scrolling.'}
    $stagePoint=$activeLabels[0].TranslatePoint([Windows.Point]::new(0,0),$viewport)
    if($stagePoint.Y -lt -0.5 -or $stagePoint.Y+$activeLabels[0].ActualHeight -gt $viewport.ActualHeight+0.5){throw 'The active step cannot be reached after the agent warning.'}
   }
   if($PreviewAgentCountWarningIndex -eq 0 -and $PreviewRelatedAgentCount -gt 5){
    $secondAgent=@(Prop $previewParent[0] 'RelatedAgents' @())[$PreviewRelatedAgentCount-1]
    $secondKey='codex:'+[string](Prop $secondAgent 'Id' '')
    $transitionSteps=@(Prop $previewParent[0] 'Steps' @());$oldActive=-1;$nextActive=-1
    for($index=0;$index -lt $transitionSteps.Count;$index++){
     if([string](Prop $transitionSteps[$index] 'status' '') -eq 'active'){$oldActive=$index}
     elseif($nextActive -lt 0 -and [string](Prop $transitionSteps[$index] 'status' '') -eq 'pending'){$nextActive=$index}
    }
    if($nextActive -lt 0){throw 'The synthetic next step is unavailable.'}
    if($oldActive -ge 0){$transitionSteps[$oldActive].status='done'}
    $transitionSteps[$nextActive].status='active'
    if(-not (Related-AgentCountAtStep $previewParent[0])){throw 'The synthetic transition did not activate exactly one plan step.'}
    $script:diagnosticRuntime.LoopStates[$secondKey]=[PSCustomObject]@{Warning=$true;Dismissed=$false;Threshold=5;WindowMinutes=10;VerifiedSource=$false;WarningId='preview-second-warning'}
    Render-CurrentTasks $script:lastTasks $script:lastAllTasks
    $window.Dispatcher.Invoke([Action]{},[Windows.Threading.DispatcherPriority]::ApplicationIdle);$window.UpdateLayout()
    $agentScroll=Find-CountPreviewElement $previewSurface 'plan-steps-scroll'
    $agentList=Find-CountPreviewElement $previewSurface 'related-agent-actions'
    if($agentScroll -isnot [Windows.Controls.ScrollViewer] -or $agentList -isnot [Windows.Controls.StackPanel]){
     $rendered=@($script:lastTasks|Where-Object {[string](Prop $_ 'Id' '') -ceq [string](Prop $previewParent[0] 'Id' '')})
     $states=@(Prop $previewParent[0] 'Steps' @()|ForEach-Object {[string](Prop $_ 'status' '')}) -join ','
     $renderedStates=if($rendered.Count -eq 1){@(Prop $rendered[0] 'Steps' @()|ForEach-Object {[string](Prop $_ 'status' '')}) -join ','}else{'missing'}
     $listType=if($null -ne $agentList){$agentList.GetType().Name}else{'missing'}
     $scrollType=if($null -ne $agentScroll){$agentScroll.GetType().Name}else{'missing'}
     throw "The active-step agent viewport is missing after a warning transition: preview=$states, rendered=$renderedStates, previewAtStep=$(Related-AgentCountAtStep $previewParent[0]), renderedAtStep=$(if($rendered.Count -eq 1){Related-AgentCountAtStep $rendered[0]}), scroll=$scrollType, list=$listType."
    }
    $agentRows=$agentList.Children
    $viewport=$agentScroll.Template.FindName('PART_ScrollContentPresenter',$agentScroll)
    $secondRow=$agentRows[$agentRows.Count-1];$point=$secondRow.TranslatePoint([Windows.Point]::new(0,0),$viewport)
    if($point.Y -lt -0.5 -or $point.Y+$secondRow.ActualHeight -gt $viewport.ActualHeight+0.5){throw 'A new second agent warning was not brought into view.'}
    [void]$script:diagnosticRuntime.LoopStates.Remove($secondKey)
    $transitionSteps[$nextActive].status='pending'
    if($oldActive -ge 0){$transitionSteps[$oldActive].status='active'}
    Render-CurrentTasks $script:lastTasks $script:lastAllTasks
    $window.Dispatcher.Invoke([Action]{},[Windows.Threading.DispatcherPriority]::ApplicationIdle);$window.UpdateLayout()
    $agentScroll=Find-CountPreviewElement $previewSurface $scrollId
   }
   $agentScroll.ScrollToTop();$window.UpdateLayout();$manualOffset=$agentScroll.VerticalOffset
   Render-CurrentTasks $script:lastTasks $script:lastAllTasks
   $window.Dispatcher.Invoke([Action]{},[Windows.Threading.DispatcherPriority]::ApplicationIdle);$window.UpdateLayout()
   $agentScroll=Find-CountPreviewElement $previewSurface $scrollId
   if([Math]::Abs($agentScroll.VerticalOffset-$manualOffset) -gt 0.5){throw 'A repeated warning overrode the manual scroll position.'}
   [void]$script:diagnosticRuntime.LoopStates.Remove($warningKey)
   Render-CurrentTasks $script:lastTasks $script:lastAllTasks
   $window.Dispatcher.Invoke([Action]{},[Windows.Threading.DispatcherPriority]::ApplicationIdle);$window.UpdateLayout()
   $agentScroll=Find-CountPreviewElement $previewSurface $scrollId
   if([Math]::Abs($agentScroll.VerticalOffset-$manualOffset) -gt 0.5){throw 'A resolved warning changed the manual scroll position.'}
   if($PreviewAgentCountWarningIndex -gt 5){
    $agentScroll.ScrollToVerticalOffset([Math]::Min(22,$agentScroll.ScrollableHeight));$window.UpdateLayout()
    $beforeTransient=$agentScroll.VerticalOffset
    $script:diagnosticRuntime.LoopStates[$warningKey]=[PSCustomObject]@{Warning=$true;Dismissed=$false;Threshold=5;WindowMinutes=10;VerifiedSource=$false;WarningId='preview-transient-warning'}
    Render-CurrentTasks $script:lastTasks $script:lastAllTasks
    [void]$script:diagnosticRuntime.LoopStates.Remove($warningKey)
    Render-CurrentTasks $script:lastTasks $script:lastAllTasks
    $window.Dispatcher.Invoke([Action]{},[Windows.Threading.DispatcherPriority]::ApplicationIdle);$window.UpdateLayout()
    $agentScroll=Find-CountPreviewElement $previewSurface $scrollId
    if([Math]::Abs($agentScroll.VerticalOffset-$beforeTransient) -gt 0.5){throw 'A warning resolved before layout changed the manual scroll position.'}
   }
   Write-Output ('Hosted agent warning viewport: index='+$PreviewAgentCountWarningIndex+'; visibility and manual scroll verified.')
  }
  if($PreviewSharedScrollUiTest){
   function Find-ContainingPlanScroll($element){
    $parent=$element
    while($null -ne $parent){
     if($parent -is [Windows.Controls.ScrollViewer] -and [Windows.Automation.AutomationProperties]::GetAutomationId($parent) -ceq 'plan-steps-scroll'){return $parent}
     $parent=[Windows.Media.VisualTreeHelper]::GetParent($parent)
    }
    return $null
   }
   $previewParent=@($script:lastAllTasks|Where-Object {[string](Prop $_ 'Id' '') -ceq '10000000-0000-0000-0000-000000000001'})
   if($previewParent.Count -ne 1){throw 'The shared-scroll task disappeared.'}
   $id=[string]$previewParent[0].Id;$buttonKey='expanded|'+$id
   $planScroll=Find-CountPreviewElement $previewSurface 'plan-steps-scroll'
   $agentList=Find-CountPreviewElement $previewSurface 'related-agent-actions'
   $button=$script:relatedAgentButtons[$buttonKey]
   $progressBar=Find-CountProgressBar $previewSurface
   if($planScroll -isnot [Windows.Controls.ScrollViewer] -or $agentList -isnot [Windows.Controls.StackPanel] -or
      -not [Object]::ReferenceEquals((Find-ContainingPlanScroll $agentList),$planScroll) -or
      $null -eq $button -or $null -ne (Find-ContainingPlanScroll $button) -or $null -eq $progressBar -or
      $script:relatedScrollViewers.ContainsKey($id)){throw 'Paused-plan agents and steps are not in one viewport below the title count.'}
   if($planScroll.ScrollableHeight -le 0.5 -or $planScroll.ComputedVerticalScrollBarVisibility -ne [Windows.Visibility]::Visible){throw 'The shared overflow scrollbar is not visible.'}
   $planScroll.ScrollToTop();$window.UpdateLayout()
   $progressBottom=$progressBar.TranslatePoint([Windows.Point]::new(0,$progressBar.ActualHeight),$previewSurface).Y
   $agentTop=$agentList.TranslatePoint([Windows.Point]::new(0,0),$previewSurface).Y
   if($agentTop -le $progressBottom){throw 'The agents are not below task progress.'}
   $viewport=$planScroll.Template.FindName('PART_ScrollContentPresenter',$planScroll)
   $firstAgent=$agentList.Children[0];$firstPoint=$firstAgent.TranslatePoint([Windows.Point]::new(0,0),$viewport)
   if($firstPoint.Y -lt -0.5 -or $firstPoint.Y+$firstAgent.ActualHeight -gt $viewport.ActualHeight+0.5){throw 'The first paused-plan agent is unreachable.'}
   $stepRows=@($planScroll.Content.Children|Where-Object {$_ -is [Windows.Controls.Grid]})
   if($stepRows.Count -lt 6){throw 'The long plan fixture is incomplete.'}
   $planScroll.ScrollToBottom();$window.UpdateLayout()
   $lastStep=$stepRows[$stepRows.Count-1];$lastPoint=$lastStep.TranslatePoint([Windows.Point]::new(0,0),$viewport)
   if($lastPoint.Y -lt -0.5 -or $lastPoint.Y+$lastStep.ActualHeight -gt $viewport.ActualHeight+0.5){throw 'The last paused-plan step is unreachable.'}
   $manualOffset=[Math]::Min(44,$planScroll.ScrollableHeight)
   $planScroll.ScrollToVerticalOffset($manualOffset);$window.UpdateLayout()
   Render-CurrentTasks $script:lastTasks $script:lastAllTasks
   $window.Dispatcher.Invoke([Action]{},[Windows.Threading.DispatcherPriority]::ApplicationIdle);$window.UpdateLayout()
   $planScroll=Find-CountPreviewElement $previewSurface 'plan-steps-scroll'
   if($null -eq $planScroll -or [Math]::Abs($planScroll.VerticalOffset-$manualOffset) -gt 0.5){throw 'A paused-plan refresh lost the scroll position.'}
   $allAgents=@(Prop $previewParent[0] 'RelatedAgents' @());$allAgentCount=[int]$previewParent[0].RelatedAgentCount
   $reducedCount=if($allAgents.Count -ge 12){6}else{1}
   $previewParent[0].RelatedAgents=@($allAgents|Select-Object -First $reducedCount)
   $previewParent[0].RelatedAgentCount=$reducedCount
   Render-CurrentTasks $script:lastTasks $script:lastAllTasks
   $window.Dispatcher.Invoke([Action]{},[Windows.Threading.DispatcherPriority]::ApplicationIdle);$window.UpdateLayout()
   $planScroll=Find-CountPreviewElement $previewSurface 'plan-steps-scroll'
   $button=$script:relatedAgentButtons[$buttonKey]
   $expectedCount=(Localized-TaskTitle $previewParent[0] -SuffixOnly)
   if($null -eq $planScroll -or [Math]::Abs($planScroll.VerticalOffset-[Math]::Min($manualOffset,$planScroll.ScrollableHeight)) -gt 0.5 -or
      $null -eq $button -or -not ([string]$button.Content.Children[0].Text).Contains($expectedCount)){throw 'Changing the agent count lost the scroll position or title count.'}
   $previewParent[0].RelatedAgents=$allAgents;$previewParent[0].RelatedAgentCount=$allAgentCount
   Render-CurrentTasks $script:lastTasks $script:lastAllTasks
   $window.Dispatcher.Invoke([Action]{},[Windows.Threading.DispatcherPriority]::ApplicationIdle);$window.UpdateLayout()
   $planScroll=Find-CountPreviewElement $previewSurface 'plan-steps-scroll'
   if([Math]::Abs($planScroll.VerticalOffset-$manualOffset) -gt 0.5){throw 'Restoring the agent count lost the scroll position.'}
   $savedStatus=(Get-Item Function:Related-AgentStatus).ScriptBlock
   $statusWarningKey='codex:'+[string](Prop $allAgents[$allAgents.Count-1] 'Id' '')
   try {
    Set-Item Function:Related-AgentStatus -Value {param($task) 'Fixture status'}
    Render-CurrentTasks $script:lastTasks $script:lastAllTasks
    $window.Dispatcher.Invoke([Action]{},[Windows.Threading.DispatcherPriority]::ApplicationIdle);$window.UpdateLayout()
    $planScroll=Find-CountPreviewElement $previewSurface 'plan-steps-scroll'
    $statusAgents=Find-CountPreviewElement $previewSurface 'related-agent-actions'
    $statusLabels=@($statusAgents.Parent.Children|Where-Object {$_ -is [Windows.Controls.TextBlock] -and $_.Tag -ceq 'related-agent-status'})
    if([Math]::Abs($planScroll.VerticalOffset-$manualOffset) -gt 0.5 -or
       [double]$planScroll.Tag.MinimumExtent -gt $planScroll.ExtentHeight+0.5 -or [bool]$planScroll.Tag.Pending -or
       $statusLabels.Count -ne 1 -or $planScroll.ExtentHeight -le ([double]$planScroll.Tag.MinimumExtent+1)){throw 'A status label prevented restoring the paused scroll position.'}
    if($null -eq $script:diagnosticRuntime){throw 'The status warning fixture is unavailable.'}
    $script:diagnosticRuntime.LoopStates[$statusWarningKey]=[PSCustomObject]@{Warning=$true;Dismissed=$false;Threshold=5;WindowMinutes=10;VerifiedSource=$false;WarningId='preview-status-warning'}
    Render-CurrentTasks $script:lastTasks $script:lastAllTasks
    $window.Dispatcher.Invoke([Action]{},[Windows.Threading.DispatcherPriority]::ApplicationIdle);$window.UpdateLayout()
    $planScroll=Find-CountPreviewElement $previewSurface 'plan-steps-scroll'
    $agentList=Find-CountPreviewElement $previewSurface 'related-agent-actions'
    $viewport=$planScroll.Template.FindName('PART_ScrollContentPresenter',$planScroll)
    $warningRow=$agentList.Children[$agentList.Children.Count-1]
    $warningPoint=$warningRow.TranslatePoint([Windows.Point]::new(0,0),$viewport)
    if($warningPoint.Y -lt -0.5 -or $warningPoint.Y+$warningRow.ActualHeight -gt $viewport.ActualHeight+0.5){throw 'A status label hid a new warning for the last agent.'}
    $planScroll.ScrollToTop();$window.UpdateLayout()
    Render-CurrentTasks $script:lastTasks $script:lastAllTasks
    $window.Dispatcher.Invoke([Action]{},[Windows.Threading.DispatcherPriority]::ApplicationIdle);$window.UpdateLayout()
    $planScroll=Find-CountPreviewElement $previewSurface 'plan-steps-scroll'
    if($planScroll.VerticalOffset -gt 0.5){throw 'A repeated warning with a status label overrode manual scrolling.'}
   } finally {
    [void]$script:diagnosticRuntime.LoopStates.Remove($statusWarningKey)
    Set-Item Function:Related-AgentStatus -Value $savedStatus
   }
   Render-CurrentTasks $script:lastTasks $script:lastAllTasks
   $window.Dispatcher.Invoke([Action]{},[Windows.Threading.DispatcherPriority]::ApplicationIdle);$window.UpdateLayout()
   $steps=@(Prop $previewParent[0] 'Steps' @());$previousStepStatus=[string]$steps[1].status;$steps[1].status='active'
   Render-CurrentTasks $script:lastTasks $script:lastAllTasks
   $window.Dispatcher.Invoke([Action]{},[Windows.Threading.DispatcherPriority]::ApplicationIdle);$window.UpdateLayout()
   $planScroll=Find-CountPreviewElement $previewSurface 'plan-steps-scroll'
   $agentList=Find-CountPreviewElement $previewSurface 'related-agent-actions'
   $button=$script:relatedAgentButtons[$buttonKey]
   if(-not (Related-AgentCountAtStep $previewParent[0]) -or $agentList -isnot [Windows.Controls.StackPanel] -or
      -not [Object]::ReferenceEquals((Find-ContainingPlanScroll $agentList),$planScroll) -or
      -not [Object]::ReferenceEquals((Find-ContainingPlanScroll $button),$planScroll)){throw 'The count and agents did not move into the newly active step.'}
   $planScroll.ScrollToVerticalOffset([Math]::Min(22,$planScroll.ScrollableHeight));$window.UpdateLayout();$activeOffset=$planScroll.VerticalOffset
   Render-CurrentTasks $script:lastTasks $script:lastAllTasks
   $window.Dispatcher.Invoke([Action]{},[Windows.Threading.DispatcherPriority]::ApplicationIdle);$window.UpdateLayout()
   $planScroll=Find-CountPreviewElement $previewSurface 'plan-steps-scroll'
   if([Math]::Abs($planScroll.VerticalOffset-$activeOffset) -gt 0.5){throw 'An active-plan refresh lost the scroll position.'}
   $steps[1].status=$previousStepStatus;Render-CurrentTasks $script:lastTasks $script:lastAllTasks
   $window.Dispatcher.Invoke([Action]{},[Windows.Threading.DispatcherPriority]::ApplicationIdle);$window.UpdateLayout()
   $planScroll=Find-CountPreviewElement $previewSurface 'plan-steps-scroll'
   $agentList=Find-CountPreviewElement $previewSurface 'related-agent-actions'
   $button=$script:relatedAgentButtons[$buttonKey]
   if($planScroll -isnot [Windows.Controls.ScrollViewer] -or $agentList -isnot [Windows.Controls.StackPanel] -or
      -not [Object]::ReferenceEquals((Find-ContainingPlanScroll $agentList),$planScroll) -or $null -ne (Find-ContainingPlanScroll $button)){throw 'The paused-plan placement was not restored.'}
   $previewParent[0].Steps=@();Render-CurrentTasks $script:lastTasks $script:lastAllTasks
   $window.Dispatcher.Invoke([Action]{},[Windows.Threading.DispatcherPriority]::ApplicationIdle);$window.UpdateLayout()
   $noPlanScroll=Find-CountPreviewElement $previewSurface 'related-agent-actions'
   if($noPlanScroll -isnot [Windows.Controls.ScrollViewer] -or $noPlanScroll.Height -ne 110 -or
      $null -ne (Find-CountPreviewElement $previewSurface 'plan-steps-scroll')){throw 'The existing no-plan agent scrollbar changed.'}
   $previewParent[0].Steps=$steps;Render-CurrentTasks $script:lastTasks $script:lastAllTasks
   $window.Dispatcher.Invoke([Action]{},[Windows.Threading.DispatcherPriority]::ApplicationIdle);$window.UpdateLayout()
   $planScroll=Find-CountPreviewElement $previewSurface 'plan-steps-scroll';$planScroll.ScrollToTop();$window.UpdateLayout()
   Write-Output 'Shared scroll: paused plan, title count, both ends, refresh, active-step transition and no-plan layout verified.'
  }
  Write-Output ('Hosted agent count UI: count='+$PreviewRelatedAgentCount+'; mode='+$(if($CompactMode){'compact'}else{'expanded'})+'; label verified.')
 }
 if($PreviewRelatedAgentsUiTest){
  function Find-RelatedPreview($parent,[string]$kind){
   if($parent -is [Windows.Controls.TextBlock] -and $parent.IsVisible){
    if($kind -eq 'count' -and $parent.Tag -ceq 'related-agent-count'){return $parent}
    if($kind -eq 'status' -and $parent.Tag -ceq 'related-agent-status'){return $parent}
    if($kind -eq 'action' -and [Windows.Automation.AutomationProperties]::GetAutomationId($parent) -ceq 'related-agent-action'){return $parent}
    if($kind -eq 'name' -and [Windows.Automation.AutomationProperties]::GetAutomationId($parent) -ceq 'related-agent-name'){return $parent}
    if($kind -eq 'activity' -and [Windows.Automation.AutomationProperties]::GetAutomationId($parent) -ceq 'related-parent-activity'){return $parent}
    if($kind -eq 'compact-activity' -and [Windows.Automation.AutomationProperties]::GetAutomationId($parent) -ceq 'compact-task-activity'){return $parent}
    if($kind -eq 'progress' -and $parent.Text.StartsWith((Progress-Label $script:lastAllTasks[0]),[StringComparison]::Ordinal)){return $parent}
   }
   for($index=0;$index -lt [Windows.Media.VisualTreeHelper]::GetChildrenCount($parent);$index++){
    $found=Find-RelatedPreview ([Windows.Media.VisualTreeHelper]::GetChild($parent,$index)) $kind
    if($null -ne $found){return $found}
   }
   return $null
  }
  $surface=if($CompactMode){$compactTasksPanel}else{$tasksPanel}
  $count=Find-RelatedPreview $surface 'count';$progress=Find-RelatedPreview $surface 'progress';$status=Find-RelatedPreview $surface 'status';$title=$script:previewHintTarget
  if($script:lastAllTasks.Count -ne 1 -or $script:lastAllTasks[0].RelatedAgentCount -ne 3 -or $script:showProviderLabels -or
     $null -eq $progress -or -not (Progress-Label $script:lastAllTasks[0]) -or $null -eq $title -or -not $title.IsVisible -or
     $title.TextTrimming -ne [Windows.TextTrimming]::CharacterEllipsis){throw 'The task title or progress is not visible.'}
  if($CompactMode){
   $activity=Find-RelatedPreview $surface 'compact-activity'
   $countVisible=$null -ne $count -or $progress.Text.EndsWith((Localized-TaskTitle $script:lastAllTasks[0] -SuffixOnly),[StringComparison]::Ordinal)
   if(-not $countVisible -or $null -ne $status -or $null -ne (Find-RelatedPreview $surface 'action') -or
      $null -eq $activity -or $activity.Text -cne (Localized-CompactTaskActivity $script:lastAllTasks[0]) -or
      [Windows.Automation.AutomationProperties]::GetName($title) -cne (Localized-TaskTitle $script:lastAllTasks[0] -BaseOnly)){
    throw 'Compact view exposed agent details or lost the task activity.'
   }
  }elseif($null -eq $count -or $count.ActualWidth -le 0 -or $count.ActualWidth+0.5 -lt $count.DesiredSize.Width -or $null -ne $status){
   throw 'The full view lost the agent count or displayed an obsolete status.'
  }
  Update-ConditionalHint $title
  if(-not $PreviewRelatedAgentsNamedTitle -and ($title.ToolTip -isnot [Windows.Controls.ToolTip] -or [string]$title.ToolTip.Content -cne [string]$title.Text)){throw 'The truncated title hover hint is missing.'}
  if($PreviewRelatedAgentsNamedTitle){
   $measure=Text $title.Text 16 $script:palette.Primary 'SemiBold';$measure.Measure([Windows.Size]::new([double]::PositiveInfinity,[double]::PositiveInfinity))
   Write-Output ('Named title width: actual='+[Math]::Round($title.ActualWidth,2)+'; natural='+[Math]::Round($measure.DesiredSize.Width,2))
  }
  if(-not $CompactMode){
   $parentActivity=Find-RelatedPreview $surface 'activity'
   if($null -eq $parentActivity -or $parentActivity.ActualHeight -gt 34.5){throw 'Related task activity exceeds two lines.'}
   if($PreviewRelatedAgentsLongActivity){
    Update-ConditionalHint $parentActivity
    if($parentActivity.ActualHeight -lt 25 -or $parentActivity.ToolTip -isnot [Windows.Controls.ToolTip] -or
       [string]$parentActivity.ToolTip.Content -cne [string]$parentActivity.Text){throw 'A long related activity lost its two-line view or full hint.'}
   }else{
    if($parentActivity.ActualHeight -gt 20){throw 'A one-line related activity left a large empty gap.'}
   }
  }
  if($compactDotsPanel.Visibility -ne [Windows.Visibility]::Collapsed){throw 'Hidden related agents must not create extra task dots.'}
  $id=[string]$script:lastAllTasks[0].Id;$mode=if($CompactMode){'compact'}else{'expanded'};$key=$mode+'|'+$id
  if($CompactMode){
   if($script:relatedAgentButtons.ContainsKey($key)){throw 'Compact view has an agent action control.'}
   $beforeHeight=$window.Height;$beforeTop=$window.Top
   if($script:relatedAgentsExpanded.ContainsKey($id)){[void]$script:relatedAgentsExpanded.Remove($id)}else{$script:relatedAgentsExpanded[$id]=$true}
   Render-CompactTasks $script:lastAllTasks;$window.UpdateLayout()
   if($window.Height -ne $beforeHeight -or $window.Top -ne $beforeTop -or
      $null -ne (Find-RelatedPreview $compactTasksPanel 'status') -or $null -ne (Find-RelatedPreview $compactTasksPanel 'action')){
    throw 'Agent expansion changed the compact view.'
   }
   Write-Output 'Compact view: task and agent count remain visible; agent details stay in the full view.'
  }else{
  $button=$script:relatedAgentButtons[$key]
  if($null -eq $button -or -not $button.Focusable -or -not $button.IsTabStop -or $null -ne $button.ToolTip){throw 'The agent action control is not keyboard reachable or has an unexpected hint.'}
  $originalExpanded=$script:relatedAgentsExpanded.ContainsKey($id)
  if($originalExpanded){
   $button.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Button]::ClickEvent));$window.UpdateLayout()
   if($script:relatedAgentsExpanded.ContainsKey($id)){throw 'The agent list did not collapse.'}
  }
  $closedHeight=$window.Height;$button=$script:relatedAgentButtons[$key]
  $peer=[Windows.Automation.Peers.ButtonAutomationPeer]::new($button)
  $invoke=$peer.GetPattern([Windows.Automation.Peers.PatternInterface]::Invoke)
  if($null -eq $invoke){throw 'The agent action control has no accessible invoke pattern.'}
  $invoke.Invoke();$window.Dispatcher.Invoke([Action]{},[Windows.Threading.DispatcherPriority]::ApplicationIdle);$window.UpdateLayout()
  $surface=if($CompactMode){$compactTasksPanel}else{$tasksPanel};$row=Find-RelatedPreview $surface 'action'
  if(-not $script:relatedAgentsExpanded.ContainsKey($id) -or $null -eq $row -or
     ($CompactMode -and $window.Height -le $closedHeight)){throw 'Accessible invocation did not expand the agent actions.'}
  $nameRow=Find-RelatedPreview $surface 'name'
  if($null -eq $nameRow -or $row.ActualWidth -le 0 -or $nameRow.ActualHeight -le 0 -or
     [Math]::Abs($row.TranslatePoint([Windows.Point]::new(0,0),$surface).Y-$nameRow.TranslatePoint([Windows.Point]::new(0,0),$surface).Y) -gt 1 -or
     $row.TranslatePoint([Windows.Point]::new(0,0),$surface).X -lt ($nameRow.TranslatePoint([Windows.Point]::new(0,0),$surface).X+$nameRow.ActualWidth)){
   throw 'The agent name and action did not share one row.'
  }
  if($PreviewRelatedAgentsLongActivity){
   Update-ConditionalHint $nameRow;Update-ConditionalHint $row
   if($nameRow.ToolTip -isnot [Windows.Controls.ToolTip] -or [string]$nameRow.ToolTip.Content -cne [string]$nameRow.Text -or
      $row.ToolTip -isnot [Windows.Controls.ToolTip] -or [string]$row.ToolTip.Content -cne [string]$row.Text){throw 'A truncated agent name or action lost its full hover hint.'}
  }
  $script:fingerprint='';Update-View;$window.UpdateLayout()
  $surface=if($CompactMode){$compactTasksPanel}else{$tasksPanel}
  if(-not $script:relatedAgentsExpanded.ContainsKey($id) -or $null -eq (Find-RelatedPreview $surface 'action')){throw 'Refreshing lost the expanded agent list.'}
  if(-not $originalExpanded){
   $button=$script:relatedAgentButtons[$key];$button.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Button]::ClickEvent));$window.UpdateLayout()
   if($script:relatedAgentsExpanded.ContainsKey($id) -or $null -ne (Find-RelatedPreview $surface 'action')){throw 'The agent list did not collapse.'}
  }
  Write-Output 'Related agents UI: grouped card, status, progress, focusable control, accessible invocation and refresh persistence verified.'
  }
 }
 if($PreviewCompactSwitchUiTest){
  function Find-CompactPreviewText($parent,[string]$expected){
   if($parent -is [Windows.Controls.TextBlock] -and $parent.IsVisible -and $parent.Text -ceq $expected){return $true}
   for($childIndex=0;$childIndex -lt [Windows.Media.VisualTreeHelper]::GetChildrenCount($parent);$childIndex++){
    if(Find-CompactPreviewText ([Windows.Media.VisualTreeHelper]::GetChild($parent,$childIndex)) $expected){return $true}
   }
   return $false
  }
  function Get-CompactPreviewRenderDigest {
   $window.UpdateLayout()
   $width=[Math]::Max(1,[int][Math]::Ceiling($window.ActualWidth));$height=[Math]::Max(1,[int][Math]::Ceiling($window.ActualHeight))
   $bitmap=[Windows.Media.Imaging.RenderTargetBitmap]::new($width,$height,96,96,[Windows.Media.PixelFormats]::Pbgra32)
   $bitmap.Render($window);$pixels=[byte[]]::new($width*$height*4);$bitmap.CopyPixels($pixels,$width*4,0)
   $hash=[Security.Cryptography.SHA256]::Create()
   try{return [Convert]::ToBase64String($hash.ComputeHash($pixels))}finally{$hash.Dispose()}
  }
  if(-not $window.IsVisible -or -not $compactView.IsVisible -or $compactTasksPanel.ActualWidth -le 0 -or
     $compactTasksPanel.ActualHeight -le 0 -or $compactDotsPanel.Children.Count -ne 2){
   throw 'The compact preview or its two task buttons was not rendered.'
  }
  $initialId=[string]$script:compactTaskId
  $initialButton=@($compactDotsPanel.Children|Where-Object {[string]$_.Tag -ceq $initialId})
  $otherButton=@($compactDotsPanel.Children|Where-Object {[string]$_.Tag -cne $initialId})
  if($initialButton.Count -ne 1 -or $otherButton.Count -ne 1){throw 'The compact preview has an ambiguous selection.'}
  $firstDot=$compactDotsPanel.Children[0];$secondDot=$compactDotsPanel.Children[1]
  $otherId=[string]$otherButton[0].Tag
  $initialTask=@($script:lastAllTasks|Where-Object {[string]$_.Id -ceq $initialId})
  $otherTask=@($script:lastAllTasks|Where-Object {[string]$_.Id -ceq $otherId})
  if($initialTask.Count -ne 1 -or $otherTask.Count -ne 1){throw 'The compact preview tasks are unavailable.'}
  $initialTitle=Localized-TaskTitle $initialTask[0] -BaseOnly;$otherTitle=Localized-TaskTitle $otherTask[0] -BaseOnly
  $initialHeight=$window.Height;$initialTop=$window.Top
  if($initialTitle -ceq $otherTitle -or -not (Find-CompactPreviewText $compactTasksPanel $initialTitle)){
   throw 'The initial compact task title was not rendered.'
  }
  $beforeDigest=Get-CompactPreviewRenderDigest
  $script:fingerprint='';Update-View;$window.UpdateLayout()
  if($compactDotsPanel.Children.Count -ne 2 -or -not [object]::ReferenceEquals($firstDot,$compactDotsPanel.Children[0]) -or
     -not [object]::ReferenceEquals($secondDot,$compactDotsPanel.Children[1]) -or $script:compactTaskId -cne $initialId -or
     $window.Height -ne $initialHeight -or $window.Top -ne $initialTop){
   throw 'A compact refresh replaced task buttons or changed the selection.'
  }
  $watch=[Diagnostics.Stopwatch]::StartNew()
  $otherButton[0].RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Button]::ClickEvent))
  $watch.Stop();$firstHandlerMs=$watch.Elapsed.TotalMilliseconds
  $window.UpdateLayout()
  if($script:compactTaskId -cne $otherId -or -not (Find-CompactPreviewText $compactTasksPanel $otherTitle) -or
     (Find-CompactPreviewText $compactTasksPanel $initialTitle) -or
     $otherButton[0].Content.Background.Color -ne (Brush $script:accentHex).Color -or
     $initialButton[0].Content.Background.Color -ne (Brush $script:palette.Scroll).Color -or $window.Height -ne $initialHeight -or $window.Top -ne $initialTop){
   throw 'The scripted Click did not render the other compact task and selected dot.'
  }
  $afterDigest=Get-CompactPreviewRenderDigest
  if($beforeDigest -ceq $afterDigest){throw 'The compact rendering did not change after the scripted Click.'}
  $script:fingerprint='';Update-View;$window.UpdateLayout()
  if($script:compactTaskId -cne $otherId -or $compactDotsPanel.Children.Count -ne 2 -or
     -not [object]::ReferenceEquals($firstDot,$compactDotsPanel.Children[0]) -or
     -not [object]::ReferenceEquals($secondDot,$compactDotsPanel.Children[1]) -or $window.Height -ne $initialHeight -or $window.Top -ne $initialTop){
   throw 'A compact refresh did not preserve the scripted selection and task buttons.'
  }
  $watch=[Diagnostics.Stopwatch]::StartNew()
  $initialButton[0].RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Button]::ClickEvent))
  $watch.Stop();$secondHandlerMs=$watch.Elapsed.TotalMilliseconds
  $window.UpdateLayout()
  if($script:compactTaskId -cne $initialId -or -not (Find-CompactPreviewText $compactTasksPanel $initialTitle) -or
     (Find-CompactPreviewText $compactTasksPanel $otherTitle) -or
     $initialButton[0].Content.Background.Color -ne (Brush $script:accentHex).Color -or
     $otherButton[0].Content.Background.Color -ne (Brush $script:palette.Scroll).Color -or
     $compactDotsPanel.Children.Count -ne 2 -or -not [object]::ReferenceEquals($firstDot,$compactDotsPanel.Children[0]) -or
     -not [object]::ReferenceEquals($secondDot,$compactDotsPanel.Children[1]) -or $window.Height -ne $initialHeight -or $window.Top -ne $initialTop){
   throw 'The scripted Click did not restore the initial compact task and selected dot.'
  }
  $savedErrors=@($script:sourceErrors);$savedData=@($script:sourcePartialData);$savedConnections=@($script:sourcePartialConnections)
  try{
   $script:sourceErrors=@('DeepSeek Harness');$script:sourcePartialData=@('DeepSeek Harness');$script:sourcePartialConnections=@()
   Render-CompactTasks $script:lastAllTasks;$window.UpdateLayout()
   $warningHeight=$window.Height
   if($window.Top -ne $initialTop){throw 'An appearing warning moved the compact window.'}
   $script:sourceErrors=$savedErrors;$script:sourcePartialData=$savedData;$script:sourcePartialConnections=$savedConnections
   Render-CompactTasks $script:lastAllTasks;$window.UpdateLayout()
   if($window.Height -ne $warningHeight -or $window.Top -ne $initialTop){throw 'A disappearing warning moved or resized the compact window.'}
  }finally{$script:sourceErrors=$savedErrors;$script:sourcePartialData=$savedData;$script:sourcePartialConnections=$savedConnections}
  $measurement=[ordered]@{scriptedClicks=2;firstHandlerMs=[Math]::Round($firstHandlerMs,2);secondHandlerMs=[Math]::Round($secondHandlerMs,2);buttonsPreserved=$true;renderingChanged=$true}
  Write-Output ('CompactSwitchUi: '+($measurement|ConvertTo-Json -Compress))
 }
 if($PreviewRelatedAgentsShowcase){
  $demoCodex=@($script:lastAllTasks|Where-Object {[string]$_.Provider -eq 'codex'})
  $demoClaude=@($script:lastAllTasks|Where-Object {[string]$_.Provider -eq 'claude'})
  if($demoCodex.Count -ne 1 -or $demoClaude.Count -ne 1 -or [int]$demoCodex[0].RelatedAgentCount -ne $PreviewRelatedAgentCount -or
     -not [bool]$demoCodex[0].RelatedAgentsUnconfirmed -or -not $script:showProviderLabels){throw 'The two-source agent showcase is incomplete.'}
  function Find-ShowcaseAgentStatus($parent){
   if($parent -is [Windows.Controls.TextBlock] -and $parent.IsVisible -and $parent.Tag -ceq 'related-agent-status'){return $parent}
   for($i=0;$i -lt [Windows.Media.VisualTreeHelper]::GetChildrenCount($parent);$i++){
    $found=Find-ShowcaseAgentStatus ([Windows.Media.VisualTreeHelper]::GetChild($parent,$i));if($null -ne $found){return $found}
   }
   return $null
  }
  $demoSurface=if($CompactMode){$compactTasksPanel}else{$tasksPanel}
  $demoStatus=Find-ShowcaseAgentStatus $demoSurface
  if($CompactMode -and $null -ne $demoStatus){throw 'Compact showcase exposed agent uncertainty.'}
  if(-not $CompactMode -and $null -ne $demoStatus){throw 'The showcase exposed an obsolete agent status.'}
  if($PreviewRelatedAgentLoopUiTest){
   if($null -eq $script:diagnosticRuntime){throw 'The synthetic diagnostic runtime is unavailable.'}
   $agent=@(Prop $demoCodex[0] 'RelatedAgents' @() | Select-Object -Skip $PreviewRelatedAgentLoopIndex -First 1)
   if($agent.Count -ne 1){throw 'The synthetic agent is unavailable.'}
   $sampleTime=[DateTimeOffset]::UtcNow;$sample=New-CodexLoopTracker -Key ([byte[]](0..31)) -Since $sampleTime.AddSeconds(-1)
   foreach($number in 1..5){
    $item=[PSCustomObject]@{type='CommandExecution';id=('fixture-'+$number);status='failed';exit_code=1;command=@('synthetic-command');cwd='/synthetic'}
    $record=[PSCustomObject]@{type='event_msg';timestamp=$sampleTime.AddMilliseconds($number);payload=[PSCustomObject]@{type='item_completed';item=$item}}
    Update-CodexLoopTracker $sample $record $sampleTime.AddSeconds(1)
   }
   if(-not $sample.Warning){throw 'Repeated synthetic failures did not create an agent warning.'}
   $agentLoopKey='codex:'+[string]$agent[0].Id;$script:diagnosticRuntime.LoopStates[$agentLoopKey]=$sample
   Render-CurrentTasks $script:lastTasks $script:lastAllTasks;$window.UpdateLayout()
   function Find-AgentLoopRow($parent,[string]$name){
    if($parent -is [Windows.Controls.Grid]){
     $matchingName=@($parent.Children|Where-Object {$_ -is [Windows.Controls.TextBlock] -and [Windows.Automation.AutomationProperties]::GetAutomationId($_) -ceq 'related-agent-name' -and $_.Text -ceq $name})
     $matchingIcon=@($parent.Children|Where-Object {$_ -is [Windows.Controls.TextBlock] -and [Windows.Automation.AutomationProperties]::GetAutomationId($_) -ceq 'related-agent-loop-icon'})
     if($matchingName.Count -eq 1 -and $matchingIcon.Count -eq 1){return $parent}
    }
    for($i=0;$i -lt [Windows.Media.VisualTreeHelper]::GetChildrenCount($parent);$i++){
     $found=Find-AgentLoopRow ([Windows.Media.VisualTreeHelper]::GetChild($parent,$i)) $name;if($null -ne $found){return $found}
    }
    return $null
   }
   function Find-AgentPreviewPart($parent,[string]$id){
    if($parent -is [Windows.FrameworkElement] -and [Windows.Automation.AutomationProperties]::GetAutomationId($parent) -ceq $id){return $parent}
    for($i=0;$i -lt [Windows.Media.VisualTreeHelper]::GetChildrenCount($parent);$i++){
     $found=Find-AgentPreviewPart ([Windows.Media.VisualTreeHelper]::GetChild($parent,$i)) $id;if($null -ne $found){return $found}
    }
    return $null
   }
   function Save-AgentLoopFrame([string]$name){
    $width=[Math]::Max(1,[int][Math]::Ceiling($window.ActualWidth));$height=[Math]::Max(1,[int][Math]::Ceiling($window.ActualHeight))
    $bitmap=[Windows.Media.Imaging.RenderTargetBitmap]::new($width,$height,96,96,[Windows.Media.PixelFormats]::Pbgra32);$bitmap.Render($window)
    $encoder=New-Object Windows.Media.Imaging.PngBitmapEncoder;$encoder.Frames.Add([Windows.Media.Imaging.BitmapFrame]::Create($bitmap))
    $stream=[IO.File]::Create((Join-Path ([IO.Path]::GetDirectoryName($SnapshotFile)) $name))
    try{$encoder.Save($stream)}finally{$stream.Dispose()}
   }
   function Assert-AgentLoopViewport($row){
    $icon=@($row.Children|Where-Object {[Windows.Automation.AutomationProperties]::GetAutomationId($_) -ceq 'related-agent-loop-icon'})
    $label=@($row.Children|Where-Object {[Windows.Automation.AutomationProperties]::GetAutomationId($_) -ceq 'related-agent-action'})
    if($icon.Count -ne 1 -or $label.Count -ne 1 -or $row.Children.Count -ne 3 -or $icon[0].ActualWidth -ne 16 -or $icon[0].ActualHeight -ne 16 -or
       $icon[0].Foreground.Color -ne (Brush $script:palette.Critical).Color -or $label[0].Text -cne (Loop-WarningMessage $sample) -or
       $label[0].TextTrimming -ne [Windows.TextTrimming]::CharacterEllipsis){throw 'The agent action was not replaced with one red warning icon and one warning label.'}
    $iconPoint=$icon[0].TranslatePoint([Windows.Point]::new(0,0),$window)
    Write-Output ('Agent warning bounds: row='+[Math]::Round($row.ActualWidth,1)+'x'+[Math]::Round($row.ActualHeight,1)+' icon='+[Math]::Round($icon[0].ActualWidth,1)+'x'+[Math]::Round($icon[0].ActualHeight,1)+' at '+[Math]::Round($iconPoint.X,1)+','+[Math]::Round($iconPoint.Y,1))
    $cursor=$icon[0];$checked=0
    while($null -ne $cursor){
     if($cursor -is [Windows.Controls.ScrollViewer]){
      $viewport=$cursor.Template.FindName('PART_ScrollContentPresenter',$cursor)
      Write-Output ('Agent warning viewport: offset='+[Math]::Round($cursor.VerticalOffset,1)+' max='+[Math]::Round($cursor.ScrollableHeight,1)+' height='+[Math]::Round($cursor.ActualHeight,1))
      if($null -eq $viewport -or $viewport.ActualHeight -le 0){throw 'The agent warning viewport is unavailable.'}
      foreach($element in @($row,$icon[0],$label[0])){
       $point=$element.TranslatePoint([Windows.Point]::new(0,0),$viewport)
       if($point.X -lt -0.5 -or $point.Y -lt -0.5 -or $point.X+$element.ActualWidth -gt $viewport.ActualWidth+0.5 -or $point.Y+$element.ActualHeight -gt $viewport.ActualHeight+0.5){throw ('The agent warning or its action is clipped by a viewport: x='+[Math]::Round($point.X,1)+' y='+[Math]::Round($point.Y,1)+' width='+[Math]::Round($element.ActualWidth,1)+' height='+[Math]::Round($element.ActualHeight,1)+' viewport='+[Math]::Round($viewport.ActualWidth,1)+'x'+[Math]::Round($viewport.ActualHeight,1))}
      }
      $checked++
     }
     $cursor=[Windows.Media.VisualTreeHelper]::GetParent($cursor)
    }
    if($checked -lt 2){throw 'The agent warning viewport hierarchy is incomplete.'}
   }
   function Find-ActivePlanTitle($parent,[string]$title){
    if($parent -is [Windows.Controls.TextBlock] -and $parent.Text -ceq $title -and [Windows.Automation.AutomationProperties]::GetAutomationId($parent) -ceq 'plan-step-title'){return $parent}
    for($i=0;$i -lt [Windows.Media.VisualTreeHelper]::GetChildrenCount($parent);$i++){
     $found=Find-ActivePlanTitle ([Windows.Media.VisualTreeHelper]::GetChild($parent,$i)) $title;if($null -ne $found){return $found}
    }
    return $null
   }
   function Assert-ActivePlanViewport {
    $active=@($demoCodex[0].Steps | Where-Object {[string](Prop $_ 'status' '') -eq 'active'} | Select-Object -First 1)
    if($active.Count -ne 1){throw 'The synthetic active plan step is unavailable.'}
    $label=Find-ActivePlanTitle $tasksPanel ([string](Prop $active[0] 'title' ''))
    if($null -eq $label){throw 'The active plan step is missing.'}
    $parent=[Windows.Media.VisualTreeHelper]::GetParent($label)
    while($null -ne $parent -and $parent -isnot [Windows.Controls.ScrollViewer]){$parent=[Windows.Media.VisualTreeHelper]::GetParent($parent)}
    if($null -eq $parent){throw 'The active plan viewport is missing.'}
    $viewport=$parent.Template.FindName('PART_ScrollContentPresenter',$parent)
    $point=$label.TranslatePoint([Windows.Point]::new(0,0),$viewport)
    if($point.Y -lt -0.5 -or $point.Y+$label.ActualHeight -gt $viewport.ActualHeight+0.5){throw 'The active plan step was clipped while showing an agent warning.'}
   }
   $agentName=[string](Prop $agent[0] 'AgentNickname' '')
   $warningRow=Find-AgentLoopRow $tasksPanel $agentName
   if($null -eq $warningRow -or -not $warningRow.IsVisible -or $null -ne (Get-LoopWarning $demoCodex[0])){throw 'The agent loop warning did not appear on the correct agent.'}
   if($null -ne (Find-AgentPreviewPart $tasksPanel 'expanded-loop-warning')){throw 'The expanded agent warning was duplicated on the parent task.'}
   Assert-AgentLoopViewport $warningRow
   Assert-ActivePlanViewport
   $parentId=[string](Prop $demoCodex[0] 'Id' '')
   if(-not $script:relatedAgentsExpanded.ContainsKey($parentId)){throw 'The synthetic agent list was not expanded.'}
   [void]$script:relatedAgentsExpanded.Remove($parentId)
   Render-CurrentTasks $script:lastTasks $script:lastAllTasks;$window.UpdateLayout()
   $collapsedLabel=Find-AgentPreviewPart $tasksPanel 'expanded-loop-warning';$collapsedIcon=Find-AgentPreviewPart $tasksPanel 'expanded-loop-icon'
   if($null -eq $collapsedLabel -or $null -eq $collapsedIcon -or -not $collapsedLabel.IsVisible -or
      $collapsedLabel.Text -cne (Loop-WarningMessage $sample) -or $collapsedLabel.Text.Contains($agentName) -or
      $null -ne (Find-AgentLoopRow $tasksPanel $agentName)){throw 'A collapsed agent warning did not replace the parent action without an agent name.'}
   Save-AgentLoopFrame 'agent-loop-collapsed.png'
   $savedErrors=@($script:sourceErrors);$savedConnections=@($script:sourcePartialConnections);$savedData=@($script:sourcePartialData);$savedIncomplete=$script:sourceCodexIncomplete
   $script:sourceErrors=@('Codex');$script:sourcePartialConnections=@('Codex');$script:sourcePartialData=@('Codex');$script:sourceCodexIncomplete=$false
   Render-CurrentTasks $script:lastTasks $script:lastAllTasks;$window.UpdateLayout()
   $sourceWarning=Find-AgentPreviewPart $tasksPanel 'expanded-source-warning';$sourceIcon=Find-AgentPreviewPart $tasksPanel 'expanded-source-icon'
   $collapsedLabel=Find-AgentPreviewPart $tasksPanel 'expanded-loop-warning';$collapsedIcon=Find-AgentPreviewPart $tasksPanel 'expanded-loop-icon'
   if($null -eq $sourceWarning -or $null -eq $sourceIcon -or -not $sourceWarning.IsVisible -or
      $sourceWarning.Text -cne (Source-WarningText $script:sourceErrors $script:sourcePartialConnections $script:sourcePartialData $script:sourceCodexIncomplete) -or
      $null -eq $collapsedLabel -or $null -eq $collapsedIcon -or -not $collapsedLabel.IsVisible -or $collapsedLabel.Text -cne (Loop-WarningMessage $sample)){
    throw 'A partial source error and the collapsed-agent loop are not simultaneously visible in the expanded window.'
   }
   Save-AgentLoopFrame 'agent-loop-collapsed-with-source.png'
   $script:sourceErrors=$savedErrors;$script:sourcePartialConnections=$savedConnections;$script:sourcePartialData=$savedData;$script:sourceCodexIncomplete=$savedIncomplete
   $script:relatedAgentsExpanded[$parentId]=$true
   Render-CurrentTasks $script:lastTasks $script:lastAllTasks;$window.UpdateLayout()
   if($null -ne (Find-AgentPreviewPart $tasksPanel 'expanded-loop-warning') -or $null -eq (Find-AgentLoopRow $tasksPanel $agentName)){throw 'Expanding agents did not move the loop warning to its agent row.'}
   $rootLoop=$sample.PSObject.Copy();$rootLoop.Threshold=7;$script:diagnosticRuntime.LoopStates['codex:'+$parentId]=$rootLoop
   Render-CurrentTasks $script:lastTasks $script:lastAllTasks;$window.UpdateLayout()
   $rootLabel=Find-AgentPreviewPart $tasksPanel 'expanded-loop-warning'
   if($null -eq $rootLabel -or $rootLabel.Text -cne (Loop-WarningMessage $rootLoop) -or $null -eq (Find-AgentLoopRow $tasksPanel $agentName)){
    throw 'The task and agent loop warnings did not remain in their separate rows.'
   }
   $script:sourceErrors=@('Codex');$script:sourcePartialConnections=@('Codex');$script:sourcePartialData=@('Codex');$script:sourceCodexIncomplete=$false
   Render-CurrentTasks $script:lastTasks $script:lastAllTasks;$window.UpdateLayout()
   $sourceWarning=Find-AgentPreviewPart $tasksPanel 'expanded-source-warning';$rootLabel=Find-AgentPreviewPart $tasksPanel 'expanded-loop-warning'
   if($null -eq $sourceWarning -or -not $sourceWarning.IsVisible -or $null -eq $rootLabel -or -not $rootLabel.IsVisible -or
      $rootLabel.Text -cne (Loop-WarningMessage $rootLoop)){throw 'The expanded window did not show both the partial source error and the task loop warning.'}
   Save-AgentLoopFrame 'task-loop-with-source.png'
   $script:sourceErrors=$savedErrors;$script:sourcePartialConnections=$savedConnections;$script:sourcePartialData=$savedData;$script:sourceCodexIncomplete=$savedIncomplete
   [void]$script:diagnosticRuntime.LoopStates.Remove('codex:'+$parentId)
   Render-CurrentTasks $script:lastTasks $script:lastAllTasks;$window.UpdateLayout()
   $sample.Warning=$false;Render-CurrentTasks $script:lastTasks $script:lastAllTasks;$window.UpdateLayout()
   if($null -ne (Find-AgentLoopRow $tasksPanel $agentName)){throw 'The resolved agent loop warning remained visible.'}
   $sample.Warning=$true;$script:diagnosticRuntime.LoopStates[$agentLoopKey]=$sample
   Render-CurrentTasks $script:lastTasks $script:lastAllTasks;$window.UpdateLayout()
   $restored=Find-AgentLoopRow $tasksPanel $agentName
   if($null -eq $restored){throw 'The agent loop warning could not be restored.'}
   Assert-AgentLoopViewport $restored
   Assert-ActivePlanViewport
   Write-Output 'Agent loop UI: collapsed and expanded agent warnings, separate task and source warnings, and resolution verified.'
  }
  if($PreviewRelatedAgentsSelectClaude){
   $demoCodexDot=@($compactDotsPanel.Children|Where-Object {[string]$_.Tag -ceq [string]$demoCodex[0].Id})
   $demoClaudeDot=@($compactDotsPanel.Children|Where-Object {[string]$_.Tag -ceq [string]$demoClaude[0].Id})
   if($demoCodexDot.Count -ne 1 -or $demoClaudeDot.Count -ne 1){throw 'The showcase task switches are missing.'}
   if($demoCodex[0].ProgressKind -eq 'none' -or $demoClaude[0].ProgressKind -ne 'none'){throw 'The compact showcase must include a task with progress and one without.'}
   $demoCodexDot[0].RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Button]::ClickEvent));$window.UpdateLayout()
   $demoHeight=$window.Height;$demoWidth=$window.Width;$demoTop=$window.Top;$demoLeft=$window.Left
   $demoDotBorder=$demoCodexDot[0].Content
   $demoAxis=$demoDotBorder.TranslatePoint([Windows.Point]::new(0,0),$window).Y+$demoDotBorder.ActualHeight/2
   foreach($target in @($demoClaudeDot[0],$demoCodexDot[0],$demoClaudeDot[0])){
    $target.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Button]::ClickEvent));$window.UpdateLayout()
    $nextAxis=$demoDotBorder.TranslatePoint([Windows.Point]::new(0,0),$window).Y+$demoDotBorder.ActualHeight/2
    if([Math]::Abs($nextAxis-$demoAxis) -gt 0.25 -or $window.Height -ne $demoHeight -or $window.Width -ne $demoWidth -or $window.Top -ne $demoTop -or $window.Left -ne $demoLeft){throw 'Switching a compact task moved the dots or changed the window bounds.'}
   }
   if($script:compactTaskId -cne [string]$demoClaude[0].Id){throw 'The Claude task switch failed.'}
   Write-Output ('Compact showcase dot axis: '+[Math]::Round($demoAxis,2)+'; window bounds and both switch directions verified.')
  }
 }
 if($PreviewProviderLabelsUiTest){
  function Find-ProviderLabel($parent,[string]$expected){
   if($parent -is [Windows.Controls.TextBlock] -and $parent.Text -ceq $expected -and $parent.IsVisible){return $parent}
   for($index=0;$index -lt [Windows.Media.VisualTreeHelper]::GetChildrenCount($parent);$index++){
    $found=Find-ProviderLabel ([Windows.Media.VisualTreeHelper]::GetChild($parent,$index)) $expected
    if($null -ne $found){return $found}
   }
   return $null
  }
  $labelsRoot=if($script:isCompact){$compactTasksPanel}else{$tasksPanel}
  $sample=@(if($script:isCompact){$script:lastAllTasks|Where-Object {[string]$_.Id -eq $script:compactTaskId}|Select-Object -First 1}else{$script:lastTasks|Select-Object -First 1})
  if($sample.Count -ne 1){throw 'The task for the provider-label check is missing.'}
  $providers=@($script:lastAllTasks|ForEach-Object {[string]$_.Provider}|Where-Object {$_}|Sort-Object -Unique)
  $providerLabel=Find-ProviderLabel $labelsRoot ([string]$sample[0].ProviderName)
  if($providers.Count -ge 2 -and ($null -eq $providerLabel -or $providerLabel.Foreground.Color -ne (Brush $script:accentHex).Color)){throw 'A multiple-source label is missing or uses the wrong color.'}
  if($providers.Count -lt 2 -and $null -ne $providerLabel){throw 'A single-source task must not show a provider label.'}
  if($script:isCompact){
   $panelLeft=$compactTasksPanel.TranslatePoint([Windows.Point]::new(0,0),$compactView).X
   $panelRight=$compactView.ActualWidth-$panelLeft-$compactTasksPanel.ActualWidth
   if($compactTasksPanel.ActualWidth -le 0 -or [Math]::Abs($panelLeft-$panelRight) -gt 0.5){throw 'The compact panel does not have balanced outer insets.'}
   $taskGrid=@($compactTasksPanel.Children | Where-Object {$_ -is [Windows.Controls.Grid]} | Select-Object -First 1)
   if($taskGrid.Count -ne 1){throw 'The compact task container is missing.'}
   $taskTitle=Find-ProviderLabel $taskGrid[0] (Localized-TaskTitle $sample[0])
   if($null -eq $taskTitle -or [Math]::Abs($taskTitle.TranslatePoint([Windows.Point]::new(0,0),$compactTasksPanel).X) -gt 0.5){throw 'The compact task title is not aligned with the content edge.'}
   if($null -ne $providerLabel -and [Math]::Abs($providerLabel.TranslatePoint([Windows.Point]::new(0,0),$compactTasksPanel).X) -gt 0.5){throw 'The compact provider label is not aligned with the content edge.'}
   $activityRow=@($taskGrid[0].Children | Where-Object {$_ -is [Windows.Controls.Grid] -and [Windows.Controls.Grid]::GetRow($_) -eq 1})
   if($activityRow.Count -ne 1 -or [Math]::Abs($activityRow[0].TranslatePoint([Windows.Point]::new(0,0),$compactTasksPanel).X) -gt 0.5){throw 'The compact activity row is not aligned with the content edge.'}
   $bars=@($taskGrid[0].Children | Where-Object {$_ -is [Windows.Controls.ProgressBar]})
   if($bars.Count -gt 1 -or ($PreviewScenario -eq 'planned' -and -not $PreviewPlanUnconfirmed -and -not $PreviewUnconfirmed -and $bars.Count -ne 1)){throw 'The expected compact progress bar is missing or duplicated.'}
   if($PreviewPlanUnconfirmed -and $bars.Count -ne 0){throw 'An unconfirmed plan must not show a compact progress bar.'}
   foreach($bar in $bars){
    $track=$bar.Template.FindName('PART_Track',$bar)
    if($null -eq $track -or $track.ActualWidth -le 0){throw 'The compact progress track is missing.'}
    $left=$track.TranslatePoint([Windows.Point]::new(0,0),$compactTasksPanel).X
    if([Math]::Abs($left) -gt 0.5 -or [Math]::Abs(($left+$track.ActualWidth)-$compactTasksPanel.ActualWidth) -gt 0.5){throw 'The compact progress track does not have balanced outer insets.'}
   }
  }
 }
 if($PreviewSourceWarning -eq 'partial-both'){
  $actual=Source-WarningText $script:sourceErrors $script:sourcePartialConnections $script:sourcePartialData
  $previewWarningName=if($PreviewWarningProvider -eq 'codex'){'Codex'}else{'DeepSeek Harness'}
  if($actual -cne ((Tr 'Часть данных недоступна')+': '+$previewWarningName)){throw 'A source warning was duplicated or translated incorrectly.'}
  if(-not $script:isCompact -and @($tasksPanel.Children|Where-Object {$_ -is [Windows.Controls.Grid] -and @($_.Children|Where-Object {$_ -is [Windows.Controls.TextBlock] -and [Windows.Automation.AutomationProperties]::GetAutomationId($_) -ceq 'expanded-source-warning' -and $_.Text -ceq $actual}).Count -eq 1}).Count -ne 1){throw 'The expanded source warning is missing.'}
 }
 if($PreviewSourceWarning -eq 'partial-data' -and $PreviewWarningProvider -eq 'codex'){
  $actual=Source-WarningText $script:sourceErrors $script:sourcePartialConnections $script:sourcePartialData $script:sourceCodexIncomplete
  if($actual){throw 'The obsolete Codex coverage warning is visible.'}
 }
 if($PreviewSourceWarning -and $PreviewWarningProvider -eq 'codex' -and $PreviewActiveTasks -eq 1 -and $PreviewUnconfirmed){
  $previewTask=@($script:lastAllTasks|Where-Object Id -eq 'preview-0')
  if($previewTask.Count -ne 1 -or (Localized-TaskActivity $previewTask[0])){throw 'An old Codex action was presented as current.'}
 }
 if($PreviewSourceWarning -in @('partial-data','partial-both') -and $script:isCompact){
  Render-CompactTasks $script:lastAllTasks;$window.UpdateLayout()
  function Find-PreviewSourceWarning($parent){
   if($parent -is [Windows.Controls.TextBlock] -and [Windows.Automation.AutomationProperties]::GetAutomationId($parent) -in @('source-warning','compact-source-warning')){return $parent}
   for($childIndex=0;$childIndex -lt [Windows.Media.VisualTreeHelper]::GetChildrenCount($parent);$childIndex++){
    $found=Find-PreviewSourceWarning ([Windows.Media.VisualTreeHelper]::GetChild($parent,$childIndex))
    if($null -ne $found){return $found}
   }
   return $null
  }
  $foundWarning=Find-PreviewSourceWarning $compactTasksPanel
  $warning=@(if($null -ne $foundWarning){$foundWarning})
  $expectedWarning=Source-WarningText $script:sourceErrors $script:sourcePartialConnections $script:sourcePartialData $script:sourceCodexIncomplete $true
  if(-not $expectedWarning -and $warning.Count -ne 0){throw 'A hidden compact source warning is still visible.'}
  if(-not $expectedWarning -and $PreviewActiveTasks -eq 0 -and $PreviewWarningProvider -eq 'codex'){
   $empty=@($compactTasksPanel.Children|Where-Object {$_ -is [Windows.Controls.TextBlock] -and $_.Text -ceq (Tr 'Нет отображаемых задач')})
   if($empty.Count -ne 1){throw 'The partial Codex empty state must not claim that no tasks are active.'}
  }
  if($expectedWarning){
   if($warning.Count -ne 1 -or $warning[0].Text -cne $expectedWarning -or $warning[0].TextTrimming -ne 'CharacterEllipsis' -or [string]$warning[0].Tag.Text -cne $expectedWarning){throw 'The compact source warning or its full-text hint is missing or incorrect.'}
   $warning[0].Measure([Windows.Size]::new($compactTasksPanel.ActualWidth,[double]::PositiveInfinity))
   $needed=$warning[0].DesiredSize.Height-$warning[0].Margin.Top-$warning[0].Margin.Bottom
   $bounds=$warning[0].TransformToAncestor($compactView).TransformBounds([Windows.Rect]::new(0,0,$warning[0].ActualWidth,$warning[0].ActualHeight))
   if($warning[0].ActualHeight+0.5 -lt $needed -or $bounds.Bottom -gt $compactView.ActualHeight+0.5){throw 'The compact source warning is clipped.'}
    $warningInset=22
    if($PreviewProviderLabelsUiTest -and [Math]::Abs($warning[0].TranslatePoint([Windows.Point]::new(0,0),$compactTasksPanel).X-$warningInset) -gt 0.5){throw 'The compact source warning is not aligned with the activity text.'}
  }
 }
 if($PreviewTabsUiTest){
  if($providerTabsPanel.Children.Count -ne 7 -or $providerTabsScroll.ScrollableWidth -le 0){throw 'The six-provider tab row must overflow in one scrollable row.'}
  $providerTabsScroll.ScrollToHorizontalOffset($providerTabsScroll.ScrollableWidth);$window.UpdateLayout()
  $endOffset=$providerTabsScroll.HorizontalOffset
  if($endOffset -le 0){throw 'The provider tab row did not scroll horizontally.'}
  $lastTab=@($providerTabsPanel.Children|Where-Object {[string]$_.Tag -eq 'opencode'}|Select-Object -First 1)
  if($lastTab.Count -ne 1){throw 'The last provider tab is missing.'}
  $lastTab[0].RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Button]::ClickEvent));$window.UpdateLayout()
  if($script:selectedProvider -ne 'opencode' -or @($script:lastTasks).Count -ne 1 -or $providerTabsScroll.HorizontalOffset -le 0){throw 'The last provider tab did not select its task while remaining visible.'}
  $expectedTitle=if($script:resolvedLanguage -eq 'en'){'OpenCode task'}else{'Задача OpenCode'}
  $expectedActivity=Tr 'Выполняет действие'
  if((Localized-TaskTitle $script:lastTasks[0]) -cne $expectedTitle -or (Localized-TaskActivity $script:lastTasks[0]) -cne $expectedActivity){throw 'The generated provider preview is not localized.'}
  Update-View;$window.UpdateLayout()
  if($providerTabsScroll.HorizontalOffset -le 0){throw 'Refreshing the tasks reset the horizontal tab scroll.'}
  Write-Output 'Provider tabs: overflow, selection and scroll preservation verified.'
 }
 if($PreviewPlanUiTest){
  if($script:resolvedLanguage -eq 'en'){
   if((Plan-StepCount 1) -cne '1 step' -or (Plan-StepCount 2) -cne '2 steps'){throw 'English step-count forms differ.'}
  }elseif((Plan-StepCount 1) -cne '1 этап' -or (Plan-StepCount 2) -cne '2 этапа' -or (Plan-StepCount 11) -cne '11 этапов' -or (Plan-StepCount 21) -cne '21 этап'){throw 'Russian step-count forms differ.'}
  function Find-PlanText($parent,[string]$expected){
   if($parent -is [Windows.Controls.TextBlock] -and $parent.Text -ceq $expected -and $parent.IsVisible){return $true}
   for($index=0;$index -lt [Windows.Media.VisualTreeHelper]::GetChildrenCount($parent);$index++){
    if(Find-PlanText ([Windows.Media.VisualTreeHelper]::GetChild($parent,$index)) $expected){return $true}
   }
   return $false
  }
  $root=if($script:isCompact){$compactTasksPanel}else{$tasksPanel}
  $expectedProgress=if($script:resolvedLanguage -eq 'en'){'Step 5 of 8'}else{'Этап 5 из 8'}
  if(-not $PreviewPlanUnconfirmed -and -not (Find-PlanText $root $expectedProgress)){throw 'The current plan step is not displayed.'}
  if($PreviewPlanUnconfirmed -and (Find-PlanText $root $expectedProgress)){throw 'An unconfirmed plan must not claim a current step.'}
  if($PreviewPlanUnconfirmed){
   $expected=if($script:isCompact){Tr 'План не подтверждён'}else{(Tr 'План не подтверждён')+' · 8'+(Tr ' этапов')+' · '+$script:lastAllTasks[0].Updated.ToString('HH:mm')}
   if(-not (Find-PlanText $root $expected)){throw 'The previous plan is not visibly marked unconfirmed.'}
  }
  Write-Output 'Plan UI: current step and confirmation state verified.'
 }
 if($PreviewLanguageUiTest){
  $sourceTask=[PSCustomObject]@{Provider='codex';Title='Моя исходная задача';Activity='Моё исходное описание';ActivityGenerated=$false;Status='В работе'}
  Show-SettingsView
  $englishLanguageButton.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Button]::ClickEvent))
  if((Load-LanguageMode) -ne 'en' -or $window.FindName('SettingsHeading').Text -cne 'Settings' -or $window.FindName('LanguageHeading').Text -cne 'Language'){throw 'English selection did not update and persist the settings UI.'}
  $englishPreview=@($script:lastAllTasks | Where-Object Id -eq 'preview-0')
  if($englishPreview.Count -ne 1 -or $englishPreview[0].Title -cne 'Create a task progress indicator'){throw 'The synthetic task did not follow the selected language.'}
  if((Localized-TaskTitle $sourceTask) -cne $sourceTask.Title -or (Localized-TaskActivity $sourceTask) -cne $sourceTask.Activity){throw 'Language selection changed source task text.'}
  Apply-Theme 'light' $true
  if((Load-LanguageMode) -ne 'en'){throw 'Saving a theme overwrote the language preference.'}
  $russianLanguageButton.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Button]::ClickEvent))
  if((Load-LanguageMode) -ne 'ru' -or $window.FindName('SettingsHeading').Text -cne 'Настройки'){throw 'Russian selection did not update and persist the settings UI.'}
  $systemLanguageButton.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Button]::ClickEvent))
  if((Load-LanguageMode) -ne 'system' -or $script:resolvedLanguage -ne (Resolve-Language 'system')){throw 'System language selection did not persist or resolve correctly.'}
  $claudeRetentionDaysCombo.SelectedIndex=29
  $claudeRetentionSizeCombo.SelectedIndex=99
  $retention=Load-ClaudeRetentionSettings
  if(-not $retention.Valid -or $retention.Days -ne 30 -or $retention.MaximumMB -ne 100 -or (Load-LanguageMode) -ne 'system'){throw 'Claude retention controls did not save independent values.'}
  Apply-Theme $initialTheme $false
  Apply-Language $initialLanguage $false
  Show-TasksView
  $window.UpdateLayout()
  Write-Output 'Language UI: live switching, system mode, persistence and untouched task text verified.'
 }
 if($PreviewMotionUiTest){
  function Find-MotionElement($parent,[string]$kind,[string]$expected){
   if($kind -eq "indicator" -and $parent -is [Windows.Controls.Canvas] -and $parent.Tag -ceq "ActivityIndicator" -and $parent.IsVisible){return $parent}
   if($kind -eq "text" -and $parent -is [Windows.Controls.TextBlock] -and $parent.Text -ceq $expected -and $parent.IsVisible){return $parent}
   for($index=0;$index -lt [Windows.Media.VisualTreeHelper]::GetChildrenCount($parent);$index++){
    $found=Find-MotionElement ([Windows.Media.VisualTreeHelper]::GetChild($parent,$index)) $kind $expected
    if($null -ne $found){return $found}
   }
   return $null
  }
  $previewRoot=if($script:isCompact){$compactTasksPanel}else{$tasksPanel}
  $indicator=Find-MotionElement $previewRoot "indicator" ""
  $activity=Find-MotionElement $previewRoot "text" ([string]$script:lastAllTasks[0].Activity)
  $title=Find-MotionElement $previewRoot "text" ([string]$script:lastAllTasks[0].Title)
  if($null -eq $indicator -or $null -eq $activity -or $null -eq $title){throw "The task activity indicator, action or title is missing."}
  if($script:isCompact){
   if($title.FontSize -ne 13.5 -or $activity.FontSize -ne 11.5){throw "The compact title must be 2 DIP larger than the activity."}
   $expectedLabel=Progress-Label $script:lastAllTasks[0]
   if($expectedLabel){$label=Find-MotionElement $previewRoot "text" $expectedLabel;if($null -eq $label -or $label.FontSize -ne 13.5){throw "The compact progress label must match the title font size."}}
  }
  if($script:isCompact -and $compactTasksPanel.Children[0].Children[0].Children.Count -ne 2){throw "The previous title indicator was not removed."}
  $mark=$indicator.Children[0];$geometry=$mark.Data
  $expectAnimation=[bool]$script:lastAllTasks[0].Active -and $script:motionEnabled
  if($geometry -isnot [Windows.Media.RectangleGeometry] -or $geometry.RadiusX -ne 2 -or $geometry.RadiusY -ne 2 -or -not $mark.RenderTransform.Value.IsIdentity){throw "The activity indicator must retain circular ends while moving."}
  if($geometry.HasAnimatedProperties -ne $expectAnimation){throw "The activity animation does not match task state."}
  $markPoint=$indicator.TranslatePoint([Windows.Point]::new(0,0),$window);$textPoint=$activity.TranslatePoint([Windows.Point]::new(0,0),$window);$titlePoint=$title.TranslatePoint([Windows.Point]::new(0,0),$window)
  $expectedTextOffset=if($script:isCompact){22}else{$script:planMarkerColumnWidth+$script:planTextInset}
  if([Math]::Abs($indicator.Width-16) -gt 0.01 -or [Math]::Abs($indicator.Height-16) -gt 0.01 -or [Math]::Abs($markPoint.X-$titlePoint.X) -gt 0.5 -or [Math]::Abs(($markPoint.X+$expectedTextOffset)-$textPoint.X) -gt 0.5 -or $markPoint.Y -le $titlePoint.Y){throw "The activity indicator must use a 16 by 16 canvas aligned under the title and before the action."}
  $opticalCenter=$textPoint.Y+[Math]::Min($activity.ActualHeight,$activity.LineHeight)/2+1
  if([Math]::Abs(($markPoint.Y+8)-$opticalCenter) -gt 1){throw "The activity indicator is not optically aligned with the first text line."}
  Write-Output "Activity motion UI: placement, task state and motion preference verified."
 }
 if($PreviewActivityUiTest){
  if($script:lastAllTasks.Count -ne 1 -or $script:lastAllTasks[0].Activity -ne (Preview-Text 'Проверяю стабильность снимков' 'Checking screenshot stability')){throw "The preview task did not expose its current activity."}
  $stepCount=@($script:lastAllTasks[0].Steps | Where-Object {$null -ne $_}).Count
  if($PreviewScenario -eq "planned" -and $stepCount -eq 0){throw "The planned preview has no steps."}
  if($PreviewScenario -eq "unplanned" -and ($stepCount -ne 0 -or $script:lastAllTasks[0].ProgressKind -ne "none")){throw "The unplanned preview invented a plan or percentage."}
  function Find-PreviewActivity($parent){
   if($parent -is [Windows.Controls.TextBlock] -and $parent.Text -eq (Preview-Text 'Проверяю стабильность снимков' 'Checking screenshot stability') -and $parent.IsVisible){return $true}
   for($index=0;$index -lt [Windows.Media.VisualTreeHelper]::GetChildrenCount($parent);$index++){
    if(Find-PreviewActivity ([Windows.Media.VisualTreeHelper]::GetChild($parent,$index))){return $true}
   }
   return $false
  }
  if(-not (Find-PreviewActivity $(if($script:isCompact){$compactTasksPanel}else{$tasksPanel}))){throw "The current activity is not visible in the task view."}
  Write-Output "Activity UI: short current status and requested plan mode verified."
 }
 if($PreviewFocusUiTest){
  $PreviewUnconfirmed=$true;$script:fingerprint="";Update-View
  if($script:lastAllTasks.Count -ne 1 -or $script:lastAllTasks[0].Active){throw "The unconfirmed preview was not prepared."}
  $script:compactTaskId="preview-0";$script:selectedProvider="codex";$PreviewActiveTasks=2
  $script:fingerprint="";Update-View;$window.UpdateLayout()
  if($script:compactTaskId -ne "preview-1" -or $script:lastAllTasks[0].Id -ne "preview-1"){throw "A new task did not take compact focus and first position."}
  if($script:lastTasks.Count -ne 1 -or $script:lastTasks[0].Id -ne "preview-0"){throw "The expanded provider filter was not preserved."}
  $script:compactTaskId="preview-0";Update-View
  if($script:compactTaskId -ne "preview-0"){throw "A normal refresh changed the user's manual compact selection."}
  $script:compactTaskId="preview-1";Render-CompactTasks $script:lastAllTasks;$window.UpdateLayout()
  Write-Output "Compact focus UI: new task, provider isolation and manual selection verified."
 }
 if($PreviewUpdateUiTest){
  if($updateOverlay.Visibility -ne 'Visible' -or $updateVersionText.Text -ne 'Версия 0.3.0-alpha доступна для скачивания'){throw 'Update dialog content is incorrect.'}
  $updateLaterButton.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Button]::ClickEvent))
  Show-PendingUpdate
  if($updateOverlay.Visibility -ne 'Collapsed'){throw 'Dismissed update returned during this session.'}
  $script:dismissedUpdate='';Set-CompactMode $true;Show-PendingUpdate
  if($updateOverlay.Visibility -ne 'Collapsed'){throw 'Update appeared while compact.'}
  Set-CompactMode $false
  if($updateOverlay.Visibility -ne 'Visible'){throw 'Deferred update did not appear after expanding.'}
  $bad=[PSCustomObject]@{Version='9.0.0';Url='https://evil.example/setup.exe'}
  $script:availableUpdate=$bad;Invoke-UpdateDownload
  if($updateOpenError.Visibility -ne 'Visible'){throw 'Untrusted download URL was not rejected.'}
  $script:availableUpdate=$null;$script:dismissedUpdate='';$updateOverlay.Visibility='Collapsed'
  $previewJson='[{"tag_name":"v0.3.0-alpha","draft":false,"assets":[{"name":"app.exe","browser_download_url":"https://github.com/trueakaru-stack/ai-task-monitor/releases/download/v0.3.0-alpha/app.exe"}]}]'
  $previewFoundRelease=Find-PlatformUpdate $previewJson $script:currentVersion 'windows'
  $script:updateParser=[PowerShell]::Create()
  [void]$script:updateParser.AddScript('param($update) [PSCustomObject]@{Update=$update}').AddArgument($previewFoundRelease)
  $script:updateParserRequest=$script:updateParser.BeginInvoke()
  if(-not $script:updateParserRequest.AsyncWaitHandle.WaitOne(3000)){throw 'Synthetic update parser timed out.'}
  Invoke-UpdateCheckTick
  if($updateOverlay.Visibility -ne 'Visible' -or $script:availableUpdate.Version -ne '0.3.0-alpha'){throw 'Asynchronous release result did not reach the dialog.'}
  $window.UpdateLayout()
  Write-Output 'Update UI: asynchronous result, copy, link rejection, dismissal and compact deferral verified.'
 }
 if($PreviewAboutUiTest){
  $expectedVersion=$(if($script:resolvedLanguage -eq 'en'){'AI task monitor · version '}else{'AI task monitor · версия '})+$script:currentVersion.Replace('-',' ')
  $expectedProviders=if($script:resolvedLanguage -eq 'en'){'AI Task Monitor shows tasks and available progress information. Local sources: Codex, Claude Code, OpenCode, DeepSeek Harness, Kimi Code and Hermes Agent. Codex cloud tasks are also available with unconfirmed status.'}else{'AI Task Monitor показывает задачи и доступные сведения об их ходе. Локальные источники: Codex, Claude Code, OpenCode, DeepSeek Harness, Kimi Code и Hermes Agent. Для Codex также доступны облачные задачи с неподтверждённым статусом.'}
  if($aboutView.Visibility -ne "Visible" -or $aboutHeading.Text -ne (Tr 'О приложении') -or $aboutVersionText.Text -ne $expectedVersion -or
     $aboutProviders.Text -cne $expectedProviders){
   throw "The About page does not expose the expected content."
  }
  $aboutBackButton.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Button]::ClickEvent))
  if($settingsView.Visibility -ne "Visible" -or $aboutView.Visibility -ne "Collapsed"){throw "The About back action did not return to settings."}
  $feedbackEmailBox.SelectAll()
  if($feedbackEmailBox.Selection.Text.Trim() -cne 'truea.k.a.ru@gmail.com'){throw 'The feedback address cannot be selected for copying.'}
  $window.UpdateLayout()
  $emailFirst=$feedbackEmailLink.ContentStart.GetCharacterRect([Windows.Documents.LogicalDirection]::Forward)
  $emailLast=$feedbackEmailLink.ContentEnd.GetCharacterRect([Windows.Documents.LogicalDirection]::Backward)
  if($feedbackEmailBox.ActualWidth -lt 100 -or [Math]::Abs($emailFirst.Top-$emailLast.Top) -gt 1){throw 'The feedback address must remain on a single line.'}
  $copyPosition=$feedbackCopyButton.TranslatePoint([Windows.Point]::new(0,0),$settingsScroll)
  $emailEnd=$feedbackEmailBox.TranslatePoint([Windows.Point]::new($emailLast.Right,0),$settingsScroll)
  $glyphPosition=$feedbackCopyGlyph.TranslatePoint([Windows.Point]::new(0,0),$settingsScroll)
  $glyphTypeface=[Windows.Media.Typeface]::new($feedbackCopyGlyph.FontFamily,$feedbackCopyGlyph.FontStyle,$feedbackCopyGlyph.FontWeight,$feedbackCopyGlyph.FontStretch)
  $glyphMetrics=[Windows.Media.FormattedText]::new($feedbackCopyGlyph.Text,[Globalization.CultureInfo]::CurrentUICulture,[Windows.FlowDirection]::LeftToRight,$glyphTypeface,$feedbackCopyGlyph.FontSize,[Windows.Media.Brushes]::Black,[Windows.Media.VisualTreeHelper]::GetDpi($window).PixelsPerDip)
  $glyphInk=$glyphMetrics.BuildGeometry([Windows.Point]::new(0,0)).Bounds
  $glyphTextOffset=if($feedbackCopyGlyph.TextAlignment -eq [Windows.TextAlignment]::Center){($feedbackCopyGlyph.ActualWidth-$glyphMetrics.WidthIncludingTrailingWhitespace)/2}else{0}
  $glyphInkLeft=$glyphPosition.X+$glyphTextOffset+$glyphInk.Left
  $glyphInkCenter=$glyphInkLeft+$glyphInk.Width/2
  $glyphInkCenterY=$glyphPosition.Y+$glyphInk.Top+$glyphInk.Height/2
  if([Math]::Abs(($glyphInkLeft-$emailEnd.X)-16) -gt 2){throw 'The feedback copy icon must be 16 pixels from the email text.'}
  if([Math]::Abs($glyphInkCenter-($copyPosition.X+$feedbackCopyButton.ActualWidth/2)) -gt 1){throw 'The feedback copy icon must be centered in its button.'}
  if([Math]::Abs($glyphInkCenterY-($copyPosition.Y+$feedbackCopyButton.ActualHeight/2)) -gt 1){throw 'The feedback copy icon must be vertically centered in its button.'}
  if($feedbackCopyButton.ActualWidth -lt 24 -or $copyPosition.X -lt 0 -or $copyPosition.X+$feedbackCopyButton.ActualWidth -gt $settingsScroll.ViewportWidth+1){throw 'The feedback copy action is clipped.'}
  if([Windows.Automation.AutomationProperties]::GetName($feedbackCopyButton) -cne (Tr 'Скопировать адрес') -or -not $feedbackCopyButton.IsTabStop){throw 'The feedback copy action is not accessible.'}
  $script:previewClipboardText='';$script:previewClipboardFailure=$false
  $feedbackCopyButton.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Button]::ClickEvent))
  if($script:previewClipboardText -cne 'truea.k.a.ru@gmail.com'){throw 'The copy action did not request the feedback address.'}
  $script:previewClipboardFailure=$true
  $feedbackCopyButton.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Button]::ClickEvent))
  if($feedbackError.Visibility -ne 'Visible' -or $feedbackError.Text -cne (Tr 'Не удалось скопировать адрес. Выделите его и скопируйте вручную.')){throw 'A clipboard error was not shown.'}
  $script:previewClipboardFailure=$false;$feedbackError.Visibility='Collapsed'
  $script:previewFeedbackClicks=0
  $feedbackEmailLink.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Documents.Hyperlink]::ClickEvent))
  if($script:previewFeedbackClicks -ne 1){throw 'The feedback address does not open the feedback action.'}
  if((Get-FeedbackUri) -notmatch '^mailto:truea\.k\.a\.ru@gmail\.com\?subject=' -or (Get-FeedbackUri) -match '&body='){throw "The feedback draft is not private or correctly addressed."}
  if($script:isStoreEdition){
   if(-not $aboutUpdatesText.Text.Contains('Microsoft Store') -or $aboutUpdatesText.Text.Contains('GitHub')){throw 'Store edition update description is incorrect.'}
   Invoke-UpdateCheckTick
   if($null -ne $script:updateCancellation -or $null -ne $script:updateRequest){throw 'Store edition must not request GitHub updates.'}
  }elseif(-not $aboutUpdatesText.Text.Contains('GitHub')){throw 'Standalone update description is incorrect.'}
  if($settingsView.Visibility -ne "Visible" -or $aboutView.Visibility -ne "Collapsed"){throw "Settings and About cannot be visible together."}
  $aboutSettingsButton.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Button]::ClickEvent))
  if($aboutView.Visibility -ne "Visible" -or $settingsView.Visibility -ne "Collapsed"){throw "The About entry did not open the page."}
  $window.Height=520; $window.UpdateLayout()
  $window.Dispatcher.Invoke([Action]{},[Windows.Threading.DispatcherPriority]::ApplicationIdle)
  $window.UpdateLayout()
  if($aboutScroll.ScrollableHeight -le 0){throw "About content must scroll in a small window."}
  $aboutScroll.ScrollToEnd();$window.UpdateLayout()
  if($aboutScroll.VerticalOffset -le 0){throw "About scrolling did not reach the content."}
  $window.Height=760; Show-AboutView; $window.UpdateLayout()
  Write-Output "About UI: content, navigation, isolation and small-window scrolling verified."
 }
 if($PreviewIconUiTest){
  if(-not $script:shellIdentityAvailable -or $null -eq $window.Icon){throw "Application icon or shell identity is unavailable."}
  $handle=[Windows.Interop.WindowInteropHelper]::new($window).Handle
  if([AITaskMonitor.Windows.AppShellIdentity]::ReadProperty($handle,5) -cne [AITaskMonitor.Windows.AppShellIdentity]::AppId){throw "The application window has no taskbar identity."}
  if([AITaskMonitor.Windows.AppShellIdentity]::ReadProperty($handle,3) -cne ($iconPath+",0")){throw "The application window has no taskbar icon resource."}
  foreach($titleIconName in @("ExpandedTitleIcon","CompactTitleIcon")){
   $titleIcon=$window.FindName($titleIconName)
   if($titleIcon.Visibility -ne "Visible" -or $null -eq $titleIcon.Source -or $titleIcon.Width -ne 16 -or $titleIcon.Height -ne 16){throw "The title-bar icon is unavailable."}
  }
  Write-Output "Application icon: window identity and both title-bar icons verified in the real WPF view."
 }
 if($PreviewClaudeLoopUiTest){
  if($null -eq $script:claudeLoopChannel -or $null -eq $script:diagnosticRuntime){throw 'The synthetic Claude loop channel is unavailable.'}
  function Send-PreviewClaudeLoop([string]$session,[int]$number,[string]$kind){
   $testEvent=[PSCustomObject]@{
    session_id=$session;tool_use_id=('synthetic-'+$session+'-'+$number);tool_name='Bash';cwd='synthetic-private-project'
    tool_input=[PSCustomObject]@{command='synthetic-private-command'};is_interrupt=$false;error="Exit code 7`nsynthetic-private-output"
    hook_event_name=$(if($kind -eq 'start'){'PreToolUse'}else{'PostToolUseFailure'})
   }
   $hookStart=[Diagnostics.ProcessStartInfo]::new()
   $hookStart.FileName=Join-Path $env:WINDIR 'System32\WindowsPowerShell\v1.0\powershell.exe'
   $hookStart.Arguments='-NoProfile -ExecutionPolicy Bypass -File "'+(Join-Path $PSScriptRoot 'ClaudeTaskHook.ps1')+'" -LoopTestPipe '+$PreviewClaudeLoopPipe
   $hookStart.UseShellExecute=$false;$hookStart.CreateNoWindow=$true
   $hookStart.RedirectStandardInput=$true;$hookStart.RedirectStandardOutput=$true;$hookStart.RedirectStandardError=$true
   $hookStart.EnvironmentVariables['LOCALAPPDATA']=$previewDataPath
   $hookStart.EnvironmentVariables['AI_TASK_MONITOR_AUDIT']='1'
   $hookStart.EnvironmentVariables['AI_TASK_MONITOR_AUDIT_CHANNEL']='1'
   $hook=[Diagnostics.Process]::Start($hookStart)
   try{
    $hook.StandardInput.WriteLine(($testEvent|ConvertTo-Json -Compress -Depth 4));$hook.StandardInput.Close()
    if(-not $hook.WaitForExit(5000) -or $hook.ExitCode -ne 0 -or $hook.StandardOutput.ReadToEnd()){throw 'The synthetic Claude hook failed.'}
    $transportAudit=$hook.StandardError.ReadToEnd().Trim()
   }finally{$hook.Dispose()}
   $watch=[Diagnostics.Stopwatch]::StartNew()
   do{
    Sync-ClaudeLoopChannel
    if($script:claudeLoopStates.ContainsKey($session)){
     $state=$script:claudeLoopStates[$session]
     if(($kind -eq 'start' -and $state.InFlight.ContainsKey($testEvent.tool_use_id)) -or ($kind -eq 'failed' -and $state.Times.Count -eq $number)){return}
    }
    Start-Sleep -Milliseconds 15
   }while($watch.ElapsedMilliseconds -lt 2000)
   throw ('A synthetic Claude loop event was not applied: session='+$session+' kind='+$kind+' number='+$number+' transport='+$transportAudit)
  }
  for($number=1;$number -le 5;$number++){
   Send-PreviewClaudeLoop 'preview-1' $number 'start'
   Send-PreviewClaudeLoop 'preview-1' $number 'failed'
  }
  if(-not $script:claudeLoopStates['preview-1'].Warning){throw 'The Claude warning did not reach the task.'}
  if($PreviewActiveTasks -ge 3){
   for($number=1;$number -le 3;$number++){
    Send-PreviewClaudeLoop 'preview-2' $number 'start'
    Send-PreviewClaudeLoop 'preview-2' $number 'failed'
   }
   if($script:claudeLoopStates['preview-2'].Warning){throw 'A separate Claude session received the warning.'}
  }
  $script:fingerprint='';Update-View
  if($script:isCompact){$script:compactTaskId='preview-1';Render-CompactTasks $script:lastAllTasks}
  $window.UpdateLayout()
  $claudeTask=@($script:lastTasks|Where-Object {$_.Provider -eq 'claude' -and $_.Id -eq 'preview-1'})
  if($claudeTask.Count -ne 1 -or $null -eq (Get-LoopWarning $claudeTask[0])){throw 'The Claude task did not expose its warning.'}
  $realId=$claudeTask[0].PSObject.Copy();$realId.Id='claude:preview-1'
  if($null -eq (Get-LoopWarning $realId)){throw 'The real Claude task identifier did not expose its warning.'}
  $inactive=$claudeTask[0].PSObject.Copy();$inactive.Active=$false
  if($null -ne (Get-LoopWarning $inactive)){throw 'An unconfirmed task exposed a live warning.'}
  function Find-ClaudeLoopDismiss($parent){
   if($parent -is [Windows.Controls.Button] -and $parent.IsVisible -and [Windows.Automation.AutomationProperties]::GetName($parent).StartsWith('Скрыть предупреждение о возможном цикле')){return $parent}
   for($index=0;$index -lt [Windows.Media.VisualTreeHelper]::GetChildrenCount($parent);$index++){
    $match=Find-ClaudeLoopDismiss ([Windows.Media.VisualTreeHelper]::GetChild($parent,$index))
    if($null -ne $match){return $match}
   }
   return $null
  }
  $dismiss=Find-ClaudeLoopDismiss $window
  if($null -ne $dismiss){throw 'The Claude loop warning must not have a dismiss action.'}
  function Find-VisibleClaudeLoopPart($parent,[string]$id){
   if($parent -is [Windows.FrameworkElement] -and $parent.IsVisible -and [Windows.Automation.AutomationProperties]::GetAutomationId($parent) -ceq $id){return $parent}
   for($childIndex=0;$childIndex -lt [Windows.Media.VisualTreeHelper]::GetChildrenCount($parent);$childIndex++){
    $match=Find-VisibleClaudeLoopPart ([Windows.Media.VisualTreeHelper]::GetChild($parent,$childIndex)) $id
    if($null -ne $match){return $match}
   }
   return $null
  }
  $labelId=if($script:isCompact){'compact-loop-warning'}else{'expanded-loop-warning'}
  $iconId=if($script:isCompact){'compact-loop-icon'}else{'expanded-loop-icon'}
  if($null -eq (Find-VisibleClaudeLoopPart $window $labelId) -or $null -eq (Find-VisibleClaudeLoopPart $window $iconId)){throw 'The Claude warning or its icon is not visible.'}
  Write-Output 'Claude loop UI: warning, session isolation and presentation verified.'
 }
 if($PreviewJournalRecoveryUiTest){
  Show-SettingsView
  Reveal-JournalSettings
  $window.UpdateLayout()
  if($null -ne $script:diagnosticRuntime -or -not $journalClearButton.IsEnabled){throw "A failed journal must leave the confirmed-clear action available."}
  if($JournalRecoverySnapshotFile){
   $recoveryWidth=[Math]::Max(1,[int][Math]::Ceiling($window.ActualWidth));$recoveryHeight=[Math]::Max(1,[int][Math]::Ceiling($window.ActualHeight))
   $recoveryBitmap=[Windows.Media.Imaging.RenderTargetBitmap]::new($recoveryWidth,$recoveryHeight,96,96,[Windows.Media.PixelFormats]::Pbgra32)
   $recoveryBitmap.Render($window)
   $recoveryEncoder=New-Object Windows.Media.Imaging.PngBitmapEncoder
   $recoveryEncoder.Frames.Add([Windows.Media.Imaging.BitmapFrame]::Create($recoveryBitmap))
   $recoveryStream=[IO.File]::Create($JournalRecoverySnapshotFile)
   try{$recoveryEncoder.Save($recoveryStream)}finally{$recoveryStream.Dispose()}
  }
  $journalClearButton.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Button]::ClickEvent))
  if($journalClearConfirmation.Visibility -ne "Visible"){throw "Journal clearing must require confirmation."}
  $journalConfirmClearButton.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Button]::ClickEvent))
  if($null -eq $script:diagnosticRuntime -or $script:diagnosticError -or $script:journalUiError){throw "Journal access did not recover after confirmed clearing."}
  Show-TasksView
  Write-Output "Journal recovery UI: confirmation and restored access verified."
 }
 if($PreviewLoopUiTest){
  if($PreviewActiveTasks -lt 1 -or -not $PreviewLoopWarning -or -not $DiagnosticDirectory -or $null -eq $script:diagnosticRuntime){throw "Loop UI tests require synthetic tasks and an isolated diagnostic directory."}
  function Find-VisibleLoopDismiss($parent){
   if($parent -is [Windows.Controls.Button] -and $parent.IsVisible -and [Windows.Automation.AutomationProperties]::GetName($parent).StartsWith("Скрыть предупреждение о возможном цикле")){return $parent}
   for($childIndex=0;$childIndex -lt [Windows.Media.VisualTreeHelper]::GetChildrenCount($parent);$childIndex++){
    $match=Find-VisibleLoopDismiss ([Windows.Media.VisualTreeHelper]::GetChild($parent,$childIndex))
    if($null -ne $match){return $match}
   }
   return $null
  }
  $dismiss=Find-VisibleLoopDismiss $window
  if($null -ne $dismiss){throw 'The loop warning must not offer a dismiss button.'}
  function Find-VisibleLoopPart($parent,[string]$id){
   if($parent -is [Windows.FrameworkElement] -and $parent.IsVisible -and [Windows.Automation.AutomationProperties]::GetAutomationId($parent) -ceq $id){return $parent}
   for($childIndex=0;$childIndex -lt [Windows.Media.VisualTreeHelper]::GetChildrenCount($parent);$childIndex++){
    $match=Find-VisibleLoopPart ([Windows.Media.VisualTreeHelper]::GetChild($parent,$childIndex)) $id
    if($null -ne $match){return $match}
   }
   return $null
  }
  $labelId=if($CompactMode){'compact-loop-warning'}else{'expanded-loop-warning'}
  $iconId=if($CompactMode){'compact-loop-icon'}else{'expanded-loop-icon'}
  $loopLabel=Find-VisibleLoopPart $window $labelId;$loopIcon=Find-VisibleLoopPart $window $iconId
  if($null -eq $loopLabel -or $null -eq $loopIcon -or $loopIcon.ActualWidth -ne 16 -or $loopIcon.ActualHeight -ne 16 -or
     $loopIcon.Foreground.Color -ne (Brush $script:palette.Critical).Color){throw 'The loop warning or red 16 by 16 icon is not visible.'}
  $PreviewLoopWarning=$false;$script:fingerprint='';Update-View
  if($null -ne (Get-LoopWarning $script:lastTasks[0])){throw 'The resolved loop warning remained active.'}
  $PreviewLoopWarning=$true;$script:fingerprint='';Update-View
  Show-SettingsView
  $loopThresholdCombo.SelectedIndex=0; $loopWindowCombo.SelectedIndex=0
  $saved=Get-DiagnosticSettings -Directory $script:diagnosticDirectory
  if($saved.LoopThreshold -ne 3 -or $saved.LoopWindowMinutes -ne 1){throw "Loop warning settings did not persist."}
  $loopThresholdCombo.SelectedIndex=7; $loopWindowCombo.SelectedIndex=29
  $saved=Get-DiagnosticSettings -Directory $script:diagnosticDirectory
  if($saved.LoopThreshold -ne 10 -or $saved.LoopWindowMinutes -ne 30){throw "Loop warning maximum settings did not persist."}
  $loopThresholdCombo.SelectedIndex=2; $loopWindowCombo.SelectedIndex=9
  Show-TasksView
  if($CompactMode){Set-CompactMode $true}
  $window.UpdateLayout()
  Write-Output "Loop warning UI: compact and expanded resolution, icons and configurable limits passed."
 }
 if($PreviewMotionDelayMilliseconds -gt 0){
  $motionFrame=New-Object Windows.Threading.DispatcherFrame
  $motionTimer=New-Object Windows.Threading.DispatcherTimer; $motionTimer.Interval=[TimeSpan]::FromMilliseconds($PreviewMotionDelayMilliseconds)
  $motionTimer.Add_Tick({$motionTimer.Stop();$motionFrame.Continue=$false});$motionTimer.Start();[Windows.Threading.Dispatcher]::PushFrame($motionFrame)
  $window.UpdateLayout()
 }
 if($PreviewPlanScrollTop -or $PreviewPlanScrollBottom){
  function Find-PreviewPlanScroller($parent){
   if($parent -is [Windows.Controls.ScrollViewer] -and [Windows.Automation.AutomationProperties]::GetAutomationId($parent) -ceq 'plan-steps-scroll'){return $parent}
   for($index=0;$index -lt [Windows.Media.VisualTreeHelper]::GetChildrenCount($parent);$index++){$found=Find-PreviewPlanScroller ([Windows.Media.VisualTreeHelper]::GetChild($parent,$index));if($null -ne $found){return $found}}
   return $null
  }
  $previewScroller=Find-PreviewPlanScroller $tasksPanel
  if($null -eq $previewScroller -or $previewScroller.ScrollableHeight -le 0 -or $previewScroller.ComputedVerticalScrollBarVisibility -ne [Windows.Visibility]::Visible){throw 'The synthetic plan does not expose a scrollbar.'}
  if($PreviewPlanScrollTop){$previewScroller.ScrollToTop()}else{$previewScroller.ScrollToBottom()}
  $window.UpdateLayout()
  $wanted=if($PreviewPlanScrollTop){0}else{$previewScroller.ScrollableHeight}
  if([Math]::Abs($previewScroller.VerticalOffset-$wanted) -gt 0.5){throw 'The synthetic plan scroll position did not update.'}
  Write-Output ('Showcase plan scroll: offset '+[Math]::Round($previewScroller.VerticalOffset,2)+' of '+[Math]::Round($previewScroller.ScrollableHeight,2)+' px.')
  $previewPresenter=$previewScroller.Template.FindName('PART_ScrollContentPresenter',$previewScroller)
  $previewBar=$previewScroller.Template.FindName('PART_VerticalScrollBar',$previewScroller)
  $previewTrack=if($null -ne $previewBar){$previewBar.Template.FindName('PART_Track',$previewBar)}else{$null}
  $previewThumb=if($null -ne $previewTrack){$previewTrack.Thumb}else{$null}
  $previewThumbSurface=if($null -ne $previewThumb){$previewThumb.Template.FindName('ThumbSurface',$previewThumb)}else{$null}
  if($null -eq $previewPresenter -or $null -eq $previewBar -or $null -eq $previewTrack -or $null -eq $previewThumbSurface){throw 'The synthetic plan scroll geometry is unavailable.'}
  foreach($entry in @(@('scroller',$previewScroller),@('viewport',$previewPresenter),@('bar',$previewBar),@('track',$previewTrack),@('thumb',$previewThumbSurface))){
   $element=$entry[1];$origin=$element.TranslatePoint([Windows.Point]::new(0,0),$window)
   Write-Output ("Showcase "+$entry[0]+': x='+[Math]::Round($origin.X,2)+' y='+[Math]::Round($origin.Y,2)+' width='+[Math]::Round($element.ActualWidth,2)+' height='+[Math]::Round($element.ActualHeight,2))
  }
 }
 $width=[Math]::Max(1,[int][Math]::Ceiling($window.ActualWidth)); $height=[Math]::Max(1,[int][Math]::Ceiling($window.ActualHeight))
 $bitmap=[Windows.Media.Imaging.RenderTargetBitmap]::new($width,$height,96,96,[Windows.Media.PixelFormats]::Pbgra32)
 $bitmap.Render($window)
 $encoder=New-Object Windows.Media.Imaging.PngBitmapEncoder
 $encoder.Frames.Add([Windows.Media.Imaging.BitmapFrame]::Create($bitmap))
 $stream=[IO.File]::Create($SnapshotFile)
 try {$encoder.Save($stream)} finally {$stream.Dispose()}
 if($HintSnapshotFile -and $null -ne $script:previewHintTarget -and $script:previewHintTarget.ToolTip){
  $hint=$script:previewHintTarget.ToolTip
  $hint.StaysOpen=$true
  $hint.IsOpen=$true
  $window.Dispatcher.Invoke([Action]{},[Windows.Threading.DispatcherPriority]::ApplicationIdle)
  Start-Sleep -Milliseconds 180
  $frameOrigin=$window.PointToScreen([Windows.Point]::new(0,0))
  $hintOrigin=$hint.PointToScreen([Windows.Point]::new(0,0))
  $dpi=[Windows.Media.VisualTreeHelper]::GetDpi($window)
  $frameRight=$frameOrigin.X+($window.ActualWidth*$dpi.DpiScaleX)
  $frameBottom=$frameOrigin.Y+($window.ActualHeight*$dpi.DpiScaleY)
  $hintRight=$hintOrigin.X+($hint.ActualWidth*$dpi.DpiScaleX)
  $hintBottom=$hintOrigin.Y+($hint.ActualHeight*$dpi.DpiScaleY)
  $captureLeft=[int][Math]::Floor([Math]::Min($frameOrigin.X,$hintOrigin.X)-12)
  $captureTop=[int][Math]::Floor([Math]::Min($frameOrigin.Y,$hintOrigin.Y)-12)
  $captureRight=[int][Math]::Ceiling([Math]::Max($frameRight,$hintRight)+12)
  $captureBottom=[int][Math]::Ceiling([Math]::Max($frameBottom,$hintBottom)+12)
  $captureWidth=[Math]::Max(1,$captureRight-$captureLeft)
  $captureHeight=[Math]::Max(1,$captureBottom-$captureTop)
  $hintPixelWidth=[Math]::Max(1,[int][Math]::Ceiling($hint.ActualWidth*$dpi.DpiScaleX))
  $hintPixelHeight=[Math]::Max(1,[int][Math]::Ceiling($hint.ActualHeight*$dpi.DpiScaleY))
  $hintRender=[Windows.Media.Imaging.RenderTargetBitmap]::new($hintPixelWidth,$hintPixelHeight,96*$dpi.DpiScaleX,96*$dpi.DpiScaleY,[Windows.Media.PixelFormats]::Pbgra32)
  $hintRender.Render($hint)
  if($HintRawSnapshotFile){
   $rawEncoder=New-Object Windows.Media.Imaging.PngBitmapEncoder
   $rawEncoder.Frames.Add([Windows.Media.Imaging.BitmapFrame]::Create($hintRender))
   $rawStream=[IO.File]::Create($HintRawSnapshotFile)
   try{$rawEncoder.Save($rawStream)}finally{$rawStream.Dispose()}
  }
  $canvas=New-Object Windows.Media.DrawingVisual
  $drawing=$canvas.RenderOpen()
  try{
   $drawing.DrawRectangle((Brush "#111111"),$null,[Windows.Rect]::new(0,0,$captureWidth,$captureHeight))
   $drawing.DrawImage($bitmap,[Windows.Rect]::new($frameOrigin.X-$captureLeft,$frameOrigin.Y-$captureTop,$frameRight-$frameOrigin.X,$frameBottom-$frameOrigin.Y))
   $drawing.DrawImage($hintRender,[Windows.Rect]::new($hintOrigin.X-$captureLeft,$hintOrigin.Y-$captureTop,$hintRight-$hintOrigin.X,$hintBottom-$hintOrigin.Y))
  }finally{$drawing.Close()}
  $capture=[Windows.Media.Imaging.RenderTargetBitmap]::new($captureWidth,$captureHeight,96,96,[Windows.Media.PixelFormats]::Pbgra32)
  $capture.Render($canvas)
  $captureEncoder=New-Object Windows.Media.Imaging.PngBitmapEncoder
  $captureEncoder.Frames.Add([Windows.Media.Imaging.BitmapFrame]::Create($capture))
  $memory=New-Object IO.MemoryStream
  try{
   $captureEncoder.Save($memory);$memory.Position=0
   $hintBitmap=[Drawing.Bitmap]::new($memory)
   $hintGraphics=[Drawing.Graphics]::FromImage($hintBitmap)
   try{
    $pointer=$script:previewHintTarget.PointToScreen([Windows.Point]::new($script:previewHintTarget.ActualWidth/2,$script:previewHintTarget.ActualHeight/2))
    $cursorSize=[Windows.Forms.SystemInformation]::CursorSize
    [Windows.Forms.Cursors]::Arrow.Draw($hintGraphics,[Drawing.Rectangle]::new([int]($pointer.X-$captureLeft),[int]($pointer.Y-$captureTop),$cursorSize.Width,$cursorSize.Height))
    $hintBitmap.Save($HintSnapshotFile,[Drawing.Imaging.ImageFormat]::Png)
   }finally{$hintGraphics.Dispose();$hintBitmap.Dispose()}
  }finally{$memory.Dispose();$hint.IsOpen=$false}
 }
 if($SettingsSnapshotFile -or $JournalDropdownSnapshotFile){
  Show-SettingsView
  if($PreviewCloudUiTest){
   if(-not $script:codexCloudModulesAvailable){throw 'Cloud UI fixture requires its runtime module.'}
   Set-CodexCloudControllerEnabled $script:codexCloudController $false
   Update-CodexCloudSourceSettings
   $codexCloudSourceAction.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Button]::ClickEvent))
   if(-not $script:codexCloudController.Enabled -or -not (Load-CodexCloudEnabled) -or $null -ne $script:codexCloudController.Request){throw 'Cloud opt-in did not save safely in the synthetic preview.'}
   $codexCloudSourceAction.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Button]::ClickEvent))
   if($script:codexCloudController.Enabled -or (Load-CodexCloudEnabled)){throw 'Cloud disconnect did not save in the synthetic preview.'}
   Write-Output 'Codex cloud: isolated opt-in and disconnect controls verified.'
  }
  if($PreviewCloudState){
   if(-not $script:codexCloudModulesAvailable){throw 'Cloud preview requires its runtime module.'}
   $script:codexCloudController.Enabled=$PreviewCloudState -ne 'disconnected'
   $script:codexCloudController.Scanned=$PreviewCloudState -in @('connected','partial')
   $script:codexCloudController.LastError=if($PreviewCloudState -eq 'error'){'unavailable'}else{''}
   $script:codexCloudController.Partial=$PreviewCloudState -eq 'partial'
   Update-CodexCloudSourceSettings
  }
  if($PreviewKimiUiTest){
   if(-not $script:kimiModulesAvailable){throw 'Kimi UI fixture requires its runtime module.'}
   $script:kimiController.Scanned=$true;$script:kimiController.LastError='';$script:kimiController.State='disconnected'
   Update-KimiSourceSettings
   if(-not $kimiSourceAction.IsEnabled -or $kimiSourceStatus.Text -cne (Tr 'Плагин не установлен')){throw 'Kimi manual installation action is incorrect.'}
   $script:kimiPreviewCopied=''
   $kimiSourceAction.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Button]::ClickEvent))
   if($script:kimiPreviewCopied -cne [IO.Path]::GetFullPath((Join-Path $PSScriptRoot 'integrations\kimi-plugin'))){throw 'Kimi action did not copy the plugin path.'}
   $script:kimiController.State='connected';Update-KimiSourceSettings
   if($kimiSourceStatus.Text -cne (Tr 'Плагин включён')){throw 'Kimi enabled state is incorrect.'}
   $script:kimiController.State='disabled';Update-KimiSourceSettings
   if($kimiSourceStatus.Text -cne (Tr 'Плагин отключён')){throw 'Kimi disabled state is incorrect.'}
   $script:kimiController.LastError='operation-failed';Update-KimiSourceSettings
   if($kimiSourceAction.IsEnabled -or $kimiSourceError.Visibility -ne 'Visible'){throw 'Kimi error state is incorrect.'}
   Write-Output 'Kimi manual setup: isolated path action and source states verified.'
  }
  if($PreviewKimiState){
   if(-not $script:kimiModulesAvailable){throw 'Kimi preview requires its runtime module.'}
   $script:kimiController.Scanned=$true
   $script:kimiController.State=if($PreviewKimiState -eq 'error'){'disconnected'}else{$PreviewKimiState}
   $script:kimiController.LastError=if($PreviewKimiState -eq 'error'){'operation-failed'}else{''}
   Update-KimiSourceSettings
  }
  if($PreviewDeepSeekUiTest){
   if(-not $script:deepSeekModulesAvailable){throw 'DeepSeek UI fixture requires its runtime module.'}
   $script:deepSeekController.Scanned=$true;$script:deepSeekController.LastError=''
   $script:deepSeekController.Profiles=@([PSCustomObject]@{Name='Profile One';State='disconnected'},[PSCustomObject]@{Name='Profile Two';State='connected'},[PSCustomObject]@{Name='desktop';State='error';Error='operation-failed'})
   Update-DeepSeekSourceSettings
   $deepSeekProfileCombo.SelectedItem='Profile One'
   Update-DeepSeekSourceSettings
   if([string]$deepSeekSourceAction.Tag -cne 'Install' -or -not $deepSeekSourceAction.IsEnabled){throw 'DeepSeek disconnected profile action is incorrect.'}
   $deepSeekProfileCombo.SelectedItem='Profile Two'
   Update-DeepSeekSourceSettings
   if([string]$deepSeekSourceAction.Tag -cne 'Remove' -or -not $deepSeekSourceAction.IsEnabled){throw 'DeepSeek connected profile action is incorrect.'}
   $deepSeekProfileCombo.SelectedItem='desktop'
   Update-DeepSeekSourceSettings
   if($deepSeekSourceAction.IsEnabled -or $deepSeekSourceError.Visibility -ne 'Visible' -or $deepSeekSourceError.Text -cne (Tr 'Не удалось проверить профиль DeepSeek Harness.')){throw 'DeepSeek profile error is not shown accurately.'}
   $script:deepSeekController.Profiles[2].Error='unsupported-desktop'
   Update-DeepSeekSourceSettings
   if($deepSeekSourceAction.IsEnabled -or $deepSeekSourceError.Text -cne (Tr 'Профиль DeepSeek Desktop пока не поддерживается.')){throw 'The DeepSeek Desktop profile must be unavailable.'}
   if(-not $PreviewDeepSeekErrorUiTest){$deepSeekProfileCombo.SelectedItem='Profile Two';Update-DeepSeekSourceSettings}
  }
  if($PreviewHermesState -or $PreviewHermesUiTest){
   $previewHermesContext=[PSCustomObject]@{
    Python='C:\Users\Тест О''Брайен\.hermes\hermes-agent\venv\Scripts\python.exe'
    Assets='C:\Program Files\AI Task Monitor\integrations'
    Home='C:\Users\Тест О''Брайен\.hermes'
    Project='C:\Users\Тест О''Брайен\.hermes\hermes-agent'
   }
   $longHermesRoot='C:\Users\Тестовый Пользователь\'+('long-folder\'*5)+'.hermes'
   $longHermesContext=[PSCustomObject]@{
    Python=($longHermesRoot+'\hermes-agent\venv\Scripts\python.exe')
    Assets=('C:\Program Files\AI Task Monitor\'+('long-folder\'*5)+'integrations')
    Home=$longHermesRoot
    Project=($longHermesRoot+'\hermes-agent')
   }
   $script:hermesController=[PSCustomObject]@{
    Profiles=@(
     [PSCustomObject]@{Id='root';Name='default';State='absent';Enabled=$false;Scope='';Error=''},
     [PSCustomObject]@{Id='profile:work';Name='work';State='prepared';Enabled=$false;Scope=('a'*32);Error=''},
     [PSCustomObject]@{Id='profile:active';Name='active';State='prepared';Enabled=$true;Scope=('b'*32);Error=''},
     [PSCustomObject]@{Id=('profile:'+('a'*64));Name=('a'*64);State='prepared';Enabled=$false;Scope=('c'*32);Error=''},
     [PSCustomObject]@{Id='profile:broken';Name='broken';State='error';Enabled=$false;Scope='';Error='profile-unavailable'},
     [PSCustomObject]@{Id='profile:bad;command';Name='bad;command';State='absent';Enabled=$false;Scope='';Error=''},
     [PSCustomObject]@{Id='profile:root';Name='root';State='absent';Enabled=$false;Scope='';Error=''},
     [PSCustomObject]@{Id='profile:other';Name='work';State='absent';Enabled=$false;Scope='';Error=''}
    );Context=$previewHermesContext;Request=$null;Scanned=$true;LastError='';ActionError='';Seen=@{}
   }
   $script:hermesModulesAvailable=$true
   Update-HermesSourceSettings
   if($PreviewHermesUiTest){
    $testedVersion=if($script:resolvedLanguage -eq 'en'){'Tested with a source installation of Hermes Agent v0.22.7.'}else{'Проверено с исходной установкой Hermes Agent v0.22.7.'}
    if(-not $hermesSourceDescription.Text.EndsWith($testedVersion)){throw 'The tested Hermes source installation must be identified accurately.'}
    if(-not $hermesSourceDescription.Text.Contains('PowerShell') -or $hermesSourceDescription.Text.Contains('HERMES_HOME')){throw 'Hermes commands must be explained for PowerShell without manual environment changes.'}
    $restartHint=if($script:resolvedLanguage -eq 'en'){'After starting or reconnecting the monitor, wait until the selected profile says “Enabled locally”, then start or restart Hermes. Previous tasks are not shown.'}else{'После запуска или переподключения монитора дождитесь статуса «Включён локально» у выбранного профиля, затем запустите или перезапустите Hermes. Прежние задачи не показываются.'}
    if(-not $hermesSourceDescription.Text.Contains($restartHint)){throw 'Hermes restart and old-task behavior must be explained.'}
    $privacyHint=if($script:resolvedLanguage -eq 'en'){'Before starting the manager, the command checks local .env files, which may contain keys; the check itself does not save, display or transmit them.'}else{'Перед запуском менеджера команда локально проверяет файлы .env, которые могут содержать ключи; сама проверка не сохраняет, не выводит и не передаёт их.'}
    if(-not $hermesSourceDescription.Text.Contains($privacyHint)){throw 'Hermes must explain the local .env check before running the manager.'}
    function Test-HermesPreviewCommand([string]$command,[string]$profile,[string]$action){
     $tokens=$null;$errors=$null
     $tree=[Management.Automation.Language.Parser]::ParseInput($command,[ref]$tokens,[ref]$errors)
     $statements=@($tree.EndBlock.Statements)
     if($errors.Count -ne 0 -or $statements.Count -ne 1 -or $statements[0] -isnot [Management.Automation.Language.PipelineAst] -or @($statements[0].PipelineElements).Count -ne 1){throw 'The Hermes command is not a single PowerShell invocation.'}
     $invocation=$statements[0].PipelineElements[0]
     if($invocation -isnot [Management.Automation.Language.CommandAst] -or $invocation.InvocationOperator -ne [Management.Automation.Language.TokenKind]::Ampersand -or @($invocation.Redirections).Count -ne 0){throw 'The Hermes command has an unexpected invocation shape.'}
     $elements=@($invocation.CommandElements)
     $expected=@($previewHermesContext.Python,'-I','-B',[IO.Path]::Combine($previewHermesContext.Assets,'hermes-manager.py'),$previewHermesContext.Home,$previewHermesContext.Project,$profile,$action)
     if($elements.Count -ne $expected.Count){throw 'The Hermes command has an unexpected argument count.'}
     for($index=0;$index -lt $expected.Count;$index++){
      $element=$elements[$index]
      $actual=if($element -is [Management.Automation.Language.StringConstantExpressionAst]){[string]$element.Value}elseif($element -is [Management.Automation.Language.CommandParameterAst] -and $null -eq $element.Argument){'-'+$element.ParameterName}else{throw 'The Hermes command contains an unsafe expression.'}
      if($actual -cne $expected[$index]){throw 'The Hermes command changed an argument.'}
     }
    }
    if($hermesProfileCombo.Items.Count -ne 5 -or $hermesSourceAction.IsEnabled -or $hermesSourceCommands.Visibility -ne 'Collapsed'){throw 'Unsafe profiles or an unselected action were exposed.'}
    $hermesProfileCombo.SelectedItem='default';Update-HermesSourceSettings
    if(-not $hermesSourceAction.IsEnabled -or $hermesSourceStatus.Text -cne (Tr 'Не подготовлен')){throw 'The unprepared profile cannot be prepared.'}
    if($hermesSourceCommands.Visibility -ne 'Collapsed'){throw 'Commands must not be shown before preparation.'}
    $script:hermesPreviewRequest=''
    $hermesSourceAction.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Button]::ClickEvent))
    if($script:hermesPreviewRequest -cne 'root'){throw 'Preparation did not select the default profile.'}
    $script:hermesController.Profiles[0].State='prepared';Update-HermesSourceSettings
    Test-HermesPreviewCommand $hermesEnableRun.Text 'default' 'enable'
    Test-HermesPreviewCommand $hermesDisableRun.Text 'default' 'disable'
    $script:hermesController.Profiles[0].State='absent';Update-HermesSourceSettings
    $script:hermesController.Profiles+=@([PSCustomObject]@{Id='root';Name='default';State='absent';Enabled=$false;Scope='';Error=''})
    Update-HermesSourceSettings
    if($hermesSourceAction.IsEnabled -or $hermesSourceCommands.Visibility -ne 'Collapsed'){throw 'An ambiguous profile must not be prepared.'}
    $script:hermesController.Profiles=@($script:hermesController.Profiles | Select-Object -First 8)
    Update-HermesSourceSettings
    $hermesProfileCombo.SelectedItem='work';Update-HermesSourceSettings
    if($hermesSourceStatus.Text -cne (Tr 'Отключён локально') -or $hermesSourceAction.IsEnabled){throw 'The disabled prepared profile is not represented accurately.'}
    Test-HermesPreviewCommand $hermesEnableRun.Text 'work' 'enable'
    Test-HermesPreviewCommand $hermesDisableRun.Text 'work' 'disable'
    $script:hermesController.Context=[PSCustomObject]@{Python=$previewHermesContext.Python;Assets=$previewHermesContext.Assets;Home=($previewHermesContext.Home+[char]10);Project=$previewHermesContext.Project}
    Update-HermesSourceSettings
    if($hermesSourceCommands.Visibility -ne 'Collapsed' -or $hermesSourceError.Visibility -ne 'Visible'){throw 'An unsafe installation must not show commands.'}
    $hermesProfileCombo.SelectedItem='default';Update-HermesSourceSettings
    if($hermesSourceAction.IsEnabled -or $hermesSourceCommands.Visibility -ne 'Collapsed'){throw 'An unsafe installation must not permit preparation.'}
    $script:hermesController.Context=$previewHermesContext
    $hermesProfileCombo.SelectedItem='work';Update-HermesSourceSettings
    $window.UpdateLayout()
    $copyGesture=@([Windows.Input.ApplicationCommands]::Copy.InputGestures | Where-Object {$_.Key -eq [Windows.Input.Key]::C -and $_.Modifiers -eq [Windows.Input.ModifierKeys]::Control})
    $selectGesture=@([Windows.Input.ApplicationCommands]::SelectAll.InputGestures | Where-Object {$_.Key -eq [Windows.Input.Key]::A -and $_.Modifiers -eq [Windows.Input.ModifierKeys]::Control})
    if($copyGesture.Count -ne 1 -or $selectGesture.Count -ne 1){throw 'Standard keyboard shortcuts are unavailable.'}
    [void][Windows.Input.Keyboard]::Focus($hermesProfileCombo)
    if(-not $hermesProfileCombo.MoveFocus([Windows.Input.TraversalRequest]::new([Windows.Input.FocusNavigationDirection]::Next)) -or [Windows.Input.Keyboard]::FocusedElement -ne $hermesEnableCommand){throw 'The enable command is not reachable by keyboard navigation.'}
    if(-not $hermesEnableCommand.MoveFocus([Windows.Input.TraversalRequest]::new([Windows.Input.FocusNavigationDirection]::Next)) -or [Windows.Input.Keyboard]::FocusedElement -ne $hermesDisableCommand){throw 'The disable command is not reachable by keyboard navigation.'}
    function Test-HermesCommandSelection($control,$run){
     $expected=[string]$run.Text
     if(-not $control.IsReadOnly -or -not $control.Focusable -or -not $control.IsTabStop -or -not $control.IsHitTestVisible){throw 'A Hermes command is not available for selection.'}
     [void][Windows.Input.Keyboard]::Focus($control)
     if([Windows.Input.Keyboard]::FocusedElement -ne $control){throw 'A Hermes command did not receive keyboard focus.'}
     [Windows.Input.ApplicationCommands]::SelectAll.Execute($null,$control)
     if($control.Selection.Text.TrimEnd([char[]]"`r`n") -cne $expected -or -not [Windows.Input.ApplicationCommands]::Copy.CanExecute($null,$control)){throw 'A Hermes command cannot be selected and copied by keyboard.'}
     $script:hermesPreviewCopiedCommand=''
     [Windows.Input.ApplicationCommands]::Copy.Execute($null,$control)
     if($script:hermesPreviewCopiedCommand -cne $expected){throw 'Keyboard copy changed the command or added a newline.'}
     Update-HermesSourceSettings
     if($control.Selection.Text.TrimEnd([char[]]"`r`n") -cne $expected -or [Windows.Input.Keyboard]::FocusedElement -ne $control){throw 'Refreshing Hermes cleared the command selection or focus.'}
     $first=$run.ContentStart.GetCharacterRect([Windows.Documents.LogicalDirection]::Forward)
     $last=$run.ContentEnd.GetCharacterRect([Windows.Documents.LogicalDirection]::Backward)
     if($first.IsEmpty -or $last.IsEmpty){throw 'A Hermes command does not expose text positions for mouse selection.'}
     if($last.X -lt 0 -or $last.Y -lt 0 -or $last.X -gt $control.ActualWidth+1 -or $last.Y+$last.Height -gt $control.ActualHeight+1){throw 'A Hermes command is clipped.'}
     $from=$control.GetPositionFromPoint([Windows.Point]::new([Math]::Max(0,$first.X-1),$first.Y+$first.Height/2),$true)
     $to=$control.GetPositionFromPoint([Windows.Point]::new($last.X+$last.Width+1,$last.Y+$last.Height/2),$true)
     if($null -eq $from -or $null -eq $to){throw 'A Hermes command cannot be hit-tested for mouse selection.'}
     $control.Selection.Select($from,$to)
     if($control.Selection.Text.TrimEnd([char[]]"`r`n") -cne $expected -or -not [Windows.Input.ApplicationCommands]::Copy.CanExecute($null,$control)){throw 'Mouse-selected Hermes command text is incorrect.'}
     $script:hermesPreviewCopiedCommand=''
     [Windows.Input.ApplicationCommands]::Copy.Execute($null,$control)
     if($script:hermesPreviewCopiedCommand -cne $expected){throw 'Mouse selection copy changed the command or added a newline.'}
     $control.Selection.Select($run.ContentStart,$run.ContentStart)
    }
    foreach($pair in @(@($hermesEnableCommand,$hermesEnableRun),@($hermesDisableCommand,$hermesDisableRun))){Test-HermesCommandSelection $pair[0] $pair[1]}
    $hermesProfileCombo.SelectedItem=('a'*64);Update-HermesSourceSettings;$window.UpdateLayout()
    foreach($pair in @(@($hermesEnableCommand,$hermesEnableRun),@($hermesDisableCommand,$hermesDisableRun))){Test-HermesCommandSelection $pair[0] $pair[1]}
    $script:hermesController.Context=$longHermesContext;Update-HermesSourceSettings;$window.UpdateLayout()
    foreach($pair in @(@($hermesEnableCommand,$hermesEnableRun),@($hermesDisableCommand,$hermesDisableRun))){Test-HermesCommandSelection $pair[0] $pair[1]}
    $script:hermesController.Context=$previewHermesContext
    [Windows.Input.Keyboard]::ClearFocus()|Out-Null
    $hermesProfileCombo.SelectedItem='active';Update-HermesSourceSettings
    if($hermesSourceStatus.Text -cne (Tr 'Включён локально') -or $hermesSourceAction.IsEnabled){throw 'The enabled prepared profile is not represented accurately.'}
    Test-HermesPreviewCommand $hermesDisableRun.Text 'active' 'disable'
    $script:hermesController.Profiles[2].Enabled='unverified';Update-HermesSourceSettings
    if($hermesSourceCommands.Visibility -ne 'Collapsed' -or $hermesSourceError.Visibility -ne 'Visible'){throw 'An unverified enabled state must not show setup commands.'}
    $script:hermesController.Profiles[2].Enabled=$true
    $hermesProfileCombo.SelectedItem='broken';Update-HermesSourceSettings
    if($hermesSourceAction.IsEnabled -or $hermesSourceError.Visibility -ne 'Visible' -or $hermesSourceCommands.Visibility -ne 'Collapsed'){throw 'An unavailable profile must not show setup commands.'}
    $hermesProfileCombo.SelectedItem='default';$script:hermesController.Request=[PSCustomObject]@{Action='prepare'};Update-HermesSourceSettings
    if($hermesSourceAction.IsEnabled -or $hermesProfileCombo.IsEnabled -or $hermesSourceStatus.Text -cne (Tr 'Подготовка')){throw 'A pending preparation did not disable controls.'}
    $script:hermesController.Request=$null;$script:hermesController.LastError='operation-failed';Update-HermesSourceSettings
    if($hermesSourceAction.IsEnabled -or $hermesProfileCombo.IsEnabled -or $hermesSourceStatus.Text -cne (Tr 'Нет данных') -or $hermesSourceCommands.Visibility -ne 'Collapsed' -or $hermesSourceError.Visibility -ne 'Visible'){throw 'A failed scan must disable preparation and hide unverified commands.'}
    if(-not $hermesProfileCombo.Focusable -or -not $hermesSourceAction.Focusable -or [Windows.Automation.AutomationProperties]::GetName($hermesSourceAction) -notlike '*Hermes Agent'){throw 'Hermes controls are not accessible.'}
    $script:hermesController.LastError=''
    Write-Output 'Hermes manual setup: isolated profile selection, commands and source states verified.'
   }
   if($PreviewHermesState){
    $script:hermesController.LastError=''
    if($PreviewHermesState -eq 'long'){$script:hermesController.Context=$longHermesContext}else{$script:hermesController.Context=$previewHermesContext}
    $hermesProfileCombo.SelectedIndex=-1
    if($PreviewHermesState -ne 'unselected'){
     $name=switch($PreviewHermesState){'absent'{'default'} 'prepared'{'work'} 'enabled'{'active'} 'long'{('a'*64)} default{'broken'}}
     $hermesProfileCombo.SelectedItem=$name
    }
    Update-HermesSourceSettings
   }
  }
  if($PreviewSettingsBackHover){$settingsBackButton.Background=Brush $script:palette.Hover}
  $window.UpdateLayout()
  if($PreviewSources){
   $target=if($PreviewHermesState -or $PreviewHermesUiTest){$hermesSourceAction}elseif($PreviewKimiState -or $PreviewKimiUiTest){$kimiSourceAction}elseif($PreviewCloudState -or $PreviewCloudUiTest){$codexCloudSourceAction}else{$openCodeSourceAction}
   $targetY=if($PreviewHermesState -or $PreviewHermesUiTest){100}elseif($PreviewKimiState -or $PreviewKimiUiTest){180}elseif($PreviewCloudState -or $PreviewCloudUiTest){140}else{290}
   $point=$target.TranslatePoint([Windows.Point]::new(0,0),$settingsScroll)
   $settingsScroll.ScrollToVerticalOffset([Math]::Max(0,$settingsScroll.VerticalOffset+$point.Y-$targetY))
   $window.Dispatcher.Invoke([Action]{},[Windows.Threading.DispatcherPriority]::ApplicationIdle);$window.UpdateLayout()
  }
  if($PreviewHermesFocus){
   [void][Windows.Input.Keyboard]::Focus($hermesProfileCombo)
   if(-not $hermesProfileCombo.MoveFocus([Windows.Input.TraversalRequest]::new([Windows.Input.FocusNavigationDirection]::Next)) -or [Windows.Input.Keyboard]::FocusedElement -ne $hermesEnableCommand){throw 'The focused Hermes preview is not reachable by keyboard.'}
   if($PreviewHermesDisableSelection){
    if(-not $hermesEnableCommand.MoveFocus([Windows.Input.TraversalRequest]::new([Windows.Input.FocusNavigationDirection]::Next)) -or [Windows.Input.Keyboard]::FocusedElement -ne $hermesDisableCommand){throw 'The disable command is not reachable by keyboard.'}
    [Windows.Input.ApplicationCommands]::SelectAll.Execute($null,$hermesDisableCommand)
   }elseif($PreviewHermesSelection){[Windows.Input.ApplicationCommands]::SelectAll.Execute($null,$hermesEnableCommand)}
   else{$hermesEnableCommand.Selection.Select($hermesEnableRun.ContentStart,$hermesEnableRun.ContentStart)}
   $window.UpdateLayout()
  }
  if($PreviewJournalClearConfirmation){$journalClearConfirmation.Visibility="Visible";Update-JournalSettings;$window.UpdateLayout()}
  if($PreviewJournalSettings -or $PreviewJournalClearConfirmation -or $JournalDropdownSnapshotFile){
   Reveal-JournalSettings
  }
  if($PreviewLoopSettings){
   $point=$loopSettingsSection.TranslatePoint([Windows.Point]::new(0,0),$settingsScroll)
   $settingsScroll.ScrollToVerticalOffset([Math]::Max(0,$settingsScroll.VerticalOffset+$point.Y-90))
   $window.Dispatcher.Invoke([Action]{},[Windows.Threading.DispatcherPriority]::ApplicationIdle);$window.UpdateLayout()
  }
  if($PreviewSettingsEnd){$settingsScroll.ScrollToEnd();$window.Dispatcher.Invoke([Action]{},[Windows.Threading.DispatcherPriority]::ApplicationIdle);$window.UpdateLayout()}
  if($SettingsSnapshotFile){
   $settingsWidth=[Math]::Max(1,[int][Math]::Ceiling($window.ActualWidth)); $settingsHeight=[Math]::Max(1,[int][Math]::Ceiling($window.ActualHeight))
   $settingsBitmap=[Windows.Media.Imaging.RenderTargetBitmap]::new($settingsWidth,$settingsHeight,96,96,[Windows.Media.PixelFormats]::Pbgra32); $settingsBitmap.Render($window)
   $settingsEncoder=New-Object Windows.Media.Imaging.PngBitmapEncoder; $settingsEncoder.Frames.Add([Windows.Media.Imaging.BitmapFrame]::Create($settingsBitmap)); $settingsStream=[IO.File]::Create($SettingsSnapshotFile)
   try{$settingsEncoder.Save($settingsStream)}finally{$settingsStream.Dispose()}
  }
  if($JournalDropdownSnapshotFile){
   $journalDaysCombo.IsDropDownOpen=$true;$window.Dispatcher.Invoke([Action]{},[Windows.Threading.DispatcherPriority]::ApplicationIdle)
   $popup=$journalDaysCombo.Template.FindName("PART_Popup",$journalDaysCombo)
   if($null -eq $popup -or $null -eq $popup.Child){throw "Journal dropdown was not rendered."}
   $popup.Child.UpdateLayout();$popupWidth=[Math]::Max(1,[int][Math]::Ceiling($popup.Child.RenderSize.Width));$popupHeight=[Math]::Max(1,[int][Math]::Ceiling($popup.Child.RenderSize.Height))
   $popupBitmap=[Windows.Media.Imaging.RenderTargetBitmap]::new($popupWidth,$popupHeight,96,96,[Windows.Media.PixelFormats]::Pbgra32);$popupBitmap.Render($popup.Child)
   $popupEncoder=New-Object Windows.Media.Imaging.PngBitmapEncoder;$popupEncoder.Frames.Add([Windows.Media.Imaging.BitmapFrame]::Create($popupBitmap));$popupStream=[IO.File]::Create($JournalDropdownSnapshotFile)
   try{$popupEncoder.Save($popupStream)}finally{$popupStream.Dispose();$journalDaysCombo.IsDropDownOpen=$false}
  }
 }
 if($JournalSnapshotFile){
  Show-JournalView
  if($PreviewJournalFilterTask -and $journalTaskFilter.Items.Count -gt 1){$journalTaskFilter.SelectedIndex=1;$script:journalFingerprint="";Render-Journal}
  $window.UpdateLayout()
  $journalWidth=[Math]::Max(1,[int][Math]::Ceiling($window.ActualWidth));$journalHeight=[Math]::Max(1,[int][Math]::Ceiling($window.ActualHeight))
  $journalBitmap=[Windows.Media.Imaging.RenderTargetBitmap]::new($journalWidth,$journalHeight,96,96,[Windows.Media.PixelFormats]::Pbgra32);$journalBitmap.Render($window)
  $journalEncoder=New-Object Windows.Media.Imaging.PngBitmapEncoder;$journalEncoder.Frames.Add([Windows.Media.Imaging.BitmapFrame]::Create($journalBitmap));$journalStream=[IO.File]::Create($JournalSnapshotFile)
  try{$journalEncoder.Save($journalStream)}finally{$journalStream.Dispose()}
  if($JournalFilterDropdownSnapshotFile){
   $journalTaskFilter.IsDropDownOpen=$true;$window.Dispatcher.Invoke([Action]{},[Windows.Threading.DispatcherPriority]::ApplicationIdle)
   $popup=$journalTaskFilter.Template.FindName("PART_Popup",$journalTaskFilter)
   if($null -eq $popup -or $null -eq $popup.Child){throw "Journal task filter was not rendered."}
   $popup.Child.UpdateLayout();$popupWidth=[Math]::Max(1,[int][Math]::Ceiling($popup.Child.RenderSize.Width));$popupHeight=[Math]::Max(1,[int][Math]::Ceiling($popup.Child.RenderSize.Height))
   $popupBitmap=[Windows.Media.Imaging.RenderTargetBitmap]::new($popupWidth,$popupHeight,96,96,[Windows.Media.PixelFormats]::Pbgra32);$popupBitmap.Render($popup.Child)
   $popupEncoder=New-Object Windows.Media.Imaging.PngBitmapEncoder;$popupEncoder.Frames.Add([Windows.Media.Imaging.BitmapFrame]::Create($popupBitmap));$popupStream=[IO.File]::Create($JournalFilterDropdownSnapshotFile)
   try{$popupEncoder.Save($popupStream)}finally{$popupStream.Dispose();$journalTaskFilter.IsDropDownOpen=$false}
  }
 }
 if($PreviewCompactPendingSourceUiTest){
  if(-not ('AITaskMonitor.Testing.ReaderSentinel' -as [type])){Add-Type -TypeDefinition @'
namespace AITaskMonitor.Testing {
 public sealed class ReaderSentinel {
  public bool Disposed { get; private set; }
  public void Dispose() { Disposed = true; }
 }
}
'@}
  $closingMailbox=$script:sourceMailbox;$script:sourceFixtureEntered.Reset();$script:sourceFixtureRelease.Reset()
  [void]$closingMailbox.Enqueue('fixture-block','','',$script:compactSelectionRevision)
  if(-not $script:sourceFixtureEntered.Wait(5000)){throw 'The synthetic close fixture did not begin collecting.'}
  $priorReaders=@{};$readerSentinels=@{}
  foreach($name in @('codexTitleReader','codexRolloutReader','codexRecentEventObserver','codexRootEvidenceReader')){
   $priorReaders[$name]=(Get-Variable -Scope Script -Name $name).Value
   $readerSentinels[$name]=[AITaskMonitor.Testing.ReaderSentinel]::new()
   Set-Variable -Scope Script -Name $name -Value $readerSentinels[$name]
  }
  try{
   $window.Close()
   if($closingMailbox.WaitForStop(0)){throw 'The synthetic source did not remain blocked through the close timeout.'}
   foreach($sentinel in $readerSentinels.Values){if($sentinel.Disposed){throw 'The UI disposed a worker-owned reader during source collection.'}}
  }finally{
   foreach($name in $priorReaders.Keys){Set-Variable -Scope Script -Name $name -Value $priorReaders[$name]}
   $script:sourceFixtureRelease.Set()
  }
  if(-not $closingMailbox.WaitForStop(5000) -or $null -ne $closingMailbox.Consume()){throw 'The source worker did not stop safely during window close.'}
  Write-Output 'Pending source UI: window close preserved worker-owned readers, cancelled delivery and stopped the collector.'
 }else{$window.Close()}
} else {
 $window.ShowDialog()|Out-Null
}

