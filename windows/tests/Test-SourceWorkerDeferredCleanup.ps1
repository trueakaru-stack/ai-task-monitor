$ErrorActionPreference='Stop'
Set-StrictMode -Version 2.0
. (Join-Path $PSScriptRoot 'Enter-SyntheticTestProcess.ps1')
$fixture=Enter-SyntheticTestProcess 'deferred-source-cleanup' $PSCommandPath
$appRoot=[IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..\app'))
$compiler=Join-Path $env:WINDIR 'Microsoft.NET\Framework64\v4.0.30319\csc.exe'
$automation=[Management.Automation.PowerShell].Assembly.Location
if(-not [IO.File]::Exists($compiler) -or -not [IO.File]::Exists($automation)){throw 'The synthetic host compiler or Windows PowerShell assembly is unavailable.'}
$hostSource=@'
using System;
using System.Management.Automation;
using System.Management.Automation.Runspaces;
internal static class SyntheticHost {
 [STAThread] private static int Main(string[] args) {
  try {
   using (Runspace runspace=RunspaceFactory.CreateRunspace(InitialSessionState.CreateDefault())) {
    runspace.ApartmentState=System.Threading.ApartmentState.STA;
    runspace.ThreadOptions=PSThreadOptions.UseCurrentThread;
    runspace.Open();
    using (PowerShell shell=PowerShell.Create()) {
     shell.Runspace=runspace;
     shell.AddCommand(args[0]).AddParameter("ApplicationRoot",args[1]);
     foreach (PSObject item in shell.Invoke()) Console.WriteLine(item);
     if (shell.Streams.Error.Count != 0) {
      foreach (ErrorRecord error in shell.Streams.Error) Console.Error.WriteLine(error);
      return 1;
     }
    }
   }
   return 0;
  } catch (Exception error) { Console.Error.WriteLine(error.GetType().Name); return 1; }
 }
}
'@
$probe=@'
param([Parameter(Mandatory=$true)][string]$ApplicationRoot)
$ErrorActionPreference='Stop'
Set-StrictMode -Version 2.0
Add-Type -Path (Join-Path $ApplicationRoot 'SnapshotMailbox.cs') -ErrorAction Stop
$tokens=$null;$errors=$null
$ast=[Management.Automation.Language.Parser]::ParseFile((Join-Path $ApplicationRoot 'CodexProgress.ps1'),[ref]$tokens,[ref]$errors)
if($errors.Count){throw 'The source application did not parse.'}
$definitions=@($ast.EndBlock.Statements|Where-Object {$_ -is [Management.Automation.Language.FunctionDefinitionAst] -and $_.Name -ceq 'Stop-SourceWorker'})
if($definitions.Count -ne 1){throw 'The source worker close function was not found.'}
. ([scriptblock]::Create($definitions[0].Extent.Text))
function Require([bool]$value,[string]$message){if(-not $value){throw $message}}
foreach($scenario in @('delayed-close','already-completed','failed-invocation')){
 $entered=[Threading.ManualResetEventSlim]::new($false);$release=[Threading.ManualResetEventSlim]::new($false)
 $script:sourceMailbox=[AITaskMonitor.Snapshots.SnapshotMailbox]::new()
 $script:sourceRunspace=[RunspaceFactory]::CreateRunspace();$script:sourceRunspace.ThreadOptions='ReuseThread';$script:sourceRunspace.Open()
 $script:sourceRunspace.SessionStateProxy.SetVariable('entered',$entered)
 $script:sourceRunspace.SessionStateProxy.SetVariable('release',$release)
 $script:sourcePowerShell=[PowerShell]::Create();$script:sourcePowerShell.Runspace=$script:sourceRunspace
 $body='[void]$entered.Set();$release.Wait()'
 if($scenario -ceq 'failed-invocation'){$body+=";throw 'synthetic failure'"}
 [void]$script:sourcePowerShell.AddScript($body)
 $script:sourceHandle=$script:sourcePowerShell.BeginInvoke();$script:sourceWorkerActive=$true
 try{
  Require ($entered.Wait(10000)) 'The synthetic worker did not begin.'
  if($scenario -ceq 'already-completed'){
   $release.Set();Require ($script:sourceHandle.AsyncWaitHandle.WaitOne(10000)) 'The completed synthetic worker did not finish.'
  }
  $watch=[Diagnostics.Stopwatch]::StartNew()
  if($scenario -ceq 'delayed-close'){
   Stop-SourceWorker
   Require (-not $script:sourceWorkerActive -and $watch.ElapsedMilliseconds -lt 3000) 'Closing the synthetic window waited for its blocked source.'
  }else{
   $script:sourceMailbox.Close()
   [AITaskMonitor.Snapshots.DeferredWorkerCleanup]::ReleaseWhenCompleted($script:sourcePowerShell,$script:sourceRunspace,$script:sourceHandle)
  }
  if($scenario -cne 'already-completed'){
   [GC]::Collect();[GC]::WaitForPendingFinalizers()
   Require (-not $script:sourceHandle.IsCompleted -and $script:sourceRunspace.RunspaceStateInfo.State -eq 'Opened' -and $script:sourcePowerShell.InvocationStateInfo.State -eq 'Running') 'The source runspace was disposed while still collecting.'
  }
 }finally{$release.Set()}
}
Write-Output 'Deferred cleanup: blocked close, completion race and failed invocation reached release.'
'@
$hostSourcePath=Join-Path $fixture 'SyntheticHost.cs';$hostPath=Join-Path $fixture 'SyntheticHost.exe';$probePath=Join-Path $fixture 'probe.ps1'
[IO.File]::WriteAllText($hostSourcePath,$hostSource,[Text.UTF8Encoding]::new($false))
[IO.File]::WriteAllText($probePath,$probe,[Text.UTF8Encoding]::new($false))
& $compiler /nologo /target:exe /platform:x64 /optimize+ "/out:$hostPath" "/reference:$automation" $hostSourcePath
if($LASTEXITCODE -ne 0 -or -not [IO.File]::Exists($hostPath)){throw 'The synthetic host did not compile.'}
foreach($argument in @($probePath,$appRoot)){if($argument.Contains('"') -or $argument.EndsWith('\')){throw 'Unsupported synthetic host argument.'}}
$start=[Diagnostics.ProcessStartInfo]::new();$start.FileName=$hostPath;$start.Arguments='"'+$probePath+'" "'+$appRoot+'"'
$start.UseShellExecute=$false;$start.CreateNoWindow=$true;$start.RedirectStandardOutput=$true;$start.RedirectStandardError=$true;$start.WorkingDirectory=$fixture
$child=[Diagnostics.Process]::Start($start)
try{
 $out=$child.StandardOutput.ReadToEndAsync();$err=$child.StandardError.ReadToEndAsync()
 if(-not $child.WaitForExit(60000)){
  try{if(-not $child.HasExited){$child.Kill()}}catch{if(-not $child.HasExited){throw}}
  [void]$child.WaitForExit(5000)
  throw 'The synthetic hosted process remained alive after its source worker completed.'
 }
 if(-not $out.Wait(2000) -or -not $err.Wait(2000)){throw 'The synthetic hosted process left its output open.'}
 if($child.ExitCode -ne 0 -or $out.Result -notmatch 'Deferred cleanup: blocked close, completion race and failed invocation reached release\.'){throw ('The synthetic cleanup check failed; exit='+$child.ExitCode+'; stderr='+$err.Result)}
 Write-Output 'Deferred source worker cleanup: blocked close, completion race, failure and hosted process exit passed.'
}finally{$child.Dispose()}
