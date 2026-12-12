$ErrorActionPreference='Stop'
$userPathBefore=[Environment]::GetEnvironmentVariable('Path','User')
$machinePathBefore=[Environment]::GetEnvironmentVariable('Path','Machine')
Add-Type -Path (Join-Path $PSScriptRoot '..\app\CodexRecentEventObserver.cs') -ErrorAction Stop
Add-Type -TypeDefinition @'
using System;
using System.IO;
using System.Text;
using System.Threading;
using System.Threading.Tasks;
public sealed class SyntheticProofAppender : IDisposable {
 private readonly Task worker;
 private volatile bool stopped;
 private int writes, failed;
 public int Writes { get { return Volatile.Read(ref writes); } }
 public bool Failed { get { return Volatile.Read(ref failed) != 0; } }
 public SyntheticProofAppender(string path) {
  worker=Task.Factory.StartNew(delegate {
   byte[] line=Encoding.UTF8.GetBytes("{\"type\":\"event_msg\",\"payload\":{\"type\":\"token_count\"}}\n");
   try {
    using (var file=new FileStream(path,FileMode.Append,FileAccess.Write,FileShare.ReadWrite|FileShare.Delete)) {
     while(!stopped) { file.Write(line,0,line.Length); file.Flush(); Interlocked.Increment(ref writes); Thread.Sleep(25); }
    }
   } catch { Interlocked.Exchange(ref failed,1); }
  });
 }
 public void Dispose() { stopped=true; if(!worker.Wait(5000))throw new Exception("Synthetic appender did not stop."); }
}
'@ -ErrorAction Stop

function Require([bool]$condition,[string]$message){if(-not $condition){throw $message}}
function Hash([byte[]]$bytes){
 $hash=[Security.Cryptography.SHA256]::Create()
 try{return [BitConverter]::ToString($hash.ComputeHash($bytes)).Replace('-','')}finally{$hash.Dispose()}
}
function Read-Range([string]$path,[long]$offset,[int]$count){
 $bytes=[byte[]]::new($count)
 $file=[IO.File]::Open($path,[IO.FileMode]::Open,[IO.FileAccess]::Read,([IO.FileShare]::ReadWrite -bor [IO.FileShare]::Delete))
 try{
  [void]$file.Seek($offset,[IO.SeekOrigin]::Begin);$read=0
  while($read -lt $count){$n=$file.Read($bytes,$read,$count-$read);if($n -le 0){throw 'Synthetic range was incomplete.'};$read+=$n}
 }finally{$file.Dispose()}
 return ,$bytes
}
function Check-Anchor($session,$proof){
 $count=[int][Math]::Min(256,[long]$proof.FileLength)
 $anchor=Read-Range $session.Path ($proof.FileLength-$count) $count
 Require ($count -gt 0 -and $anchor[$count-1] -eq 10) 'A proof ended in an incomplete line.'
 Require ((Hash $anchor) -ceq [string]$proof.AnchorDigest) 'The proof anchor does not match its own boundary.'
}
function Add-Synthetic([string]$path,[string]$line){[IO.File]::AppendAllText($path,($line+[string][char]10),$utf8)}
function New-Synthetic([string]$id,[int]$paddingLines=0){
 $path=[IO.Path]::GetFullPath((Join-Path $fixture ($id+'.jsonl')))
 if(-not $path.StartsWith($fixturePrefix,[StringComparison]::OrdinalIgnoreCase)){throw 'Unsafe synthetic path.'}
 $allFiles.Add($path)
 $header=@{type='session_meta';payload=@{id=$id}}|ConvertTo-Json -Compress
 $start=@{timestamp=[DateTime]::UtcNow.ToString('o');type='event_msg';payload=@{type='task_started';turn_id='turn-one'}}|ConvertTo-Json -Compress
 $padding=@{type='response_item';payload=@{type='function_call_output';output=('x'*524288)}}|ConvertTo-Json -Compress -Depth 4
 $file=[IO.StreamWriter]::new($path,$false,$utf8)
 try{$file.WriteLine($header);$file.WriteLine($start);for($i=0;$i -lt $paddingLines;$i++){$file.WriteLine($padding)}}finally{$file.Dispose()}
 $identity=[AITaskMonitor.CodexObservation.CodexRecentEventObserver]::CaptureHeaderIdentity($path,$id)
 Require ([bool]$identity) 'Synthetic identity is unavailable.'
 return [PSCustomObject]@{Id=$id;Path=$path;Identity=$identity}
}
function Await-Proof($session){
 $watch=[Diagnostics.Stopwatch]::StartNew()
 do{
  $proof=$observer.LongLifecycle($session.Id,$session.Path,$session.Identity)
  if($proof.Ready){return $proof}
  Start-Sleep -Milliseconds 15
 }while($watch.ElapsedMilliseconds -lt 20000)
 throw 'A synthetic background proof did not become ready.'
}
function Advance($session,$proof){return $observer.AdvanceLongSnapshot($session.Id,$session.Path,$session.Identity,$proof)}

