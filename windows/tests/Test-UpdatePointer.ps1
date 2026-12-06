$ErrorActionPreference='Stop'
Set-StrictMode -Version 2.0
$appRoot=[IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..\app'))
$tokens=$null;$errors=$null
$ast=[Management.Automation.Language.Parser]::ParseFile((Join-Path $appRoot 'CodexProgress.ps1'),[ref]$tokens,[ref]$errors)
if($errors.Count){throw 'Could not parse the update controller.'}
$definition=$ast.Find({param($item) $item -is [Management.Automation.Language.FunctionDefinitionAst] -and $item.Name -eq 'Invoke-UpdateCheckTick'},$true)
if($null -eq $definition){throw 'Missing update controller.'}
. ([scriptblock]::Create($definition.Extent.Text))
. (Join-Path $appRoot 'ReleaseUpdates.ps1')
Initialize-UpdateTransport
Add-Type -ReferencedAssemblies System.Net.Http -TypeDefinition @'
using System;
using System.Collections.Generic;
using System.IO;
using System.Net;
using System.Net.Http;
using System.Threading;
using System.Threading.Tasks;

public sealed class SyntheticPointerHandler : HttpMessageHandler {
 public readonly List<string> Urls = new List<string>();
 public readonly ManualResetEventSlim PointerCalled = new ManualResetEventSlim();
 public readonly TaskCompletionSource<HttpResponseMessage> Pointer = new TaskCompletionSource<HttpResponseMessage>();
 public readonly TaskCompletionSource<HttpResponseMessage> Fallback = new TaskCompletionSource<HttpResponseMessage>();
 public bool Disposed;
 protected override Task<HttpResponseMessage> SendAsync(HttpRequestMessage request, CancellationToken cancellation) {
  string url = request.RequestUri.AbsoluteUri;
  lock (Urls) { Urls.Add(url); }
  if (url == "https://raw.githubusercontent.com/trueakaru-stack/ai-task-monitor/main/updates/windows.json") { PointerCalled.Set(); return Pointer.Task; }
  if (url == "https://api.github.com/repos/trueakaru-stack/ai-task-monitor/releases?per_page=100") return Fallback.Task;
  throw new InvalidOperationException("Unexpected synthetic request URL.");
 }
 protected override void Dispose(bool disposing) { Disposed = true; base.Dispose(disposing); }
}
public sealed class SyntheticInterruptedPointerBody : HttpContent {
 protected override Task SerializeToStreamAsync(Stream destination, TransportContext context) {
  byte[] partial = { 0x5b, 0x7b };
  destination.Write(partial, 0, partial.Length);
  var failed = new TaskCompletionSource<bool>();
  failed.SetException(new IOException("Synthetic connection interruption."));
  return failed.Task;
 }
 protected override bool TryComputeLength(out long length) { length = 0; return false; }
}
public sealed class SyntheticStalledPointerBody : HttpContent {
 public readonly ManualResetEventSlim Started = new ManualResetEventSlim();
 public readonly TaskCompletionSource<bool> Pending = new TaskCompletionSource<bool>();
 public bool Disposed;
 protected override Task SerializeToStreamAsync(Stream destination, TransportContext context) {
  byte[] partial = { 0x5b, 0x7b };
  destination.Write(partial, 0, partial.Length);
  Started.Set();
  return Pending.Task;
 }
 protected override bool TryComputeLength(out long length) { length = 0; return false; }
 protected override void Dispose(bool disposing) {
  if (disposing) { Disposed = true; Pending.TrySetException(new IOException("Synthetic body closed.")); }
  base.Dispose(disposing);
 }
}
public sealed class SyntheticOverflowPointerBody : HttpContent {
 public bool Started;
 protected override async Task SerializeToStreamAsync(Stream destination, TransportContext context) {
  Started = true;
  byte[] bytes = new byte[65536];
  for (int i = 0; i < 17; i++) await destination.WriteAsync(bytes, 0, bytes.Length).ConfigureAwait(false);
 }
 protected override bool TryComputeLength(out long length) { length = 0; return false; }
}
'@

$script:assertions=0
function Assert([bool]$condition,[string]$message){$script:assertions++;if(-not $condition){throw $message}}
function Await-Task($task,[int]$milliseconds=6000){
 if(-not $task.Wait($milliseconds)){throw 'A synthetic update task timed out.'}
 return $task.GetAwaiter().GetResult()
}
function New-Response([int]$status,[string]$body=''){
 $response=[Net.Http.HttpResponseMessage]::new([Enum]::ToObject([Net.HttpStatusCode],$status))
 $response.Content=[Net.Http.StringContent]::new($body,[Text.Encoding]::UTF8,'application/json')
 return $response
}
function Add-Header($response,[string]$name,[string]$value){
 if(-not $response.Headers.TryAddWithoutValidation($name,$value)){throw 'Could not add a synthetic header.'}
}
function Show-PendingUpdate {$script:shown++}
function Start-UpdateTransport([Threading.CancellationToken]$cancellation){
 return [AITaskMonitor.Updates.Transport]::StartWithFallback($cancellation,5000,$script:handler)
}
function Reset-Controller {
 $script:isStoreEdition=$false;$script:releaseUpdatesAvailable=$true
 $script:releaseUpdatesPath=Join-Path $appRoot 'ReleaseUpdates.ps1'
 $script:currentVersion='0.2.16';$script:availableUpdate=$null;$script:shown=0
 $script:updateRequest=$null;$script:updateCancellation=$null
 $script:updateParser=$null;$script:updateParserRequest=$null;$script:updateTransportResult=$null
 $script:updateRetry=New-UpdateRetryState;$script:handler=[SyntheticPointerHandler]::new()
}
function Pump-UntilScheduled {
 for($i=0;$i -lt 500;$i++){
  Invoke-UpdateCheckTick
  if($script:updateRetry.HasSchedule -and $null -eq $script:updateRequest -and $null -eq $script:updateParserRequest){return}
  Start-Sleep -Milliseconds 10
 }
 throw 'Synthetic controller did not finish.'
}

$pointer='https://raw.githubusercontent.com/trueakaru-stack/ai-task-monitor/main/updates/windows.json'
$api='https://api.github.com/repos/trueakaru-stack/ai-task-monitor/releases?per_page=100'
$good='[{"tag_name":"v0.2.17","draft":false,"assets":[{"name":"AITaskMonitorSetup.exe","browser_download_url":"https://github.com/trueakaru-stack/ai-task-monitor/releases/download/v0.2.17/AITaskMonitorSetup.exe"}]}]'
$moduleText=[IO.File]::ReadAllText((Join-Path $appRoot 'ReleaseUpdates.ps1'))
$moduleAst=[Management.Automation.Language.Parser]::ParseInput($moduleText,[ref]$tokens,[ref]$errors)
if($errors.Count){throw 'Could not parse the update transport.'}
$start=$moduleAst.Find({param($item) $item -is [Management.Automation.Language.FunctionDefinitionAst] -and $item.Name -eq 'Start-UpdateTransport'},$true)
Assert ($null -ne $start -and $start.Extent.Text -match '::StartWithFallback\(') 'The application does not use the pointer-first transport.'
Assert ([AITaskMonitor.Updates.Transport]::PointerUrl -ceq $pointer) 'The pointer URL changed.'

# The API may be rate limited: a valid pointer must not request it at all.
Reset-Controller
$script:handler.Pointer.SetResult((New-Response 200 $good))
$script:handler.Fallback.SetResult((New-Response 403))
Invoke-UpdateCheckTick;Pump-UntilScheduled
Assert ($script:shown -eq 1 -and $script:availableUpdate.Version -ceq '0.2.17') 'A trusted pointer did not reach the controller.'
Assert ($script:handler.Urls.Count -eq 1 -and $script:handler.Urls[0] -ceq $pointer -and $script:handler.Disposed) 'The API was contacted despite a successful pointer.'

# HTTP errors without a server prohibition may fall back to the API.
$now=[DateTimeOffset]::Parse('2026-01-01T00:00:00Z')
foreach($status in @(404,503)){
 Reset-Controller
 $script:handler.Pointer.SetResult((New-Response $status))
 $script:handler.Fallback.SetResult((New-Response 200 $good))
 Invoke-UpdateCheckTick;Pump-UntilScheduled
 Assert ($script:shown -eq 1 -and $script:availableUpdate.Version -ceq '0.2.17' -and $script:handler.Urls.Count -eq 2 -and $script:handler.Urls[0] -ceq $pointer -and $script:handler.Urls[1] -ceq $api) 'An allowed HTTP failure did not use the trusted fallback.'
}
# Preserve a prior reset hint relative to its own server Date after fallback.
$h=[SyntheticPointerHandler]::new();$response=New-Response 503
Add-Header $response 'Date' ($now.ToString('r',[Globalization.CultureInfo]::InvariantCulture))
Add-Header $response 'X-RateLimit-Remaining' '5'
Add-Header $response 'X-RateLimit-Reset' ($now.AddHours(72).ToUnixTimeSeconds().ToString([Globalization.CultureInfo]::InvariantCulture))
$h.Pointer.SetResult($response);$apiSuccess=New-Response 200 $good
Add-Header $apiSuccess 'Date' ($now.AddDays(1).ToString('r',[Globalization.CultureInfo]::InvariantCulture))
$h.Fallback.SetResult($apiSuccess)
$result=Await-Task ([AITaskMonitor.Updates.Transport]::StartWithFallback([Threading.CancellationToken]::None,5000,$h))
$state=New-UpdateRetryState;Set-UpdateRetryResult $state $true $result 100 $now
Assert ($result.Success -and $h.Urls.Count -eq 2 -and [TimeSpan]::FromTicks($state.DelayTicks) -eq [TimeSpan]::FromHours(72)) 'A prior server deadline was lost or compared with the wrong Date.'

# Redirects, throttling and any explicit retry hint must never be bypassed.
foreach($case in @('redirect','forbidden','too-many','retry-after','invalid-retry-after','empty-rate-limit')){
 $h=[SyntheticPointerHandler]::new()
 $response=switch($case){
  'redirect' {New-Response 302}
  'forbidden' {New-Response 403}
  'too-many' {New-Response 429}
  'retry-after' {New-Response 503}
  'invalid-retry-after' {New-Response 503}
  'empty-rate-limit' {New-Response 503}
 }
 if($case -eq 'redirect'){Add-Header $response 'Location' 'https://evil.example/redirected.json'}
 if($case -eq 'retry-after'){
  Add-Header $response 'Date' ($now.ToString('r',[Globalization.CultureInfo]::InvariantCulture))
  Add-Header $response 'Retry-After' ($now.AddHours(48).ToString('r',[Globalization.CultureInfo]::InvariantCulture))
 }
 if($case -eq 'invalid-retry-after'){Add-Header $response 'Retry-After' 'invalid'}
 if($case -eq 'empty-rate-limit'){
  Add-Header $response 'Date' ($now.ToString('r',[Globalization.CultureInfo]::InvariantCulture))
  Add-Header $response 'X-RateLimit-Remaining' '0'
  Add-Header $response 'X-RateLimit-Reset' ($now.AddHours(72).ToUnixTimeSeconds().ToString([Globalization.CultureInfo]::InvariantCulture))
 }
 $h.Pointer.SetResult($response);$h.Fallback.SetResult((New-Response 200 $good))
 $result=Await-Task ([AITaskMonitor.Updates.Transport]::StartWithFallback([Threading.CancellationToken]::None,5000,$h))
 Assert (-not $result.Success -and $null -eq $result.Json -and $h.Urls.Count -eq 1) ('A prohibited fallback was attempted: '+$case)
 if($case -eq 'retry-after' -or $case -eq 'empty-rate-limit'){
  $state=New-UpdateRetryState;Set-UpdateRetryResult $state $false $result 100 $now
  $expected=if($case -eq 'retry-after'){48}else{72}
  Assert ([TimeSpan]::FromTicks($state.DelayTicks) -eq [TimeSpan]::FromHours($expected)) ('A retry deadline was shortened: '+$case)
 }
}

# Transport exceptions use the fallback; a rate-limited fallback keeps its hint.
$h=[SyntheticPointerHandler]::new()
$h.Pointer.SetException([Net.Http.HttpRequestException]::new('Synthetic network error.'))
$limited=New-Response 403
Add-Header $limited 'Date' $now.ToString('r',[Globalization.CultureInfo]::InvariantCulture)
Add-Header $limited 'Retry-After' '259200'
$h.Fallback.SetResult($limited)
$result=Await-Task ([AITaskMonitor.Updates.Transport]::StartWithFallback([Threading.CancellationToken]::None,5000,$h))
$state=New-UpdateRetryState;Set-UpdateRetryResult $state $false $result 100 $now
Assert (-not $result.Success -and $result.StatusCode -eq 403 -and $h.Urls.Count -eq 2 -and [TimeSpan]::FromTicks($state.DelayTicks) -eq [TimeSpan]::FromHours(72)) 'A rate-limited fallback lost its deadline.'

$h=[SyntheticPointerHandler]::new()
$h.Pointer.SetException([Net.Http.HttpRequestException]::new('Synthetic network error.'))
$h.Fallback.SetResult((New-Response 200 $good))
$result=Await-Task ([AITaskMonitor.Updates.Transport]::StartWithFallback([Threading.CancellationToken]::None,5000,$h))
Assert ($result.Success -and $h.Urls.Count -eq 2 -and (Find-PlatformUpdate $result.Json '0.2.16' 'windows').Version -ceq '0.2.17') 'A transport error did not use the trusted fallback.'

# Malformed or untrusted pointer content cannot show an invented update.
foreach($bad in @('[broken]', '[{"tag_name":"v9.0.0","draft":false,"assets":[{"name":"setup.exe","browser_download_url":"https://evil.example/setup.exe"}]}]')){
 Reset-Controller
 $script:handler.Pointer.SetResult((New-Response 200 $bad))
 $script:handler.Fallback.SetResult((New-Response 200 $good))
 Invoke-UpdateCheckTick;Pump-UntilScheduled
 Assert ($script:shown -eq 0 -and $null -eq $script:availableUpdate -and $script:handler.Urls.Count -eq 1) 'Invalid pointer data reached the UI or caused a fallback.'
}
foreach($url in @(
 'http://github.com/trueakaru-stack/ai-task-monitor/releases/download/v9.0.0/setup.exe',
 'https://github.com.evil.example/trueakaru-stack/ai-task-monitor/releases/download/v9.0.0/setup.exe',
 'https://user@github.com/trueakaru-stack/ai-task-monitor/releases/download/v9.0.0/setup.exe',
 'https://github.com:444/trueakaru-stack/ai-task-monitor/releases/download/v9.0.0/setup.exe',
 'https://github.com/trueakaru-stack/ai-task-monitor/releases/download/v9.0.0/setup.exe?download=1',
 'https://github.com/trueakaru-stack/ai-task-monitor/releases/download/v8.0.0/setup.exe'
)){
 $badRelease=@(@{tag_name='v9.0.0';draft=$false;assets=@(@{name='setup.exe';browser_download_url=$url})}) | ConvertTo-Json -Depth 5 -Compress
 if(-not $badRelease.StartsWith('[')){$badRelease='['+$badRelease+']'}
 Assert ((Test-ReleasePayload $badRelease) -and $null -eq (Find-PlatformUpdate $badRelease '0.2.16' 'windows')) 'An untrusted installer URL was accepted.'
}

# A successful HTTP response whose body exceeds the limit is not a fallback.
$h=[SyntheticPointerHandler]::new();$h.Pointer.SetResult((New-Response 200 ('x'*1048577)))
$h.Fallback.SetResult((New-Response 200 $good))
$result=Await-Task ([AITaskMonitor.Updates.Transport]::StartWithFallback([Threading.CancellationToken]::None,5000,$h))
Assert (-not $result.Success -and $null -eq $result.Json -and $h.Urls.Count -eq 1) 'An oversized pointer selected a fallback or exposed content.'

# Unknown-length overflow is rejected without retrying another source.
$h=[SyntheticPointerHandler]::new();$response=New-Response 200
$response.Content.Dispose();$overflow=[SyntheticOverflowPointerBody]::new();$response.Content=$overflow
$h.Pointer.SetResult($response);$h.Fallback.SetResult((New-Response 200 $good))
$result=Await-Task ([AITaskMonitor.Updates.Transport]::StartWithFallback([Threading.CancellationToken]::None,5000,$h))
Assert ($overflow.Started -and -not $result.Success -and $result.InvalidBody -and $h.Urls.Count -eq 1) 'An overflowing streamed body used a fallback.'

# Once headers arrive, a broken or stalled body may still use the fallback.
$h=[SyntheticPointerHandler]::new();$response=New-Response 200
$response.Content.Dispose();$response.Content=[SyntheticInterruptedPointerBody]::new()
$h.Pointer.SetResult($response);$h.Fallback.SetResult((New-Response 200 $good))
$result=Await-Task ([AITaskMonitor.Updates.Transport]::StartWithFallback([Threading.CancellationToken]::None,5000,$h))
Assert ($result.Success -and $result.Previous.StatusCode -eq 200 -and $result.Previous.TransportFailure -and $h.Urls.Count -eq 2) 'An interrupted body did not use the fallback.'

$h=[SyntheticPointerHandler]::new();$response=New-Response 200
$response.Content.Dispose();$slow=[SyntheticStalledPointerBody]::new();$response.Content=$slow
$h.Pointer.SetResult($response);$h.Fallback.SetResult((New-Response 200 $good))
$task=[AITaskMonitor.Updates.Transport]::StartWithFallback([Threading.CancellationToken]::None,3000,$h)
Assert ($slow.Started.Wait(3000)) 'The synthetic body did not start.'
$result=Await-Task $task
Assert ($result.Success -and $result.Previous.StatusCode -eq 200 -and $result.Previous.TransportFailure -and $slow.Disposed -and $h.Urls.Count -eq 2) 'A stalled body did not use the remaining deadline.'

# Explicit server limits still forbid fallback when the body is interrupted.
$h=[SyntheticPointerHandler]::new();$response=New-Response 200
$response.Content.Dispose();$response.Content=[SyntheticInterruptedPointerBody]::new()
Add-Header $response 'Retry-After' '172800'
$h.Pointer.SetResult($response);$h.Fallback.SetResult((New-Response 200 $good))
$result=Await-Task ([AITaskMonitor.Updates.Transport]::StartWithFallback([Threading.CancellationToken]::None,5000,$h))
$state=New-UpdateRetryState;Set-UpdateRetryResult $state $false $result 100 $now
Assert (-not $result.Success -and $result.TransportFailure -and $h.Urls.Count -eq 1 -and [TimeSpan]::FromTicks($state.DelayTicks) -eq [TimeSpan]::FromHours(48)) 'An interrupted rate-limited body bypassed its retry hint.'

$h=[SyntheticPointerHandler]::new();$response=New-Response 200
$response.Content.Dispose();$response.Content=[SyntheticInterruptedPointerBody]::new()
Add-Header $response 'X-RateLimit-Remaining' '0'
Add-Header $response 'X-RateLimit-Reset' ($now.AddHours(72).ToUnixTimeSeconds().ToString([Globalization.CultureInfo]::InvariantCulture))
Add-Header $response 'Date' ($now.ToString('r',[Globalization.CultureInfo]::InvariantCulture))
$h.Pointer.SetResult($response);$h.Fallback.SetResult((New-Response 200 $good))
$result=Await-Task ([AITaskMonitor.Updates.Transport]::StartWithFallback([Threading.CancellationToken]::None,5000,$h))
$state=New-UpdateRetryState;Set-UpdateRetryResult $state $false $result 100 $now
Assert (-not $result.Success -and $result.TransportFailure -and $h.Urls.Count -eq 1 -and [TimeSpan]::FromTicks($state.DelayTicks) -eq [TimeSpan]::FromHours(72)) 'An interrupted exhausted body bypassed its reset deadline.'

# A fully received body with invalid encoding cannot trigger fallback.
$h=[SyntheticPointerHandler]::new();$response=New-Response 200 '[]'
$response.Content.Headers.ContentType.CharSet='synthetic-invalid-charset'
$h.Pointer.SetResult($response);$h.Fallback.SetResult((New-Response 200 $good))
$result=Await-Task ([AITaskMonitor.Updates.Transport]::StartWithFallback([Threading.CancellationToken]::None,5000,$h))
Assert (-not $result.Success -and $result.InvalidBody -and $h.Urls.Count -eq 1) 'An undecodable complete body used a fallback.'

# Cancellation prevents the second request, even while the pointer is pending.
$h=[SyntheticPointerHandler]::new();$h.Fallback.SetResult((New-Response 200 $good))
$cancel=[Threading.CancellationTokenSource]::new()
try {
 $task=[AITaskMonitor.Updates.Transport]::StartWithFallback($cancel.Token,5000,$h)
 Assert ($h.PointerCalled.Wait(3000)) 'The pending pointer request did not start.'
 $cancel.Cancel();$result=Await-Task $task
 Assert (-not $result.Success -and $null -eq $result.Json -and $h.Urls.Count -eq 1) 'Cancellation started the fallback or returned an update.'
 [void]$h.Pointer.TrySetCanceled()
} finally {$cancel.Dispose()}

# Cancellation during an already-started body must not start the fallback.
$h=[SyntheticPointerHandler]::new();$response=New-Response 200
$response.Content.Dispose();$slow=[SyntheticStalledPointerBody]::new();$response.Content=$slow
$h.Pointer.SetResult($response);$h.Fallback.SetResult((New-Response 200 $good))
$cancel=[Threading.CancellationTokenSource]::new()
try {
 $task=[AITaskMonitor.Updates.Transport]::StartWithFallback($cancel.Token,5000,$h)
 Assert ($slow.Started.Wait(3000)) 'The cancellable body did not start.'
 $cancel.Cancel();$result=Await-Task $task
 Assert (-not $result.Success -and $null -eq $result.Json -and $slow.Disposed -and $h.Urls.Count -eq 1) 'Cancellation during a body started the fallback.'
} finally {$cancel.Dispose()}

# A stalled pointer gets half the total deadline so a healthy API can recover.
$h=[SyntheticPointerHandler]::new();$h.Fallback.SetResult((New-Response 200 $good))
$result=Await-Task ([AITaskMonitor.Updates.Transport]::StartWithFallback([Threading.CancellationToken]::None,3000,$h))
Assert ($result.Success -and $h.Urls.Count -eq 2 -and $h.Urls[0] -ceq $pointer -and $h.Urls[1] -ceq $api) 'A pointer timeout did not use the remaining deadline for the API.'
[void]$h.Pointer.TrySetCanceled()

Write-Output "Update pointer: $script:assertions assertions; primary, fallback, trust, limits, cancellation and retry hints verified offline."
