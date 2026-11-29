$ErrorActionPreference='Stop'
. (Join-Path $PSScriptRoot 'Enter-SyntheticTestProcess.ps1')
$fixture=Enter-SyntheticTestProcess 'snapshot-mailbox' $PSCommandPath -sta
if([Threading.Thread]::CurrentThread.GetApartmentState() -ne 'STA'){throw 'Run this isolated WPF check with -Sta.'}
Add-Type -AssemblyName PresentationFramework,PresentationCore,WindowsBase
$source=[IO.File]::ReadAllText((Join-Path $PSScriptRoot '..\app\SnapshotMailbox.cs'))
$fixture=@'
namespace AITaskMonitor.Snapshots {
public sealed class SyntheticSnapshotOwner {
 public readonly ManualResetEventSlim Entered = new ManualResetEventSlim(false);
 public readonly ManualResetEventSlim Release = new ManualResetEventSlim(false);
 public readonly ManualResetEventSlim CommandSeen = new ManualResetEventSlim(false);
 public readonly SnapshotMailbox Mailbox;
 public string LastCommand = "";
 public SyntheticSnapshotOwner(SnapshotMailbox mailbox) { Mailbox=mailbox; }
 public void Start() { var thread=new Thread(new ThreadStart(Run)); thread.IsBackground=true; thread.Start(); }
 public void Run() {
  try {
   for (;;) {
    SnapshotRequest request=Mailbox.Take(1000);
    if (request==null) continue;
    if (request.Kind=="stop") break;
    if (request.Kind=="command") { LastCommand=request.Name+":"+request.Value; CommandSeen.Set(); continue; }
    Entered.Set();
    if (!Release.Wait(5000)) throw new Exception("Synthetic source was not released.");
    Mailbox.Complete(request.Generation,"snapshot-"+request.Generation);
   }
  } finally { Mailbox.MarkStopped(); }
 }
}
}
'@
Add-Type -TypeDefinition ($source+"`n"+$fixture) -ErrorAction Stop
function Require([bool]$condition,[string]$message){if(-not $condition){throw $message}}
$mailbox=[AITaskMonitor.Snapshots.SnapshotMailbox]::new();$owner=[AITaskMonitor.Snapshots.SyntheticSnapshotOwner]::new($mailbox)
$owner.Start()
$window=New-Object Windows.Window;$window.WindowStyle='None';$window.Left=-10000;$window.Top=-10000;$window.Width=300;$window.Height=100;$window.ShowActivated=$false;$window.ShowInTaskbar=$false
$button=New-Object Windows.Controls.Button;$button.Content='Task B';$window.Content=$button;$script:syntheticSelected='task-a'
$button.Add_Click({$script:syntheticSelected='task-b'})
try{
 $window.Show();$window.UpdateLayout()
 Require ($mailbox.RequestRefresh() -and $owner.Entered.Wait(3000)) 'The synthetic source did not begin.'
 [void]$mailbox.RequestRefresh();[void]$mailbox.RequestRefresh()
 $watch=[Diagnostics.Stopwatch]::StartNew();$button.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Button]::ClickEvent));$watch.Stop()
 Require ($script:syntheticSelected -ceq 'task-b' -and -not $owner.Release.IsSet -and $watch.ElapsedMilliseconds -lt 250) 'The task click waited for a pending synthetic source.'
 $generation=$mailbox.Enqueue('settings','source','disabled')
 $owner.Release.Set()
 Require ($owner.CommandSeen.Wait(3000) -and $owner.LastCommand -ceq 'settings:disabled') 'The owner lost a source settings command.'
 $deadline=[Diagnostics.Stopwatch]::StartNew();$result=$null
 do{$result=$mailbox.Consume();if($null -ne $result){break};[Threading.Thread]::Yield()|Out-Null}while($deadline.ElapsedMilliseconds -lt 3000)
 Require ($null -ne $result -and $result.Generation -eq $generation -and $result.Payload -ceq ('snapshot-'+$generation)) 'A stale or missing snapshot survived a settings change.'
 Require ($script:syntheticSelected -ceq 'task-b' -and $mailbox.MaxConcurrent -eq 1) 'The selected task changed or source collections overlapped.'
}finally{$mailbox.Close();$owner.Release.Set();$window.Close()}
Require ($mailbox.WaitForStop(3000) -and $null -eq $mailbox.Consume()) 'The collector did not stop cleanly.'
$closing=[AITaskMonitor.Snapshots.SnapshotMailbox]::new();$blockedOwner=[AITaskMonitor.Snapshots.SyntheticSnapshotOwner]::new($closing)
$blockedOwner.Start()
Require ($closing.RequestRefresh() -and $blockedOwner.Entered.Wait(3000)) 'The close fixture did not start.'
$closing.Close();$blockedOwner.Release.Set()
Require ($closing.WaitForStop(3000) -and $null -eq $closing.Consume()) 'A collector published after close.'
Write-Output ('Offscreen WPF click during blocked synthetic collection: '+$watch.ElapsedMilliseconds+' ms; single owner, generation and shutdown passed.')
