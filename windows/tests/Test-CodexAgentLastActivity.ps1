$ErrorActionPreference='Stop'
$source=Join-Path $PSScriptRoot '..\app\CodexProgress.ps1'
Add-Type -Path (Join-Path $PSScriptRoot '..\app\CodexRecentEventObserver.cs') -ErrorAction Stop
$tokens=$null;$errors=$null
$ast=[Management.Automation.Language.Parser]::ParseFile($source,[ref]$tokens,[ref]$errors)
if($errors.Count){throw 'Application source could not be parsed.'}
$definitions=foreach($name in @('Prop','Codex-TurnStartIndex','Codex-FigmaCompleted','Codex-SafeLastText','Read-ObservedCodexTail','Codex-ParseLastAgentActivity','Codex-LastAgentActivity','Localized-TaskActivity','Localized-CompactTaskActivity','Related-AgentActivity','Task-VisualActive','Get-LoopWarning','Loop-VisualFingerprint','Related-AgentFingerprint','Unconfirmed-Tasks')){
 $node=$ast.Find({param($item) $item -is [Management.Automation.Language.FunctionDefinitionAst] -and $item.Name -eq $name},$true)
 if($null -eq $node){throw "Missing function: $name"};$node.Extent.Text
}
$checks=@'
function Require([bool]$value,[string]$message){if(-not $value){throw $message}}
function Tr([string]$value){return 'Last: '}
$PreviewActiveTasks=-1;$script:diagnosticRuntime=$null
$start=@{type='event_msg';payload=@{type='task_started';turn_id='turn-one'}}|ConvertTo-Json -Compress -Depth 8
$record=@{type='event_msg';payload=@{type='item_completed';thread_id='agent-one';turn_id='turn-one';item=@{type='Reasoning';summary_text=@('**Examining event-label wording**');raw_content=@('PRIVATE')}}}|ConvertTo-Json -Compress -Depth 8
$wrongThread=@{type='event_msg';payload=@{type='item_completed';thread_id='other-agent';turn_id='turn-one';item=@{type='Reasoning';summary_text=@('OTHER')}}}|ConvertTo-Json -Compress -Depth 8
$wrongTurn=@{type='event_msg';payload=@{type='item_completed';thread_id='agent-one';turn_id='other-turn';item=@{type='Reasoning';summary_text=@('OTHER')}}}|ConvertTo-Json -Compress -Depth 8
$laterStart=@{type='event_msg';payload=@{type='task_started';turn_id='later-turn'}}|ConvertTo-Json -Compress -Depth 8
$comment=@{type='response_item';payload=@{type='message';role='assistant';phase='commentary';content=@(@{type='output_text';text='Checking the visible result'})}}|ConvertTo-Json -Compress -Depth 8
$legacy=@{type='response_item';payload=@{type='reasoning';summary=@(@{type='summary_text';text='**Examining the latest evidence**'});content=@(@{text='PRIVATE_REASONING'});encrypted_content='PRIVATE_ENCRYPTED'}}|ConvertTo-Json -Compress -Depth 8
$legacyEmpty=@{type='response_item';payload=@{type='reasoning';summary=@();content=@(@{text='PRIVATE_REASONING'})}}|ConvertTo-Json -Compress -Depth 8
$legacyForeign=@{type='response_item';payload=@{type='reasoning';turn_id='other-turn';summary=@(@{type='summary_text';text='**OTHER_TURN**'})}}|ConvertTo-Json -Compress -Depth 8
$legacySecret=@{type='response_item';payload=@{type='reasoning';summary=@(@{type='summary_text';text='**api_key=PRIVATE_SECRET**'});content=@(@{text='PRIVATE_REASONING'})}}|ConvertTo-Json -Compress -Depth 8
$legacySecretMultipart=@{type='response_item';payload=@{type='reasoning';summary=@(@{type='summary_text';text='**api_key=PRIVATE_SECRET**'},@{type='summary_text';text=''})}}|ConvertTo-Json -Compress -Depth 8
$legacyNoHeading=@{type='response_item';payload=@{type='reasoning';summary=@(@{type='summary_text';text='PRIVATE_REASONING'});content=@(@{text='PRIVATE_REASONING'})}}|ConvertTo-Json -Compress -Depth 8
$legacyDuplicate='{"type":"response_item","payload":{"type":"reasoning","summary":[{"type":"summary_text","text":"**Duplicate first**","text":"**Duplicate second**"}]}}'
$foreignComment=@{type='response_item';payload=@{type='message';role='assistant';phase='commentary';turn_id='other-turn';content=@(@{type='output_text';text='OTHER_TURN'})}}|ConvertTo-Json -Compress -Depth 8
$terminal=@{type='event_msg';payload=@{type='task_complete';turn_id='turn-one'}}|ConvertTo-Json -Compress -Depth 8
$foreignTerminal=@{type='event_msg';payload=@{type='task_complete';thread_id='other-agent';turn_id='turn-one'}}|ConvertTo-Json -Compress -Depth 8
$foreignStart=@{type='event_msg';payload=@{type='task_started';thread_id='other-agent';turn_id='other-turn'}}|ConvertTo-Json -Compress -Depth 8
$ambiguousStart='{"type":"event_msg","payload":{"type":"task_started","thread_id":"other-agent","thread_id":"agent-one","turn_id":"turn-one"}}'
$ownTerminal=@{type='event_msg';payload=@{type='task_complete';thread_id='agent-one';turn_id='turn-one'}}|ConvertTo-Json -Compress -Depth 8
$ambiguousTerminal='{"type":"event_msg","payload":{"type":"task_complete","thread_id":"other-agent","thread_id":"agent-one","turn_id":"turn-one"}}'
$invalidTerminal=@{type='event_msg';payload=@{type='task_complete';thread_id=42;turn_id='turn-one'}}|ConvertTo-Json -Compress -Depth 8
$unsafeComment=@{type='response_item';payload=@{type='message';role='assistant';phase='commentary';content=@(@{type='output_text';text='api_key=PRIVATE_SECRET'})}}|ConvertTo-Json -Compress -Depth 8
$unsafeMultipart=@{type='response_item';payload=@{type='message';role='assistant';phase='commentary';content=@(@{type='output_text';text='api_key=PRIVATE_SECRET'},@{type='output_text';text='  '})}}|ConvertTo-Json -Compress -Depth 8
$unsafeAgentMessage=@{type='event_msg';payload=@{type='agent_message';thread_id='agent-one';turn_id='turn-one';phase='commentary';message='password=PRIVATE_SECRET'}}|ConvertTo-Json -Compress -Depth 8
$unsafeItemMessage=@{type='event_msg';payload=@{type='item_completed';thread_id='agent-one';turn_id='turn-one';item=@{type='AgentMessage';phase='commentary';content=@(@{type='Text';text='secret=PRIVATE_SECRET'})}}}|ConvertTo-Json -Compress -Depth 8
$unsafeItemMultipart=@{type='event_msg';payload=@{type='item_completed';thread_id='agent-one';turn_id='turn-one';item=@{type='AgentMessage';phase='commentary';content=@(@{type='Text';text='secret=PRIVATE_SECRET'},@{type='Text';text=''})}}}|ConvertTo-Json -Compress -Depth 8
$invalidComment=@{type='response_item';payload=@{type='message';role='assistant';phase='commentary';content=@(@{type='output_text';text=@{data='SYNTHETIC_PRIVATE_VALUE'}})}}|ConvertTo-Json -Compress -Depth 8
$invalidAgentMessage=@{type='event_msg';payload=@{type='agent_message';thread_id='agent-one';turn_id='turn-one';phase='commentary';message=@{data='SYNTHETIC_PRIVATE_VALUE'}}}|ConvertTo-Json -Compress -Depth 8
$invalidItemMessage=@{type='event_msg';payload=@{type='item_completed';thread_id='agent-one';turn_id='turn-one';item=@{type='AgentMessage';phase='commentary';content=@(@{type='Text';text=@{data='SYNTHETIC_PRIVATE_VALUE'}})}}}|ConvertTo-Json -Compress -Depth 8
$blankComment=@{type='response_item';payload=@{type='message';role='assistant';phase='commentary';content=@(@{type='output_text';text='  '})}}|ConvertTo-Json -Compress -Depth 8
$oversizedComment=@{type='response_item';payload=@{type='message';role='assistant';phase='commentary';content=@(@{type='output_text';text=('x'*1048577)})}}|ConvertTo-Json -Compress -Depth 8
$ambiguousComment='{"type":"response_item","payload":{"type":"message","role":"assistant","phase":"commentary","thread_id":"other-agent","thread_id":"agent-one","content":[{"type":"output_text","text":"NOT_SAFE"}]}}'
$figma=@{type='event_msg';payload=@{type='item_completed';thread_id='agent-one';turn_id='turn-one';item=@{type='McpToolCall';id='figma-one';server='codex_apps';tool='figma.use_figma';status='completed';arguments=@{description='Checking Figma components';code='PRIVATE_SOURCE_CODE'};result=@{isError=$false;content='PRIVATE_TOOL_OUTPUT'}}}}|ConvertTo-Json -Compress -Depth 12
$sensitive=@{type='event_msg';payload=@{type='item_completed';thread_id='agent-one';turn_id='turn-one';item=@{type='Reasoning';summary_text=@('**api_key=PRIVATE_SECRET**');raw_content=@('PRIVATE_THOUGHT')}}}|ConvertTo-Json -Compress -Depth 8
$unlabelledReasoning=@{type='event_msg';payload=@{type='item_completed';thread_id='agent-one';turn_id='turn-one';item=@{type='Reasoning';summary_text=@('PRIVATE_THOUGHT');raw_content=@('PRIVATE_THOUGHT')}}}|ConvertTo-Json -Compress -Depth 8
Require ((Codex-ParseLastAgentActivity @($start,$record,$wrongThread,$wrongTurn) 'agent-one' 'turn-one') -ceq 'Examining event-label wording') 'The matching synthetic last record was not isolated.'
Require ((Codex-ParseLastAgentActivity @($start,$record,$comment) 'agent-one' 'turn-one') -ceq 'Checking the visible result') 'The visible commentary was not recovered from the matching file and turn.'
Require ((Codex-ParseLastAgentActivity @($start,$comment,$legacy) 'agent-one' 'turn-one') -ceq 'Examining the latest evidence') 'The newer legacy reasoning heading did not replace older commentary.'
Require ((Codex-ParseLastAgentActivity @($start,$legacy,$legacyEmpty) 'agent-one' 'turn-one') -ceq 'Examining the latest evidence') 'An empty reasoning record hid the last available safe heading.'
Require ((Codex-ParseLastAgentActivity @($start,$legacy,$legacyForeign) 'agent-one' 'turn-one') -ceq 'Examining the latest evidence') 'A legacy summary for another turn was attributed to this task.'
Require ((Codex-ParseLastAgentActivity @($start,$comment,$legacySecret) 'agent-one' 'turn-one') -ceq '') 'A sensitive summary or an older commentary was exposed.'
Require ((Codex-ParseLastAgentActivity @($start,$comment,$legacySecretMultipart) 'agent-one' 'turn-one') -ceq '') 'An empty summary part hid a newer sensitive summary.'
Require ((Codex-ParseLastAgentActivity @($start,$comment,$legacyNoHeading) 'agent-one' 'turn-one') -ceq '') 'A private unlabelled summary or an older commentary was exposed.'
Require ((Codex-ParseLastAgentActivity @($start,$comment,$legacyDuplicate) 'agent-one' 'turn-one') -ceq '') 'An ambiguous legacy summary or an older commentary was exposed.'
Require ((Codex-ParseLastAgentActivity @($start,$record,$laterStart,$legacy) 'agent-one' 'turn-one' $true) -ceq '') 'A conflicting newer turn was ignored in favor of long-turn proof.'
Require ((Codex-ParseLastAgentActivity @($legacy) 'agent-one' 'turn-one' $true) -ceq 'Examining the latest evidence') 'A verified long turn without a boundary in the tail lost its summary.'
Require ((Codex-ParseLastAgentActivity @($start,$record,$foreignComment) 'agent-one' 'turn-one') -ceq 'Examining event-label wording') 'Commentary from another turn was exposed.'
Require ((Codex-ParseLastAgentActivity @($start,$record,$terminal,$comment) 'agent-one' 'turn-one') -ceq 'Examining event-label wording') 'A record after the turn completed was attributed to it.'
Require ((Codex-ParseLastAgentActivity @($start,$record,$foreignTerminal,$comment) 'agent-one' 'turn-one') -ceq 'Checking the visible result') 'A foreign terminal hid newer commentary from this turn.'
Require ((Codex-ParseLastAgentActivity @($start,$record,$foreignStart,$comment) 'agent-one' 'turn-one') -ceq 'Checking the visible result') 'A foreign start hid newer commentary from this turn.'
Require ((Codex-ParseLastAgentActivity @($start,$record,$ambiguousStart,$comment) 'agent-one' 'turn-one') -ceq '') 'An ambiguous start was trusted.'
Require ((Codex-ParseLastAgentActivity @($start,$record,$ambiguousStart,$comment) 'agent-one' 'turn-one' $true) -ceq '') 'An ambiguous start was trusted with long-turn evidence.'
Require ((Codex-ParseLastAgentActivity @($start,$record,$ownTerminal,$comment) 'agent-one' 'turn-one') -ceq 'Examining event-label wording') 'An own terminal failed to end the current turn.'
Require ((Codex-ParseLastAgentActivity @($start,$record,$ownTerminal) 'agent-one' 'turn-one' $false $true) -ceq '') 'A terminated turn kept its last action in an active card.'
Require ((Codex-ParseLastAgentActivity @($start,$record,$foreignTerminal) 'agent-one' 'turn-one' $false $true) -ceq 'Examining event-label wording') 'Another task terminal hid the active task action.'
Require ((Codex-ParseLastAgentActivity @($start,$record,$ambiguousTerminal,$comment) 'agent-one' 'turn-one') -ceq '') 'An ambiguous terminal was trusted.'
Require ((Codex-ParseLastAgentActivity @($start,$record,$invalidTerminal,$comment) 'agent-one' 'turn-one') -ceq '') 'A terminal with an invalid thread identity was trusted.'
foreach($unsafe in @($unsafeComment,$unsafeMultipart,$unsafeAgentMessage,$unsafeItemMessage,$unsafeItemMultipart,$invalidComment,$invalidAgentMessage,$invalidItemMessage,$ambiguousComment)){
 Require ((Codex-ParseLastAgentActivity @($start,$record,$unsafe) 'agent-one' 'turn-one') -ceq '') 'Unsafe newer commentary exposed an older observation.'
}
Require ((Codex-ParseLastAgentActivity @($start,$record,$blankComment) 'agent-one' 'turn-one') -ceq 'Examining event-label wording') 'An empty commentary hid the last safe observation.'
Require ((Codex-ParseLastAgentActivity @($start,$record,$oversizedComment) 'agent-one' 'turn-one') -ceq '') 'An oversized newer commentary exposed an older observation.'
Require ((Codex-ParseLastAgentActivity @($start,$comment,$figma) 'agent-one' 'turn-one') -ceq 'Checking Figma components') 'A completed Figma action lost its safe description.'
Require ((Codex-ParseLastAgentActivity @($start,$sensitive,$unlabelledReasoning) 'agent-one' 'turn-one') -ceq '') 'A secret or non-heading reasoning was exposed.'
Require ((Codex-ParseLastAgentActivity @($start,$figma) 'other-agent' 'turn-one') -ceq '') 'A Figma action from another thread was exposed.'
Require ((Codex-ParseLastAgentActivity @($start,$wrongThread,$wrongTurn) 'agent-one' 'turn-one') -ceq '') 'A record from another agent or turn was exposed.'
Require ((Codex-ParseLastAgentActivity @($start,$record,$laterStart) 'agent-one' 'turn-one') -ceq '') 'An old turn was exposed after a later turn began.'
Require ((Codex-ParseLastAgentActivity @($record) 'agent-one' 'turn-one') -ceq '') 'A record without its turn boundary was exposed.'
$root=[PSCustomObject]@{Provider='codex';Active=$false;Paused=$false;Status='unknown';Activity='';TaskLastActivity='Checking Figma components'}
Require ((Localized-TaskActivity $root) -ceq 'Last: Checking Figma components' -and (Localized-CompactTaskActivity $root) -ceq 'Last: Checking Figma components') 'The root task lost its accurately labelled historical action.'
$root.Activity='Confirmed current operation';$root.Active=$true;$root.Status='running'
Require ((Localized-TaskActivity $root) -ceq 'Confirmed current operation') 'A historical action hid a genuinely current operation.'
$retained=@(Unconfirmed-Tasks @($root))
Require ($retained.Count -eq 1 -and -not $retained[0].TaskLastActivity) 'An unverified old-turn record survived a source outage.'
$agent=[PSCustomObject]@{Provider='codex';Active=$false;Paused=$false;Status='unknown';Activity='';AgentLastActivity='Examining event-label wording'}
Require ((Related-AgentActivity $agent $false) -ceq 'Last: Examining event-label wording') 'The last record was not labelled as history.'
Require ((Related-AgentActivity $agent $true) -ceq '') 'The compact view exposed the agent record.'
$group=[PSCustomObject]@{RelatedAgents=@($agent)};$before=Related-AgentFingerprint $group;$agent.AgentLastActivity='Another record'
Require ((Related-AgentFingerprint $group) -cne $before) 'A new last record did not trigger a UI refresh.'
$agent.AgentLastActivity='';$agent|Add-Member NoteProperty ActivityIsLast $true;$agent.Active=$true;$agent.Activity='Past operation'
Require ((Related-AgentActivity $agent $false) -ceq '') 'A past operation was displayed as current.'