$temp=[IO.Path]::GetFullPath([IO.Path]::GetTempPath()).TrimEnd('\')+'\'
$fixture=[IO.Path]::GetFullPath((Join-Path $temp ('aitm-proof-advance-'+[guid]::NewGuid().ToString('N'))))
if(-not $fixture.StartsWith($temp,[StringComparison]::OrdinalIgnoreCase) -or [IO.Directory]::Exists($fixture)){throw 'Unsafe synthetic fixture.'}
$fixturePrefix=$fixture.TrimEnd('\')+'\'
$utf8=[Text.UTF8Encoding]::new($false)
$allFiles=[Collections.Generic.List[string]]::new()
[void][IO.Directory]::CreateDirectory($fixture)
$observer=[AITaskMonitor.CodexObservation.CodexRecentEventObserver]::new($fixture)
$appender=$null
try{
 # A cold, long source keeps growing while the background reader proves a
 # complete prefix. Every accepted advance is verified against that prefix.
 $hot=New-Synthetic 'synthetic-hot' 8
 $appender=[SyntheticProofAppender]::new($hot.Path)
 $proof=Await-Proof $hot
 Require (-not $appender.Failed -and $appender.Writes -gt 0) 'The 25 ms synthetic writer did not run.'
 Require ($proof.Lifecycle -ceq 'task_started' -and $proof.TurnId -ceq 'turn-one') 'The growing proof lost its turn.'
 Require ($proof.AnchorDigest -cmatch '^[0-9A-F]{64}$' -and $proof.FromFileLength -eq -1 -and -not $proof.DeltaDigest) 'The initial proof contract is invalid.'
 Check-Anchor $hot $proof
 $success=0;$advanced=0;$lastLength=[long]$proof.FileLength
 for($i=0;$i -lt 48;$i++){
  $next=Advance $hot $proof
  if($next.Ready){
   $success++
   Require ($next.FromFileLength -eq $proof.FileLength -and $next.FileLength -ge $proof.FileLength) 'The proof did not advance from the supplied boundary.'
   $delta=Read-Range $hot.Path $next.FromFileLength ([int]($next.FileLength-$next.FromFileLength))
   Require ((Hash $delta) -ceq $next.DeltaDigest) 'The verified delta digest is incorrect.'
   Check-Anchor $hot $next
   if($next.FileLength -gt $lastLength){$advanced++;$lastLength=[long]$next.FileLength}
   $proof=$next
  }
  Start-Sleep -Milliseconds 25
 }
 Require (-not $appender.Failed -and $success -ge 10 -and $advanced -ge 5) 'The proof could not advance with 25 ms appends.'
 $appender.Dispose();$appender=$null
 $stableProof=Await-Proof $hot
 $watch=[Diagnostics.Stopwatch]::StartNew()
 while(($stableProof.FileLength -ne (Get-Item -LiteralPath $hot.Path).Length) -and $watch.ElapsedMilliseconds -lt 10000){
  Start-Sleep -Milliseconds 20;$stableProof=Await-Proof $hot
 }
 $before=Get-Item -LiteralPath $hot.Path
 Require ($stableProof.FileLength -eq $before.Length -and $stableProof.LastWriteUtcTicks -eq $before.LastWriteTimeUtc.Ticks) 'The stable proof did not reach the complete file.'
 $empty=Advance $hot $stableProof
 Require ($empty.Ready -and $empty.FromFileLength -eq $stableProof.FileLength -and $empty.FileLength -eq $stableProof.FileLength -and $empty.DeltaDigest -ceq 'E3B0C44298FC1C149AFBF4C8996FB92427AE41E4649B934CA495991B7852B855') 'The empty-delta proof is invalid.'
 $after=Get-Item -LiteralPath $hot.Path
 Require ($before.Length -eq $after.Length -and $before.LastWriteTimeUtc.Ticks -eq $after.LastWriteTimeUtc.Ticks) 'Reading a proof changed its source.'

 # A split record is rejected until complete; then turn changes and terminal
 # events must be propagated without mutating the original proof.
 $session=New-Synthetic 'synthetic-transitions'
 $initial=Await-Proof $session
 $partial='{"type":"event_msg","payload":{"type":"task_started","turn_id":"turn-two"'
 [IO.File]::AppendAllText($session.Path,$partial,$utf8)
 Require (-not (Advance $session $initial).Ready) 'An incomplete record advanced a proof.'
 [IO.File]::AppendAllText($session.Path,('}}'+[string][char]10),$utf8)
 $second=Advance $session $initial
 Require ($second.Ready -and $second.Lifecycle -ceq 'task_started' -and $second.TurnId -ceq 'turn-two') 'A complete new turn was not applied.'
 Require ($initial.TurnId -ceq 'turn-one' -and $initial.FileLength -eq $second.FromFileLength) 'Advancing mutated the old proof.'
 $finished='{"type":"event_msg","payload":{"type":"task_complete","turn_id":"turn-two"}}'
 Add-Synthetic $session.Path $finished
 $terminal=Advance $session $second
 Require ($terminal.Ready -and $terminal.Lifecycle -ceq 'task_complete' -and $terminal.TurnId -ceq 'turn-two') 'The terminal did not close its turn.'
 Add-Synthetic $session.Path '{"type":"event_msg","payload":{"type":"task_started","turn_id":"turn-three"}}'
 $third=Advance $session $terminal
 Require ($third.Ready -and $third.Lifecycle -ceq 'task_started' -and $third.TurnId -ceq 'turn-three') 'The next turn was not isolated.'
 Require (-not $observer.AdvanceLongSnapshot($session.Id,$session.Path,'wrong-identity',$third).Ready) 'A different identity accepted the proof.'
 $other=[AITaskMonitor.CodexObservation.CodexRecentEventObserver]::new($fixture)
 try{Require (-not $other.AdvanceLongSnapshot($session.Id,$session.Path,$session.Identity,$third).Ready) 'A proof from another observer was accepted.'}finally{$other.Dispose()}

 $invalid=New-Synthetic 'synthetic-invalid';$invalidProof=Await-Proof $invalid
 Add-Synthetic $invalid.Path '{"type":"event_msg","payload":'
 Require (-not (Advance $invalid $invalidProof).Ready) 'An invalid JSON record advanced a proof.'
 $foreign=New-Synthetic 'synthetic-foreign';$foreignProof=Await-Proof $foreign
 Add-Synthetic $foreign.Path '{"type":"event_msg","payload":{"type":"task_complete","thread_id":"other-thread","turn_id":"turn-one"}}'
 Require (-not (Advance $foreign $foreignProof).Ready) 'A foreign lifecycle event advanced a proof.'
 $rollback=New-Synthetic 'synthetic-rollback';$rollbackProof=Await-Proof $rollback
 Add-Synthetic $rollback.Path '{"type":"event_msg","payload":{"type":"thread_rolled_back"}}'
 Require (-not (Advance $rollback $rollbackProof).Ready) 'A rolled-back thread advanced an old proof.'
 $limit=New-Synthetic 'synthetic-limit';$limitProof=Await-Proof $limit
 $prefix='{"type":"event_msg","payload":{"type":"token_count","data":"'
 $suffix='"}}'+[string][char]10
 $atLimit=$prefix+('x'*(2097152-$prefix.Length-$suffix.Length))+$suffix
 [IO.File]::AppendAllText($limit.Path,$atLimit,$utf8)
 $limitResult=Advance $limit $limitProof
 Require ($limitResult.Ready -and $limitResult.FileLength-$limitResult.FromFileLength -eq 2097152) 'A valid delta at the size limit was rejected.'
 $large=New-Synthetic 'synthetic-large';$largeProof=Await-Proof $large
 [IO.File]::AppendAllText($large.Path,($atLimit+'x'),$utf8)
 Require (-not (Advance $large $largeProof).Ready) 'An oversized delta advanced a proof.'

 # An in-place change at the checked anchor, truncation and replacement all
 # invalidate the old proof. Arbitrary old-prefix rewrites outside the anchor
 # are not claimed to be detectable by this bounded check.
 $changed=New-Synthetic 'synthetic-changed';$changedProof=Await-Proof $changed
 $file=[IO.File]::Open($changed.Path,[IO.FileMode]::Open,[IO.FileAccess]::Write,[IO.FileShare]::ReadWrite)
 try{[void]$file.Seek($changedProof.FileLength-3,[IO.SeekOrigin]::Begin);$file.WriteByte(65)}finally{$file.Dispose()}
 Add-Synthetic $changed.Path '{"type":"event_msg","payload":{"type":"token_count"}}'
 Require (-not (Advance $changed $changedProof).Ready) 'A modified anchor advanced a proof.'
 $changedTail=New-Synthetic 'synthetic-changed-tail' 1;$changedTailProof=Await-Proof $changedTail
 $file=[IO.File]::Open($changedTail.Path,[IO.FileMode]::Open,[IO.FileAccess]::ReadWrite,[IO.FileShare]::ReadWrite)
 try{
  [void]$file.Seek($changedTailProof.FileLength-300,[IO.SeekOrigin]::Begin);$original=$file.ReadByte()
  [void]$file.Seek($changedTailProof.FileLength-300,[IO.SeekOrigin]::Begin);$file.WriteByte([byte]($original -bxor 1));$file.Flush()
 }finally{$file.Dispose()}
 Add-Synthetic $changedTail.Path '{"type":"event_msg","payload":{"type":"token_count"}}'
 Require (-not (Advance $changedTail $changedTailProof).Ready) 'A modified tail outside the anchor advanced a proof.'
 $short=New-Synthetic 'synthetic-short';$shortProof=Await-Proof $short
 $file=[IO.File]::Open($short.Path,[IO.FileMode]::Open,[IO.FileAccess]::Write,[IO.FileShare]::ReadWrite)
 try{$file.SetLength($shortProof.FileLength-1)}finally{$file.Dispose()}
 Require (-not (Advance $short $shortProof).Ready) 'A truncated source advanced a proof.'
 $replaced=New-Synthetic 'synthetic-replaced';$replacedProof=Await-Proof $replaced
 $backup=[IO.Path]::GetFullPath((Join-Path $fixture 'synthetic-replaced-backup.jsonl'))
 if(-not $backup.StartsWith($fixturePrefix,[StringComparison]::OrdinalIgnoreCase)){throw 'Unsafe synthetic replacement path.'}
 $allFiles.Add($backup)
 [IO.File]::Move($replaced.Path,$backup)
 [IO.File]::WriteAllText($replaced.Path,[IO.File]::ReadAllText($backup),$utf8)
 Require (-not (Advance $replaced $replacedProof).Ready) 'A replacement source advanced a proof.'
 [IO.File]::Delete($replaced.Path)
 Require (-not (Advance $replaced $replacedProof).Ready) 'A missing source advanced a proof.'
 Write-Output ('Synthetic incremental proof: 25 ms appends, lifecycle, identity, digest, and invalid-source checks passed; advances='+$advanced+'.')
}finally{
 if($null -ne $appender){$appender.Dispose()}
 $observer.Dispose()
 foreach($item in $allFiles){if([IO.File]::Exists($item)){[IO.File]::Delete($item)}}
 if([IO.Directory]::Exists($fixture)){[IO.Directory]::Delete($fixture)}
 if([Environment]::GetEnvironmentVariable('Path','User') -cne $userPathBefore -or
    [Environment]::GetEnvironmentVariable('Path','Machine') -cne $machinePathBefore){throw 'A persistent PATH changed during the synthetic test.'}
}
