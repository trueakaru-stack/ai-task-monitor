Set-StrictMode -Version 2.0
. ([IO.Path]::Combine($PSScriptRoot,'ProviderDiscovery.ps1'))

# Only the exact runtime and npm command names are considered. Empty PATH
# components do not implicitly include the process working directory.
function Find-DeepSeekApplication {
 param([Parameter(Mandatory=$true)][ValidateSet('node.exe','dsh.cmd','pnpm.cmd')][string]$Name)
 $search=[Environment]::GetEnvironmentVariable('PATH','Process')
 if([string]::IsNullOrEmpty($search)){return}
 $seen=[Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
 foreach($directory in $search.Split(';')){
  if([string]::IsNullOrEmpty($directory)){continue}
  try{$candidate=[IO.Path]::Combine($directory,$Name)}catch{continue}
  if([IO.File]::Exists($candidate) -and $seen.Add($candidate)){$candidate}
 }
}

# Resolve only installation paths. Profile contents are read by the bridge after
# a user opens settings or the monitor checks an already connected source.
function Get-DeepSeekRuntimeContext {
 param([Parameter(Mandatory=$true)][string]$AppRoot)
 $nodes=@(Find-DeepSeekApplication 'node.exe')
 $node=if($nodes.Count){[string]$nodes[0]}else{''}
 $dshCommands=@(Find-DeepSeekApplication 'dsh.cmd')
 $pnpmCommands=@(Find-DeepSeekApplication 'pnpm.cmd')
 $dshCandidates=[Collections.Generic.List[string]]::new()
 $pnpmCandidates=[Collections.Generic.List[string]]::new()
 foreach($command in $dshCommands){
  $directory=[IO.Path]::GetDirectoryName([string]$command)
  $dshCandidates.Add([IO.Path]::Combine($directory,'node_modules\@deepseek-ai\dsh\package.json'))
  $dshCandidates.Add([IO.Path]::Combine($directory,'..\@deepseek-ai\dsh\package.json'))
 }
 foreach($command in $pnpmCommands){
  $directory=[IO.Path]::GetDirectoryName([string]$command)
  foreach($file in @('pnpm.mjs','pnpm.cjs')){
   $pnpmCandidates.Add([IO.Path]::Combine($directory,('node_modules\pnpm\bin\'+$file)))
   $pnpmCandidates.Add([IO.Path]::Combine($directory,('..\pnpm\bin\'+$file)))
  }
 }
 if($env:APPDATA){
  $dshCandidates.Add([IO.Path]::Combine($env:APPDATA,'npm\node_modules\@deepseek-ai\dsh\package.json'))
  foreach($file in @('pnpm.mjs','pnpm.cjs')){$pnpmCandidates.Add([IO.Path]::Combine($env:APPDATA,('npm\node_modules\pnpm\bin\'+$file)))}
 }
 $anchor='';foreach($candidate in $dshCandidates){if([IO.File]::Exists($candidate)){$anchor=$candidate;break}}
 $pnpm='';foreach($candidate in $pnpmCandidates){if([IO.File]::Exists($candidate)){$pnpm=$candidate;break}}
 $dshHome = if($env:DSH_HOME -and $env:DSH_HOME.Trim()){
  $configuredHome = $env:DSH_HOME.Trim()
  # IsPathRooted also accepts paths relative to the current drive or directory.
  # Only accept a drive-qualified or complete UNC path, never a device path.
  if($configuredHome -notmatch '^(?:[A-Za-z]:[\\/]|[\\/]{2}[^\\/.?][^\\/]*[\\/][^\\/]+(?:[\\/]|$))'){return $null}
  try{[IO.Path]::GetFullPath($configuredHome)}catch{return $null}
 }elseif($env:USERPROFILE){[IO.Path]::Combine($env:USERPROFILE,'.dsh')}else{''}
 $assets=[IO.Path]::Combine($AppRoot,'integrations')
 $bridge=[IO.Path]::Combine($assets,'deepseek-setup.mjs')
 if(-not $node -or -not $anchor -or -not $pnpm -or -not $dshHome -or -not [IO.File]::Exists($bridge)){return $null}
 return [PSCustomObject]@{Node=[IO.Path]::GetFullPath($node);Home=[IO.Path]::GetFullPath($dshHome);Assets=[IO.Path]::GetFullPath($assets);Anchor=[IO.Path]::GetFullPath($anchor);Pnpm=[IO.Path]::GetFullPath($pnpm);Bridge=[IO.Path]::GetFullPath($bridge)}
}

function Start-DeepSeekRuntimeRequest {
 param([Parameter(Mandatory=$true)]$Context,[ValidateSet('list','connect','disconnect')][string]$Action,[string]$Profile='',[string]$ExpectedScope='')
 if($Action -ne 'list' -and -not $Profile){throw 'A DeepSeek profile is required.'}
 if($ExpectedScope -and ($Action -ne 'disconnect' -or $ExpectedScope -cnotmatch '^[a-f0-9]{32}$')){throw 'Invalid DeepSeek scope.'}
 $request = @{action=$Action;home=[string]$Context.Home}
 $request.installAnchor=[string]$Context.Anchor;$request.pnpmScript=[string]$Context.Pnpm
 if($Action -ne 'list'){
  $request.profile=$Profile;$request.assets=[string]$Context.Assets
 }
 if($ExpectedScope){$request.expectedScope=$ExpectedScope}
 $body = $request | ConvertTo-Json -Compress
 $start = [Diagnostics.ProcessStartInfo]::new()
 $start.FileName=[string]$Context.Node
 $start.Arguments='"'+[string]$Context.Bridge+'"'
 $start.WorkingDirectory=[string]$Context.Assets
 $start.UseShellExecute=$false;$start.CreateNoWindow=$true;$start.WindowStyle=[Diagnostics.ProcessWindowStyle]::Hidden
 $start.RedirectStandardInput=$true;$start.RedirectStandardOutput=$true;$start.RedirectStandardError=$true
 $start.StandardOutputEncoding=[Text.UTF8Encoding]::new($false)
 $start.StandardErrorEncoding=[Text.UTF8Encoding]::new($false)
 $process=[Diagnostics.Process]::Start($start)
 try{
  $output=$process.StandardOutput.ReadToEndAsync();$errors=$process.StandardError.ReadToEndAsync()
  $bytes=[Text.Encoding]::UTF8.GetBytes($body)
  $process.StandardInput.BaseStream.Write($bytes,0,$bytes.Length)
  $process.StandardInput.Close()
  return [PSCustomObject]@{Process=$process;Output=$output;Errors=$errors;Action=$Action;Profile=$Profile;ExpectedScope=$ExpectedScope;Started=[DateTimeOffset]::UtcNow;ExitObserved=$null}
 }catch{
  $process.Dispose()
  throw
 }
}

function Receive-DeepSeekRuntimeRequest {
 param([Parameter(Mandatory=$true)]$Request)
 if(-not $Request.Process.HasExited){return $null}
 if(-not $Request.Output.IsCompleted -or -not $Request.Errors.IsCompleted){
  if($null -eq $Request.PSObject.Properties['ExitObserved']){$Request|Add-Member NoteProperty ExitObserved $null}
  if($null -eq $Request.ExitObserved){$Request.ExitObserved=[DateTimeOffset]::UtcNow;return $null}
  if(([DateTimeOffset]::UtcNow-[DateTimeOffset]$Request.ExitObserved).TotalSeconds -lt 5){return $null}
  $Request.Process.Dispose();throw 'DeepSeek setup output timed out.'
 }
 try{
  $output=$Request.Output.GetAwaiter().GetResult()
  $errorText=$Request.Errors.GetAwaiter().GetResult()
  if($output.Length -gt 131072 -or $errorText.Length -gt 0){throw 'DeepSeek setup returned invalid output.'}
  $response=$output | ConvertFrom-Json
  if($null -eq $response -or $response.ok -isnot [bool]){throw 'DeepSeek setup returned invalid output.'}
  if(-not $response.ok){return [PSCustomObject]@{Ok=$false;Error=[string]$response.error;Action=$Request.Action;Profile=$Request.Profile;Result=$null}}
  if($Request.Process.ExitCode -ne 0){throw 'DeepSeek setup failed.'}
  return [PSCustomObject]@{Ok=$true;Error='';Action=$Request.Action;Profile=$Request.Profile;Result=$response.result}
 }finally{$Request.Process.Dispose()}
}

function New-DeepSeekMonitorController {
 param([Parameter(Mandatory=$true)][string]$AppRoot,$FixtureContext=$null,$FixtureDiscoveryGate=$null)
 return [PSCustomObject]@{AppRoot=$AppRoot;FixtureContext=$FixtureContext;FixtureDiscoveryGate=$FixtureDiscoveryGate;Discovery=$null;Context=$null;Request=$null;Profiles=@();Seen=[Collections.Hashtable]::new([StringComparer]::Ordinal);UncertainAfterDisconnect=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal);ConfirmedDisconnectedScopes=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal);ConfirmedDisconnectedNames=[Collections.Hashtable]::new([StringComparer]::Ordinal);RetiredProfileNames=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal);AmbiguousScopes=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal);ScopeHistoryLost=$false;Scanned=$false;LastError='';ActionError='';NextScan=[DateTimeOffset]::MinValue}
}

function Add-DeepSeekAmbiguousScope {
 param($Controller,[string]$Scope)
 if($Scope -cnotmatch '^[a-f0-9]{32}$' -or $Controller.AmbiguousScopes.Contains($Scope)){return}
 if($Controller.AmbiguousScopes.Count -ge 256){$Controller.ScopeHistoryLost=$true;return}
 [void]$Controller.AmbiguousScopes.Add($Scope)
}

function Test-DeepSeekScopeConflict {
 param($Controller,[string]$Name,[string]$Scope)
 if($Controller.ScopeHistoryLost -or $Controller.AmbiguousScopes.Contains($Scope)){return $true}
 foreach($other in @($Controller.Seen.Keys)){
  if([string]$other -cne $Name -and [string]$Controller.Seen[$other] -ceq $Scope){return $true}
 }
 foreach($item in @($Controller.Profiles)){
  if($item.State -eq 'connected' -and $item.Name -cne $Name -and $item.Scope -ceq $Scope){return $true}
 }
 return $false
}

function Confirm-DeepSeekDisconnectedProfile {
 param($Controller,[string]$Name,[string]$Scope)
 if($Scope -cnotmatch '^[a-f0-9]{32}$' -or -not $Controller.Seen.ContainsKey($Name) -or [string]$Controller.Seen[$Name] -cne $Scope){return $false}
 if((Test-DeepSeekScopeConflict $Controller $Name $Scope) -or @($Controller.Profiles | Where-Object {$_.Name -ceq $Name}).Count -ne 1){
  Add-DeepSeekAmbiguousScope $Controller $Scope;return $false
 }
 if(($Controller.ConfirmedDisconnectedScopes.Count -ge 256 -and -not $Controller.ConfirmedDisconnectedScopes.Contains($Scope)) -or
    ($Controller.RetiredProfileNames.Count -ge 256 -and -not $Controller.RetiredProfileNames.Contains($Name))){$Controller.ScopeHistoryLost=$true;return $false}
 [void]$Controller.ConfirmedDisconnectedScopes.Add($Scope)
 $Controller.ConfirmedDisconnectedNames[$Scope]=$Name
 [void]$Controller.RetiredProfileNames.Add($Name)
 [void]$Controller.UncertainAfterDisconnect.Remove($Name)
 [void]$Controller.Seen.Remove($Name)
 return $true
}

function Update-DeepSeekMonitorController {
 param([Parameter(Mandatory=$true)]$Controller,[DateTimeOffset]$Now=[DateTimeOffset]::UtcNow)
 if($null -ne $Controller.Request){
  try{$reply=Receive-DeepSeekRuntimeRequest $Controller.Request}
  catch{$reply=[PSCustomObject]@{Ok=$false;Error='operation-failed';Action=$Controller.Request.Action;Profile=$Controller.Request.Profile;Result=$null}}
  if($null -ne $reply){
   $completedRequest=$Controller.Request
   $Controller.Request=$null
   if($reply.Action -eq 'list'){
     if($reply.Ok -and @($reply.Result).Count -le 256){
     $valid=$true;$profiles=New-Object 'Collections.Generic.List[object]'
     foreach($item in @($reply.Result)){
      if($null -eq $item -or [string]$item.name -eq '' -or [string]$item.state -notin @('connected','disconnected','partial','error')){$valid=$false;break}
      $scope=if($null -ne $item.PSObject.Properties['scope']){[string]$item.scope}else{''}
      $profileError=if($null -ne $item.PSObject.Properties['error']){[string]$item.error}else{''}
      if($item.state -eq 'connected' -and $scope -cnotmatch '^[a-f0-9]{32}$'){$valid=$false;break}
      $profiles.Add([PSCustomObject]@{Name=[string]$item.name;State=[string]$item.state;Scope=$scope;Error=$profileError})
     }
     if($valid){
      $Controller.Profiles=$profiles.ToArray();$Controller.Scanned=$true;$Controller.LastError=''
      foreach($item in $Controller.Profiles){
        if($item.State -eq 'connected'){
         $prior=if($Controller.Seen.ContainsKey($item.Name)){[string]$Controller.Seen[$item.Name]}else{''}
         if(@($Controller.Profiles | Where-Object {$_.Name -ceq $item.Name}).Count -ne 1 -or
            ($prior -and $prior -cne $item.Scope) -or
            ($Controller.ConfirmedDisconnectedNames.ContainsKey($item.Scope) -and $Controller.ConfirmedDisconnectedNames[$item.Scope] -cne $item.Name) -or
            (Test-DeepSeekScopeConflict $Controller $item.Name $item.Scope)){
          Add-DeepSeekAmbiguousScope $Controller $prior;Add-DeepSeekAmbiguousScope $Controller $item.Scope
         }elseif(-not $Controller.Seen.ContainsKey($item.Name) -and $Controller.Seen.Count -ge 256){
          $Controller.ScopeHistoryLost=$true;Add-DeepSeekAmbiguousScope $Controller $item.Scope
         }else{
          $Controller.Seen[$item.Name]=$item.Scope
          [void]$Controller.ConfirmedDisconnectedScopes.Remove([string]$item.Scope)
          [void]$Controller.ConfirmedDisconnectedNames.Remove([string]$item.Scope)
         }
        }
      }
     }else{$Controller.LastError='invalid-response'}
     }elseif($reply.Ok){$Controller.LastError='invalid-response'}else{$Controller.LastError=[string]$reply.Error}
    $Controller.NextScan=$Now.AddSeconds(15)
   }else{
    if($reply.Ok){
      $expected=if($null -ne $completedRequest.PSObject.Properties['ExpectedScope']){[string]$completedRequest.ExpectedScope}else{''}
      if($reply.Action -eq 'disconnect' -and $expected){
       $result=$reply.Result
       if($null -eq $result -or $null -eq $result.PSObject.Properties['state'] -or $null -eq $result.PSObject.Properties['scope'] -or
          [string]$result.state -cne 'disconnected' -or [string]$result.scope -cne $expected -or
          -not (Confirm-DeepSeekDisconnectedProfile $Controller ([string]$reply.Profile) $expected)){$Controller.ActionError='scope-changed'}
       else{
        $Controller.ActionError=''
        foreach($item in @($Controller.Profiles | Where-Object {$_.Name -ceq [string]$reply.Profile})){$item.State='disconnected';$item.Scope=''}
       }
      }elseif($reply.Action -eq 'disconnect' -and [string]$reply.Result -cne 'disconnected'){$Controller.ActionError='invalid-response'}
      else{$Controller.ActionError=''}
    }else{$Controller.ActionError=[string]$reply.Error}
    $Controller.NextScan=[DateTimeOffset]::MinValue
   }
  }
 }
 if($null -eq $Controller.Request -and $Now -ge $Controller.NextScan){
  try{
   if($null -ne $Controller.FixtureContext){$Controller.Context=$Controller.FixtureContext}
   else{
    if($null -eq $Controller.Discovery){$Controller.Discovery=Start-ProviderDiscovery -Provider 'deepseek' -AppRoot $Controller.AppRoot -FixtureGate $Controller.FixtureDiscoveryGate;return}
    $found=Receive-ProviderDiscovery $Controller.Discovery
    if($null -eq $found){if(($Now-$Controller.Discovery.Started).TotalSeconds -ge 30){$Controller.LastError='operation-failed'};return}
    $Controller.Discovery=$null
    if($found.Failed){throw 'DeepSeek discovery failed.'}
    $Controller.Context=$found.Context
   }
   if($null -eq $Controller.Context){$Controller.LastError='installation-unconfirmed';$Controller.NextScan=$Now.AddSeconds(15);return}
   $Controller.Request=Start-DeepSeekRuntimeRequest -Context $Controller.Context -Action 'list'
  }catch{$Controller.LastError='operation-failed';$Controller.NextScan=$Now.AddSeconds(15)}
 }
}

function Stop-DeepSeekMonitorController {
 param([Parameter(Mandatory=$true)]$Controller)
 Stop-ProviderDiscovery $Controller.Discovery;$Controller.Discovery=$null
 if($null -eq $Controller.Request){return}
 $process=$Controller.Request.Process
 try{if(-not $process.HasExited){$process.Kill()}}catch{}
 try{$process.Dispose()}catch{}
 $Controller.Request=$null
}

function Request-DeepSeekProfileConnection {
 param([Parameter(Mandatory=$true)]$Controller,[Parameter(Mandatory=$true)][string]$Profile,[bool]$Connect)
 if($null -ne $Controller.Request -or $null -eq $Controller.Context){throw 'DeepSeek setup is busy or unavailable.'}
 $matches=@($Controller.Profiles | Where-Object {$_.Name -ceq $Profile})
 if($matches.Count -ne 1){throw 'Select an existing DeepSeek profile.'}
 $Controller.ActionError=''
 $action=if($Connect){'connect'}else{'disconnect'}
 if($action -eq 'disconnect'){
  if($Controller.UncertainAfterDisconnect.Count -ge 256 -and -not $Controller.UncertainAfterDisconnect.Contains($Profile)){$Controller.ScopeHistoryLost=$true}
  else{[void]$Controller.UncertainAfterDisconnect.Add($Profile)}
 }
 $expected=if($action -eq 'disconnect' -and $Controller.Seen.ContainsKey($Profile)){[string]$Controller.Seen[$Profile]}else{''}
 if($expected -cnotmatch '^[a-f0-9]{32}$'){$expected=''}
 $Controller.Request=Start-DeepSeekRuntimeRequest -Context $Controller.Context -Action $action -Profile $Profile -ExpectedScope $expected
}

function Get-DeepSeekMonitorConnectionState {
 param([Parameter(Mandatory=$true)]$Controller)
 if($Controller.LastError){
  $previouslyKnown=$Controller.Seen.Count -gt 0 -or $Controller.UncertainAfterDisconnect.Count -gt 0 -or $Controller.ConfirmedDisconnectedScopes.Count -gt 0 -or
   @($Controller.Profiles | Where-Object {$_.State -in @('connected','partial','error')}).Count -gt 0
  return $(if($previouslyKnown){'error'}else{'disconnected'})
 }
 $connected=@($Controller.Profiles | Where-Object {$_.State -eq 'connected'})
 $uncertain=@(Get-DeepSeekUncertainScopes $Controller)
 $unknownIdentity=$Controller.ScopeHistoryLost -or @($Controller.Profiles | Where-Object {$_.State -in @('partial','error')}).Count -gt 0
 foreach($name in @($Controller.Seen.Keys)){
  $match=@($Controller.Profiles | Where-Object {$_.Name -ceq $name})
  if($match.Count -ne 1 -or $match[0].State -in @('partial','error')){$unknownIdentity=$true}
 }
 if($connected.Count -gt 0){return $(if($uncertain.Count -gt 0 -or $unknownIdentity){'connected-degraded'}else{'connected'})}
 if($uncertain.Count -gt 0 -or $unknownIdentity){return 'partial'}
 return 'disconnected'
}

function Get-DeepSeekAllowedScopes {
 param([Parameter(Mandatory=$true)]$Controller)
 if($Controller.LastError){return @()}
 if($Controller.ScopeHistoryLost){return @()}
 return @($Controller.Profiles | Where-Object {$_.State -eq 'connected' -and $_.Scope -cmatch '^[a-f0-9]{32}$' -and -not $Controller.AmbiguousScopes.Contains([string]$_.Scope)} | ForEach-Object {$_.Scope} | Select-Object -Unique)
}

function Get-DeepSeekUncertainScopes {
 param([Parameter(Mandatory=$true)]$Controller)
 $result=New-Object 'Collections.Generic.List[string]'
 foreach($name in @($Controller.Seen.Keys)){
  $scope=[string]$Controller.Seen[$name]
  if($scope -cnotmatch '^[a-f0-9]{32}$'){continue}
  $match=@($Controller.Profiles | Where-Object {$_.Name -ceq $name})
  if($Controller.LastError -or $Controller.ScopeHistoryLost -or $Controller.UncertainAfterDisconnect.Contains([string]$name) -or $Controller.RetiredProfileNames.Contains([string]$name) -or $Controller.AmbiguousScopes.Contains($scope) -or $match.Count -ne 1 -or
     $match[0].State -in @('partial','error','disconnected') -or ($match[0].State -eq 'connected' -and $match[0].Scope -cne $scope)){$result.Add($scope)}
 }
 foreach($scope in $Controller.AmbiguousScopes){if(-not $result.Contains($scope)){$result.Add($scope)}}
 foreach($scope in @($Controller.ConfirmedDisconnectedNames.Keys)){
  $name=[string]$Controller.ConfirmedDisconnectedNames[$scope]
  $match=@($Controller.Profiles | Where-Object {$_.Name -ceq $name})
  if(($match.Count -ne 1 -or $match[0].State -in @('partial','error') -or
      ($match[0].State -eq 'connected' -and $match[0].Scope -cne $scope)) -and -not $result.Contains([string]$scope)){$result.Add([string]$scope)}
 }
 if($Controller.ScopeHistoryLost){foreach($item in $Controller.Profiles){if($item.State -eq 'connected' -and $item.Scope -cmatch '^[a-f0-9]{32}$' -and -not $result.Contains([string]$item.Scope)){$result.Add([string]$item.Scope)}}}
 return $result.ToArray()
}

function Get-DeepSeekConfirmedDisconnectedScopes {
 param([Parameter(Mandatory=$true)]$Controller)
 if($Controller.LastError -or $Controller.ScopeHistoryLost){return @()}
 $connected=@($Controller.Profiles | Where-Object {$_.State -eq 'connected'} | ForEach-Object {$_.Scope})
 return @($Controller.ConfirmedDisconnectedScopes | Where-Object {
  $scope=[string]$_
  if($Controller.AmbiguousScopes.Contains($scope) -or $connected -ccontains $scope -or -not $Controller.ConfirmedDisconnectedNames.ContainsKey($scope)){return $false}
  $name=[string]$Controller.ConfirmedDisconnectedNames[$scope]
  $match=@($Controller.Profiles | Where-Object {$_.Name -ceq $name})
  return ($match.Count -eq 1 -and $match[0].State -eq 'disconnected')
 })
}