# The source reader must recover a current turn whose start is outside the
# normal tail, while never assigning a previous turn's summary to a new one.
$fixture=[IO.Path]::GetFullPath((Join-Path ([IO.Path]::GetTempPath()) ('aitm-summary-'+[guid]::NewGuid().ToString('N'))))
$prefix=[IO.Path]::GetFullPath([IO.Path]::GetTempPath()).TrimEnd('\')+'\'
if(-not $fixture.StartsWith($prefix,[StringComparison]::OrdinalIgnoreCase) -or [IO.Directory]::Exists($fixture)){throw 'Unsafe synthetic fixture.'}
[void][IO.Directory]::CreateDirectory($fixture)
$path=Join-Path $fixture 'session.jsonl'
function Session-File([string]$id){if($id -ceq 'agent-one'){return $path};return ''}
$utf8=[Text.UTF8Encoding]::new($false)
try{
 $meta=@{type='session_meta';payload=@{id='agent-one'}}|ConvertTo-Json -Compress
 $padding=@{type='response_item';payload=@{type='function_call_output';output=('x'*524288)}}|ConvertTo-Json -Compress -Depth 4
 [IO.File]::WriteAllText($path,($meta+"`n"+$start+"`n"+$comment+"`n"),$utf8)
 $identity=[AITaskMonitor.CodexObservation.CodexRecentEventObserver]::CaptureHeaderIdentity($path,'agent-one')
 Require ([bool]$identity) 'The synthetic source identity was not captured.'
 $file=Get-Item -LiteralPath $path
 $version=[PSCustomObject]@{FileLength=[long]$file.Length;LastWriteUtcTicks=$file.LastWriteTimeUtc.Ticks}
 Require ((Codex-LastAgentActivity 'agent-one' 'turn:turn-one' $path $identity $version) -ceq 'Checking the visible result') 'The synthetic cached commentary was not loaded.'
 $checkpointLength=[long]$file.Length
 $checkpointBytes=[IO.File]::ReadAllBytes($path)
 $anchorStart=[Math]::Max(0,$checkpointBytes.Length-256)
 $anchor=[byte[]]::new($checkpointBytes.Length-$anchorStart)
 [Array]::Copy($checkpointBytes,$anchorStart,$anchor,0,$anchor.Length)
 $hash=[Security.Cryptography.SHA256]::Create()
 try{
  $checkpointDigest=[BitConverter]::ToString($hash.ComputeHash($anchor)).Replace('-','')
  $checkpointTailDigest=[BitConverter]::ToString($hash.ComputeHash($checkpointBytes)).Replace('-','')
 }finally{$hash.Dispose()}
 $anchored=Read-ObservedCodexTail $path 'agent-one' 2097152 $true $checkpointLength $checkpointDigest
 Require ($anchored -and $anchored.Contains('Checking the visible result')) 'A verified checkpoint tail could not be read.'
 Require (-not (Read-ObservedCodexTail $path 'agent-one' 2097152 $true $checkpointLength ('0'*64))) 'A checkpoint with a different anchor was trusted.'
 Require ([bool](Read-ObservedCodexTail $path 'agent-one' 2097152 $true $checkpointLength $checkpointDigest $checkpointLength $checkpointTailDigest)) 'The verified checkpoint tail digest was rejected.'
 Require (-not (Read-ObservedCodexTail $path 'agent-one' 2097152 $true $checkpointLength $checkpointDigest $checkpointLength ('0'*64))) 'A checkpoint with a different tail digest was trusted.'
 $middle=[int][Math]::Floor($legacy.Length/2)
 [IO.File]::AppendAllText($path,$legacy.Substring(0,$middle),$utf8)
 $anchored=Read-ObservedCodexTail $path 'agent-one' 2097152 $true $checkpointLength $checkpointDigest
 Require ($anchored -and $anchored.Contains('Checking the visible result') -and -not $anchored.Contains('PRIVATE_REASONING')) 'A later partial append invalidated or contaminated a verified checkpoint.'
 Require ((Codex-LastAgentActivity 'agent-one' 'turn:turn-one' $path $identity $version) -ceq '') 'A short incomplete record reused an older cached commentary.'
 [IO.File]::AppendAllText($path,($legacy.Substring($middle)+"`n"),$utf8)
 Require ((Codex-LastAgentActivity 'agent-one' 'turn:turn-one' $path $identity $version) -ceq 'Examining the latest evidence') 'A stale observer version hid the newer complete heading.'
 [IO.File]::WriteAllText($path,($meta+"`n"+$start+"`n"+$comment+"`n"),$utf8)
 for($i=0;$i -lt 5;$i++){[IO.File]::AppendAllText($path,($padding+"`n"),$utf8)}
 [IO.File]::AppendAllText($path,($legacy+"`n"),$utf8)
 $identity=[AITaskMonitor.CodexObservation.CodexRecentEventObserver]::CaptureHeaderIdentity($path,'agent-one')
 Require ([bool]$identity) 'The synthetic source identity was not captured.'
 $hash=[Security.Cryptography.SHA256]::Create()
 try{$before=[Convert]::ToBase64String($hash.ComputeHash([IO.File]::ReadAllBytes($path)))}finally{$hash.Dispose()}
 Require ((Codex-LastAgentActivity 'agent-one' 'turn:turn-one' $path $identity $null) -ceq 'Examining the latest evidence') 'The current summary was lost beyond the normal two MiB tail.'
 Require ((Codex-LastAgentActivity 'agent-one' 'turn:other-turn' $path $identity $null) -ceq '') 'A long turn was attributed to a different turn.'
 Require ((Codex-LastAgentActivity 'agent-one' 'turn:turn-one' $path 'wrong-identity' $null) -ceq '') 'A different source identity was trusted.'
 $hash=[Security.Cryptography.SHA256]::Create()
 try{$after=[Convert]::ToBase64String($hash.ComputeHash([IO.File]::ReadAllBytes($path)))}finally{$hash.Dispose()}
 Require ($before -ceq $after) 'Reading activity modified the synthetic journal.'
 [IO.File]::AppendAllText($path,'{"type":"event_msg","payload":',$utf8)
 Require ((Codex-LastAgentActivity 'agent-one' 'turn:turn-one' $path $identity $null) -ceq '') 'An incomplete final record allowed an old turn to be presented.'
 [IO.File]::AppendAllText($path,('{"type":"task_started","turn_id":"turn-two"}}'+"`n"+$legacy+"`n"),$utf8)
 Require ((Codex-LastAgentActivity 'agent-one' 'turn:turn-one' $path $identity $null) -ceq '') 'A previous turn was exposed after a new turn began.'
 Require ((Codex-LastAgentActivity 'agent-one' 'turn:turn-two' $path $identity $null) -ceq 'Examining the latest evidence') 'The new turn did not expose its own safe heading.'
 for($i=0;$i -lt 17;$i++){[IO.File]::AppendAllText($path,($padding+"`n"),$utf8)}
 [IO.File]::AppendAllText($path,($legacy+"`n"),$utf8)
 Require ((Codex-LastAgentActivity 'agent-one' 'turn:turn-two' $path $identity $null) -ceq '') 'A summary was exposed without a verified turn boundary inside the bounded scan.'
 $file=Get-Item -LiteralPath $path
 $terminalProof=[PSCustomObject]@{Ready=$true;Lifecycle='task_complete';IdentityToken=$identity;TurnId='turn-two';FileLength=[long]$file.Length;LastWriteUtcTicks=$file.LastWriteTimeUtc.Ticks}
 Require ((Codex-LastAgentActivity 'agent-one' 'turn:turn-two' $path $identity $null $terminalProof) -ceq '') 'A terminal lifecycle proof was accepted as an active turn.'
 $checkpointLength=[long]$file.Length
 $stream=[IO.File]::OpenRead($path)
 try{
  $anchor=[byte[]]::new([int][Math]::Min(256,$checkpointLength))
  [void]$stream.Seek($checkpointLength-$anchor.Length,[IO.SeekOrigin]::Begin)
  if($stream.Read($anchor,0,$anchor.Length) -ne $anchor.Length){throw 'Could not read synthetic checkpoint anchor.'}
  $checkpointTail=[byte[]]::new([int][Math]::Min(2097152,$checkpointLength))
  [void]$stream.Seek($checkpointLength-$checkpointTail.Length,[IO.SeekOrigin]::Begin)
  $read=0;while($read -lt $checkpointTail.Length){$n=$stream.Read($checkpointTail,$read,$checkpointTail.Length-$read);if($n -le 0){throw 'Could not read synthetic checkpoint tail.'};$read+=$n}
 }finally{$stream.Dispose()}
 $hash=[Security.Cryptography.SHA256]::Create()
 try{
  $checkpointDigest=[BitConverter]::ToString($hash.ComputeHash($anchor)).Replace('-','')
  $checkpointTailDigest=[BitConverter]::ToString($hash.ComputeHash($checkpointTail)).Replace('-','')
 }finally{$hash.Dispose()}
 $activeProof=[PSCustomObject]@{Ready=$true;Lifecycle='task_started';IdentityToken=$identity;TurnId='turn-two';FileLength=$checkpointLength;LastWriteUtcTicks=$file.LastWriteTimeUtc.Ticks;AnchorDigest=$checkpointDigest;TailLength=[long]$checkpointTail.Length;TailDigest=$checkpointTailDigest}
 $activeProof.AnchorDigest='invalid'
 Require ((Codex-LastAgentActivity 'agent-one' 'turn:turn-two' $path $identity $null $activeProof) -ceq '') 'A malformed checkpoint anchor was trusted.'
 $activeProof.AnchorDigest=$checkpointDigest
 Require ((Codex-LastAgentActivity 'agent-one' 'turn:turn-two' $path $identity $null $activeProof) -ceq 'Examining the latest evidence') 'A verified active checkpoint lost its action.'
 $stream=[IO.File]::Open($path,[IO.FileMode]::Open,[IO.FileAccess]::ReadWrite,[IO.FileShare]::ReadWrite)
 try{
  [void]$stream.Seek($checkpointLength-300,[IO.SeekOrigin]::Begin);$original=$stream.ReadByte()
  [void]$stream.Seek($checkpointLength-300,[IO.SeekOrigin]::Begin);$stream.WriteByte([byte]($original -bxor 1));$stream.Flush()
  Require ((Codex-LastAgentActivity 'agent-one' 'turn:turn-two' $path $identity $null $activeProof) -ceq '') 'An altered checkpoint tail outside the anchor was trusted.'
  [void]$stream.Seek($checkpointLength-300,[IO.SeekOrigin]::Begin);$stream.WriteByte([byte]$original);$stream.Flush()
 }finally{$stream.Dispose()}
 [IO.File]::AppendAllText($path,'{"type":"event_msg","payload":',$utf8)
 Require ((Codex-LastAgentActivity 'agent-one' 'turn:turn-two' $path $identity $null $activeProof) -ceq '') 'A checkpoint was trusted across an unverified later append.'
 $activeProof.AnchorDigest='0'*64
 Require ((Codex-LastAgentActivity 'agent-one' 'turn:turn-two' $path $identity $null $activeProof) -ceq '') 'A checkpoint with a mismatched anchor exposed an action.'
}finally{
 if([IO.File]::Exists($path)){[IO.File]::Delete($path)}
 if([IO.Directory]::Exists($fixture)){[IO.Directory]::Delete($fixture)}
}
Write-Output 'Synthetic assistant activity: legacy and long-turn headings, turn/source isolation, history label and compact privacy passed.'
'@
& ([scriptblock]::Create(($definitions -join "`n")+"`n"+$checks))
