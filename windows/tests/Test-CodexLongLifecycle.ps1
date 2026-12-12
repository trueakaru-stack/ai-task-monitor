$ErrorActionPreference='Stop'
$source=Join-Path $PSScriptRoot '..\app\CodexProgress.ps1'
Add-Type -Path (Join-Path $PSScriptRoot '..\app\CodexRecentEventObserver.cs') -ErrorAction Stop
$tokens=$null;$errors=$null
$ast=[Management.Automation.Language.Parser]::ParseFile($source,[ref]$tokens,[ref]$errors)
if($errors.Count){throw 'Application source could not be parsed.'}
$definitions=foreach($name in @('Prop','Codex-TurnStartIndex','Codex-FigmaCompleted','Codex-SafeLastText','Read-ObservedCodexTail','Codex-ParseLastAgentActivity','Codex-LastAgentActivity','Test-CodexBenignTokenSuffix')){
 $node=$ast.Find({param($item) $item -is [Management.Automation.Language.FunctionDefinitionAst] -and $item.Name -eq $name},$true)
 if($null -eq $node){throw ('Missing function: '+$name)}
 $node.Extent.Text
}
$checks=@'
function Require([bool]$value,[string]$message){if(-not $value){throw $message}}
$fixture=[IO.Path]::GetFullPath((Join-Path ([IO.Path]::GetTempPath()) ('aitm-long-lifecycle-'+[guid]::NewGuid().ToString('N'))))
$prefix=[IO.Path]::GetFullPath([IO.Path]::GetTempPath()).TrimEnd('\')+'\'
if(-not $fixture.StartsWith($prefix,[StringComparison]::OrdinalIgnoreCase) -or [IO.Directory]::Exists($fixture)){throw 'Unsafe synthetic fixture.'}
$sessions=Join-Path $fixture 'sessions'
[void][IO.Directory]::CreateDirectory($sessions)
$utf8=[Text.UTF8Encoding]::new($false)
$padding=@{type='response_item';payload=@{type='function_call_output';output=('x'*524288)}}|ConvertTo-Json -Compress -Depth 4
$summary=@{type='response_item';payload=@{type='reasoning';summary=@(@{type='summary_text';text='**Synthetic current heading**'});content=@(@{text='PRIVATE_THOUGHT'})}}|ConvertTo-Json -Compress -Depth 6
function Event([string]$type,[string]$turn){return (@{timestamp=[DateTime]::UtcNow.ToString('o');type='event_msg';payload=@{type=$type;turn_id=$turn}}|ConvertTo-Json -Compress)}
$paths=@{};$identities=@{};$ids=@('synthetic-a','synthetic-b','synthetic-c')
function Session-File([string]$id){return $paths[$id]}
foreach($id in $ids){
 $path=Join-Path $sessions ($id+'.jsonl');$paths[$id]=$path
 $header=@{type='session_meta';payload=@{id=$id}}|ConvertTo-Json -Compress
 $writer=[IO.StreamWriter]::new($path,$false,$utf8)
 try{$writer.WriteLine($header);$writer.WriteLine((Event 'task_started' ($id+'-first')));for($i=0;$i -lt 18;$i++){$writer.WriteLine($padding)};$writer.WriteLine($summary)}finally{$writer.Dispose()}
 $identities[$id]=[AITaskMonitor.CodexObservation.CodexRecentEventObserver]::CaptureHeaderIdentity($path,$id)
 Require ([bool]$identities[$id]) 'A synthetic source identity was unavailable.'
}
$gate=[Threading.AutoResetEvent]::new($false)
$observer=[AITaskMonitor.CodexObservation.CodexRecentEventObserver]::new($sessions,$gate)
$script:codexRecentEventObserver=$observer
function State([string]$id){return $observer.LongLifecycle($id,$paths[$id],$identities[$id])}
function Advance-One {
 $before=0;foreach($id in $ids){$before += [long](State $id).CheckCount}
 [void]$gate.Set();$watch=[Diagnostics.Stopwatch]::StartNew()
 do{
  $after=0;foreach($id in $ids){$after += [long](State $id).CheckCount}
  if($after -gt $before){return}
  Start-Sleep -Milliseconds 10
 }while($watch.ElapsedMilliseconds -lt 10000)
 throw 'The synthetic lifecycle reader did not advance.'
}
try{
 foreach($id in $ids){[void](State $id)}
 # All three readers must progress even when another long source is first.
 for($i=0;$i -lt 500;$i++){
  $ready=$true;foreach($id in $ids){if(-not (State $id).Ready){$ready=$false}}
  if($ready){break};Advance-One
 }
 foreach($id in $ids){
  $proof=State $id
  Require ($proof.Ready -and $proof.Lifecycle -ceq 'task_started' -and $proof.TurnId -ceq ($id+'-first') -and $proof.BytesScanned -gt 8388608) 'A long current turn did not finish its independent scan.'
 }
 $id='synthetic-a';$proof=State $id
 Require ((Codex-LastAgentActivity $id ('turn:'+$proof.TurnId) $paths[$id] $identities[$id] $null $proof) -ceq 'Synthetic current heading') 'A proven long turn lost its latest heading.'
 $oldProof=$proof
 [IO.File]::AppendAllText($paths[$id],('{"type":"event_msg","payload":'),$utf8)
 Require ((Codex-LastAgentActivity $id ('turn:'+$oldProof.TurnId) $paths[$id] $identities[$id] $null $oldProof) -ceq '') 'A partial append reused the old long-turn heading.'
 for($i=0;$i -lt 8 -and (State $id).CheckCount -le $oldProof.CheckCount;$i++){Advance-One}
 $partial=State $id
 if($partial.Ready){Require (-not $observer.AdvanceLongSnapshot($id,$paths[$id],$identities[$id],$partial).Ready) 'An incomplete append advanced a previous proof.'}
 [IO.File]::AppendAllText($paths[$id],('{"type":"task_started","turn_id":"synthetic-a-next"}}'+"`n"+$summary+"`n"),$utf8)
 $wanted=[IO.FileInfo]::new($paths[$id]).Length
 for($i=0;$i -lt 600;$i++){$proof=State $id;if($proof.Ready -and $proof.FileLength -eq $wanted){break};Advance-One}
 Require ($proof.Ready -and $proof.TurnId -ceq 'synthetic-a-next' -and $proof.Lifecycle -ceq 'task_started') 'A newer start did not supersede the old turn.'
 Require ((Codex-LastAgentActivity $id 'turn:synthetic-a-next' $paths[$id] $identities[$id] $null $proof) -ceq 'Synthetic current heading') 'The new turn lost its own heading.'
 $id='synthetic-b';$prior=State $id
 [IO.File]::AppendAllText($paths[$id],((Event 'task_complete' ($id+'-first'))+"`n"),$utf8)
 $wanted=[IO.FileInfo]::new($paths[$id]).Length
 for($i=0;$i -lt 600;$i++){$proof=State $id;if($proof.Ready -and $proof.FileLength -eq $wanted){break};Advance-One}
 Require ($proof.Ready -and $proof.Lifecycle -ceq 'task_complete' -and $proof.TurnId -ceq ($id+'-first')) 'A terminal for the current turn was lost.'
 Require ((State 'synthetic-c').Ready -and (State 'synthetic-c').TurnId -ceq 'synthetic-c-first') 'One source changed an unrelated task.'

 # A file may be appended while its cold search is still running.
 $id='synthetic-d';$ids+=@($id);$path=Join-Path $sessions ($id+'.jsonl');$paths[$id]=$path
 $header=@{type='session_meta';payload=@{id=$id}}|ConvertTo-Json -Compress
 $writer=[IO.StreamWriter]::new($path,$false,$utf8)
 try{$writer.WriteLine($header);$writer.WriteLine((Event 'task_started' 'first'));for($i=0;$i -lt 18;$i++){$writer.WriteLine($padding)};$writer.WriteLine($summary)}finally{$writer.Dispose()}
 $identities[$id]=[AITaskMonitor.CodexObservation.CodexRecentEventObserver]::CaptureHeaderIdentity($path,$id)
 [void](State $id)
 for($i=0;$i -lt 30 -and (State $id).BytesScanned -eq 0;$i++){Advance-One}
 Require ((State $id).BytesScanned -gt 0 -and -not (State $id).Ready) 'The synthetic append race did not pause during the scan.'
 [IO.File]::AppendAllText($path,((Event 'task_complete' 'first')+"`n"+(Event 'task_started' 'second')+"`n"+$summary+"`n"),$utf8)
 for($i=0;$i -lt 1200;$i++){$proof=State $id;if($proof.Ready -and [long]$proof.FileLength -eq [long](Get-Item -LiteralPath $path).Length){break};Advance-One}
 Require ($proof.Ready -and $proof.TurnId -ceq 'second' -and $proof.Lifecycle -ceq 'task_started') 'A racing append published the earlier turn.'

 # The same path and metadata must not preserve an old file identity.
 $id='synthetic-c';$oldIdentity=$identities[$id];$path=$paths[$id]
 $oldFile=Get-Item -LiteralPath $path;$stamp=$oldFile.LastWriteTimeUtc;$bytes=[IO.File]::ReadAllBytes($path)
 $saved=Join-Path $sessions 'synthetic-saved.jsonl'
 Require (-not [IO.File]::Exists($saved) -and [IO.Path]::GetDirectoryName($saved) -ceq $sessions) 'Unsafe synthetic replacement path.'
 [IO.File]::Move($path,$saved);[IO.File]::WriteAllBytes($path,$bytes);[IO.File]::SetLastWriteTimeUtc($path,$stamp)
 $newIdentity=[AITaskMonitor.CodexObservation.CodexRecentEventObserver]::CaptureHeaderIdentity($path,$id)
 Require ($newIdentity -and $newIdentity -cne $oldIdentity) 'The synthetic replacement retained its previous identity.'
 $oldProof=State $id
 Require ((Codex-LastAgentActivity $id ('turn:'+$oldProof.TurnId) $path $oldIdentity $null $oldProof) -ceq '') 'A replacement reused a previous file proof.'
 $identities[$id]=$newIdentity
 for($i=0;$i -lt 1600;$i++){$proof=State $id;if($proof.Ready -and $proof.IdentityToken -ceq $newIdentity){break};Advance-One}
 Require ($proof.Ready -and $proof.IdentityToken -ceq $newIdentity) 'The replacement was not independently scanned.'

 function Make-LongFixture([string]$name){
  $path=Join-Path $sessions ($name+'.jsonl');$paths[$name]=$path
  $header=@{type='session_meta';payload=@{id=$name}}|ConvertTo-Json -Compress
  $writer=[IO.StreamWriter]::new($path,$false,$utf8)
  try{$writer.WriteLine($header);$writer.WriteLine((Event 'task_started' ($name+'-first')));for($i=0;$i -lt 18;$i++){$writer.WriteLine($padding)};$writer.WriteLine($summary)}finally{$writer.Dispose()}
  $identities[$name]=[AITaskMonitor.CodexObservation.CodexRecentEventObserver]::CaptureHeaderIdentity($path,$name)
 }
 $id='synthetic-e';$ids+=@($id);Make-LongFixture $id;[void](State $id)
 for($i=0;$i -lt 80 -and (State $id).BytesScanned -eq 0;$i++){Advance-One}
 $before=State $id
 Require ($before.BytesScanned -gt 0 -and -not $before.Ready) 'The anchor fixture did not pause during its scan.'
 $stream=[IO.File]::Open($paths[$id],[IO.FileMode]::Open,[IO.FileAccess]::ReadWrite,([IO.FileShare]::ReadWrite -bor [IO.FileShare]::Delete))
 try{
  $position=$stream.Length-3;[void]$stream.Seek($position,[IO.SeekOrigin]::Begin);$original=$stream.ReadByte()
  [void]$stream.Seek($position,[IO.SeekOrigin]::Begin);$stream.WriteByte([byte]($original -bxor 1))
  [void]$stream.Seek(0,[IO.SeekOrigin]::End);$extra=$utf8.GetBytes((Event 'token_count' '')+"`n");$stream.Write($extra,0,$extra.Length);$stream.Flush()
 }finally{$stream.Dispose()}
 for($i=0;$i -lt 100 -and (State $id).CheckCount -le $before.CheckCount;$i++){Advance-One}
 Require (-not (State $id).Ready -and (State $id).BytesScanned -eq 0) 'A changed old-end anchor retained its prior scan.'
 $stream=[IO.File]::Open($paths[$id],[IO.FileMode]::Open,[IO.FileAccess]::ReadWrite,([IO.FileShare]::ReadWrite -bor [IO.FileShare]::Delete))
 try{[void]$stream.Seek($position,[IO.SeekOrigin]::Begin);$stream.WriteByte([byte]$original);$stream.Flush()}finally{$stream.Dispose()}
 for($i=0;$i -lt 600;$i++){$proof=State $id;if($proof.Ready){break};Advance-One}
 Require ($proof.Ready -and $proof.TurnId -ceq ($id+'-first')) 'A source did not recover after an anchor change.'

 $id='synthetic-f';$ids+=@($id);Make-LongFixture $id;[void](State $id)
 for($i=0;$i -lt 100 -and (State $id).BytesScanned -eq 0;$i++){Advance-One}
 $before=State $id;Require ($before.BytesScanned -gt 0 -and -not $before.Ready) 'The truncate fixture did not pause during its scan.'
 $reader=[IO.File]::OpenText($paths[$id]);try{$header=$reader.ReadLine()}finally{$reader.Dispose()}
 $newBytes=$utf8.GetBytes($header+"`r`n"+(Event 'task_started' 'after-truncate')+"`n"+$summary+"`n")
 $stream=[IO.File]::Open($paths[$id],[IO.FileMode]::Open,[IO.FileAccess]::ReadWrite,([IO.FileShare]::ReadWrite -bor [IO.FileShare]::Delete))
 try{$stream.SetLength(0);$stream.Write($newBytes,0,$newBytes.Length);$stream.Flush()}finally{$stream.Dispose()}
 Require ([AITaskMonitor.CodexObservation.CodexRecentEventObserver]::CaptureHeaderIdentity($paths[$id],$id) -ceq $identities[$id]) 'The synthetic truncation changed file identity.'
 for($i=0;$i -lt 100 -and (State $id).CheckCount -le $before.CheckCount;$i++){Advance-One}
 Require (-not (State $id).Ready -and (State $id).BytesScanned -eq 0) 'A truncated file retained its prior scan.'
 for($i=0;$i -lt 100;$i++){$proof=State $id;if($proof.Ready){break};Advance-One}
 Require ($proof.Ready -and $proof.TurnId -ceq 'after-truncate') 'The truncated source did not recover using its new turn.'

 $id='synthetic-g';$ids+=@($id);Make-LongFixture $id;[void](State $id)
 for($i=0;$i -lt 100 -and (State $id).BytesScanned -eq 0;$i++){Advance-One}
 $before=State $id;Require ($before.BytesScanned -gt 0 -and -not $before.Ready) 'The large-append fixture did not pause during its scan.'
 $writer=[IO.StreamWriter]::new($paths[$id],$true,$utf8)
 try{for($i=0;$i -lt 5;$i++){$writer.WriteLine($padding)};$writer.WriteLine((Event 'task_started' 'after-large-append'));$writer.WriteLine($summary)}finally{$writer.Dispose()}
 for($i=0;$i -lt 100 -and (State $id).CheckCount -le $before.CheckCount;$i++){Advance-One}
 Require (-not (State $id).Ready -and (State $id).BytesScanned -ge $before.BytesScanned) 'A large append discarded the verified scan progress.'
 for($i=0;$i -lt 1600;$i++){$proof=State $id;if($proof.Ready -and $proof.TurnId -ceq 'after-large-append' -and [long]$proof.FileLength -eq [long](Get-Item -LiteralPath $paths[$id]).Length){break};Advance-One}
 Require ($proof.Ready -and $proof.TurnId -ceq 'after-large-append' -and [long]$proof.FileLength -eq [long](Get-Item -LiteralPath $paths[$id]).Length) 'The reader did not reconcile the new turn after a large append.'

 # An oversized record cannot be skipped as if it contained no lifecycle
 # boundary. The reader must withhold the earlier turn instead.
 $id='synthetic-h';$ids+=@($id);$path=Join-Path $sessions ($id+'.jsonl');$paths[$id]=$path
 $header=@{type='session_meta';payload=@{id=$id}}|ConvertTo-Json -Compress
 $large=@{type='response_item';payload=@{type='function_call_output';output=('x'*8388700)}}|ConvertTo-Json -Compress -Depth 4
 [IO.File]::WriteAllText($path,($header+"`n"+(Event 'task_started' 'before-oversized')+"`n"+$large+"`n"+$summary+"`n"),$utf8)
 $identities[$id]=[AITaskMonitor.CodexObservation.CodexRecentEventObserver]::CaptureHeaderIdentity($path,$id)
 [void](State $id)
 $oversizeProgress=$false;$oversizeReset=$false
 for($i=0;$i -lt 800;$i++){
  Advance-One
  $oversizeState=State $id
  Require (-not $oversizeState.Ready) 'An oversized record was skipped while proving an older turn.'
  if($oversizeState.BytesScanned -gt 0){$oversizeProgress=$true}
  if($oversizeProgress -and $oversizeState.BytesScanned -eq 0){$oversizeReset=$true;break}
 }
 Require $oversizeReset 'The oversized-record refusal was not exercised.'

 # A same-file overwrite in an already scanned block must be detected by the
 # second pass even when both control anchors remain intact and bytes append.
 $id='synthetic-i';$ids+=@($id);$path=Join-Path $sessions ($id+'.jsonl');$paths[$id]=$path
 $header=@{type='session_meta';payload=@{id=$id}}|ConvertTo-Json -Compress
 $oldEvent='{"type":"event_msg","payload":{"type":"token_count__","turn_id":"first"}}'
 $newEvent='{"type":"event_msg","payload":{"type":"task_complete","turn_id":"first"}}'
 Require ($oldEvent.Length -eq $newEvent.Length) 'The synthetic overwrite has different lengths.'
 $writer=[IO.StreamWriter]::new($path,$false,$utf8)
 try{
  $writer.WriteLine($header);$writer.WriteLine((Event 'task_started' 'first'))
  for($i=0;$i -lt 14;$i++){$writer.WriteLine($padding)}
  $writer.Flush();$markerPosition=$writer.BaseStream.Position;$writer.WriteLine($oldEvent)
  for($i=0;$i -lt 4;$i++){$writer.WriteLine($padding)}
  $writer.WriteLine($summary)
 }finally{$writer.Dispose()}
 $identities[$id]=[AITaskMonitor.CodexObservation.CodexRecentEventObserver]::CaptureHeaderIdentity($path,$id)
 [void](State $id)
 for($i=0;$i -lt 400 -and (State $id).BytesScanned -lt 3145728;$i++){Advance-One}
 $before=State $id;Require ($before.BytesScanned -ge 3145728 -and -not $before.Ready) 'The overwrite fixture did not pause after reading its marker.'
 $stream=[IO.File]::Open($path,[IO.FileMode]::Open,[IO.FileAccess]::ReadWrite,([IO.FileShare]::ReadWrite -bor [IO.FileShare]::Delete))
 try{
  [void]$stream.Seek($markerPosition,[IO.SeekOrigin]::Begin);$replacement=$utf8.GetBytes($newEvent);$stream.Write($replacement,0,$replacement.Length)
  [void]$stream.Seek(0,[IO.SeekOrigin]::End);$extra=$utf8.GetBytes((Event 'token_count' '')+"`n");$stream.Write($extra,0,$extra.Length);$stream.Flush()
 }finally{$stream.Dispose()}
 $reset=$false
 for($i=0;$i -lt 1600;$i++){
  Advance-One;$proof=State $id
  Require (-not $proof.Ready -or $proof.Lifecycle -ceq 'task_complete') 'A modified terminal was published as a running turn.'
  if($proof.CheckCount -gt $before.CheckCount -and $proof.BytesScanned -eq 0){$reset=$true;break}
 }
 Require $reset 'A modified scanned block was not invalidated by the verification pass.'
 for($i=0;$i -lt 1600;$i++){$proof=State $id;if($proof.Ready){break};Advance-One}
 Require ($proof.Ready -and $proof.Lifecycle -ceq 'task_complete') 'A changed source was not rescanned to its completed turn.'

 # Lifecycle events explicitly naming another thread and rollback markers
 # cannot establish a current turn for this source.
 foreach($id in @('synthetic-j','synthetic-k')){
  $ids+=@($id);$path=Join-Path $sessions ($id+'.jsonl');$paths[$id]=$path
  $header=@{type='session_meta';payload=@{id=$id}}|ConvertTo-Json -Compress
  $invalid=if($id -ceq 'synthetic-j'){
   @{type='event_msg';payload=@{type='task_started';thread_id='foreign';turn_id='foreign-turn'}}|ConvertTo-Json -Compress
  }else{
   @{type='event_msg';payload=@{type='thread_rolled_back';num_turns=1}}|ConvertTo-Json -Compress
  }
  [IO.File]::WriteAllText($path,($header+"`n"+(Event 'task_started' 'first')+"`n"+$invalid+"`n"+$summary+"`n"),$utf8)
  $identities[$id]=[AITaskMonitor.CodexObservation.CodexRecentEventObserver]::CaptureHeaderIdentity($path,$id)
  [void](State $id)
  for($i=0;$i -lt 100 -and (State $id).CheckCount -lt 3;$i++){Advance-One;Require (-not (State $id).Ready) 'An invalid lifecycle boundary was trusted.'}
  Require ((State $id).CheckCount -ge 3 -and -not (State $id).Ready) 'The invalid-boundary refusal was not exercised.'
 }
 $id='synthetic-d';$oldProof=State $id
 Require ($oldProof.Ready) 'The forward foreign-terminal fixture is unavailable.'
 $foreign=@{type='event_msg';payload=@{type='task_complete';thread_id='foreign';turn_id='second'}}|ConvertTo-Json -Compress
 [IO.File]::AppendAllText($paths[$id],($foreign+"`n"),$utf8)
 for($i=0;$i -lt 100 -and (State $id).CheckCount -le $oldProof.CheckCount;$i++){Advance-One}
 $foreignProof=State $id
 if($foreignProof.Ready){Require (-not $observer.AdvanceLongSnapshot($id,$paths[$id],$identities[$id],$foreignProof).Ready) 'A terminal explicitly belonging to another thread advanced an older proof.'}
 Write-Output 'Synthetic long lifecycle: fair cold scans, append races, partial records, turn transitions, anchors, truncation and replacement passed.'
}finally{
 $observer.Dispose();$gate.Dispose()
 foreach($path in @($paths.Values)+@((Join-Path $sessions 'synthetic-saved.jsonl'))){if([IO.File]::Exists($path)){[IO.File]::Delete($path)}}
 if([IO.Directory]::Exists($sessions)){[IO.Directory]::Delete($sessions)}
 if([IO.Directory]::Exists($fixture)){[IO.Directory]::Delete($fixture)}
}
'@
& ([scriptblock]::Create(($definitions -join "`n")+"`n"+$checks))
