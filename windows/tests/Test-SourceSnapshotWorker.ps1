$ErrorActionPreference='Stop'
. (Join-Path $PSScriptRoot 'Enter-SyntheticTestProcess.ps1')
$fixture=Enter-SyntheticTestProcess 'source-worker' $PSCommandPath -sta
if([Threading.Thread]::CurrentThread.GetApartmentState() -ne 'STA'){throw 'Run this isolated WPF check with -Sta.'}
Add-Type -AssemblyName PresentationFramework,PresentationCore,WindowsBase
$appRoot=[IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..\app'))
Add-Type -Path (Join-Path $appRoot 'SnapshotMailbox.cs') -ErrorAction Stop
function Require([bool]$condition,[string]$message){if(-not $condition){throw $message}}
$definitions=@'
function Source-Snapshot {
 $script:fixtureEntered.Set()
 if(-not $script:fixtureRelease.Wait(5000)){throw 'The synthetic collector timed out.'}
 return [PSCustomObject]@{Tasks=@([PSCustomObject]@{Id='task-a';Provider='codex'},[PSCustomObject]@{Id='task-b';Provider='claude'});Unavailable=@();PartialConnection=@();PartialData=@();CodexIncomplete=$false;Language=$script:resolvedLanguage}
}
'@
$entered=[Threading.ManualResetEventSlim]::new($false);$release=[Threading.ManualResetEventSlim]::new($false)
$initial=@{fixtureEntered=$entered;fixtureRelease=$release;resolvedLanguage='ru';externalProviderModulesAvailable=$false;kimiModulesAvailable=$false;deepSeekModulesAvailable=$false;hermesModulesAvailable=$false;codexCloudModulesAvailable=$false;externalProviderController=$null;kimiController=$null;deepSeekController=$null;hermesController=$null;codexCloudController=$null}
$mailbox=[AITaskMonitor.Snapshots.SnapshotMailbox]::new();$runspace=[RunspaceFactory]::CreateRunspace();$runspace.Open()
$worker=[PowerShell]::Create();$worker.Runspace=$runspace
[void]$worker.AddCommand((Join-Path $appRoot 'SourceSnapshotWorker.ps1')).AddParameter('Mailbox',$mailbox).AddParameter('Initial',$initial).AddParameter('Definitions',$definitions).AddParameter('ApplicationRoot',$appRoot)
$async=$worker.BeginInvoke()
$window=New-Object Windows.Window;$window.WindowStyle='None';$window.Left=-10000;$window.Top=-10000;$window.Width=300;$window.Height=100;$window.ShowActivated=$false;$window.ShowInTaskbar=$false
$button=New-Object Windows.Controls.Button;$button.Content='Task B';$window.Content=$button;$script:syntheticSelected='task-a';$script:selectionRevision=0
$button.Add_Click({$script:syntheticSelected='task-b';$script:selectionRevision++})
try{
 $window.Show();$window.UpdateLayout()
 Require ($mailbox.RequestRefresh($script:selectionRevision) -and $entered.Wait(10000)) 'The isolated source worker did not begin.'
 [void]$mailbox.RequestRefresh($script:selectionRevision)
 $watch=[Diagnostics.Stopwatch]::StartNew();$button.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Button]::ClickEvent));$watch.Stop()
 Require ($script:syntheticSelected -ceq 'task-b' -and -not $release.IsSet -and $watch.ElapsedMilliseconds -lt 250) 'The click waited for the pending source snapshot.'
 $revision=$mailbox.Enqueue('language','','en',$script:selectionRevision)
 $release.Set();$deadline=[Diagnostics.Stopwatch]::StartNew();$result=$null
 do{$result=$mailbox.Consume();if($null -ne $result){break};[Threading.Thread]::Yield()|Out-Null}while($deadline.ElapsedMilliseconds -lt 10000)
 Require ($null -ne $result -and $result.Generation -eq $revision -and $result.SelectionRevision -eq $script:selectionRevision) 'A stale snapshot or selection revision survived the settings change.'
 $decoded=[Management.Automation.PSSerializer]::Deserialize($result.Payload)
 Require (-not $decoded.Error -and $decoded.Snapshot.Language -ceq 'en' -and @($decoded.Snapshot.Tasks).Count -eq 2 -and $script:syntheticSelected -ceq 'task-b' -and $mailbox.MaxConcurrent -eq 1) 'The settings change, snapshot or selected task was lost.'
}finally{$mailbox.Close();$release.Set();$window.Close()}
Require ($mailbox.WaitForStop(10000) -and $null -eq $mailbox.Consume()) 'The isolated source worker did not stop.'
$deadline.Restart();while(-not $async.IsCompleted -and $deadline.ElapsedMilliseconds -lt 3000){[Threading.Thread]::Yield()|Out-Null}
Require $async.IsCompleted 'The isolated source runspace did not finish.'
$worker.EndInvoke($async)|Out-Null
Require ($worker.Streams.Error.Count -eq 0) 'The isolated source worker emitted an error.'
$worker.Dispose();$runspace.Dispose()
Write-Output ('Actual source worker: blocked collection, task click '+$watch.ElapsedMilliseconds+' ms, settings generation and close passed.')
