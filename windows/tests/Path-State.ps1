function New-RawPathState([bool]$present,[string]$kind,$value) {
 if(-not $present){return [PSCustomObject]@{Present=$false;Kind='';Digest=''}}
 if($kind -notin @('String','ExpandString') -or $value -isnot [string]){throw 'A persistent PATH has an unexpected registry type.'}
 $algorithm=[Security.Cryptography.SHA256]::Create()
 try{
  $encoding=[Text.UnicodeEncoding]::new($false,$false,$true)
  $digest=[Convert]::ToBase64String($algorithm.ComputeHash($encoding.GetBytes($value)))
 }finally{$algorithm.Dispose()}
 return [PSCustomObject]@{Present=$true;Kind=$kind;Digest=$digest}
}

function Get-RawPathState($key) {
 if($null -eq $key){return New-RawPathState $false '' $null}
 $present=$false
 foreach($name in $key.GetValueNames()){
  if([string]::Equals([string]$name,'Path',[StringComparison]::OrdinalIgnoreCase)){$present=$true;break}
 }
 if(-not $present){return New-RawPathState $false '' $null}
 $kind=[string]$key.GetValueKind('Path')
 $value=$key.GetValue('Path',$null,[Microsoft.Win32.RegistryValueOptions]::DoNotExpandEnvironmentNames)
 return New-RawPathState $true $kind $value
}

function Get-PersistentPathState([ValidateSet('User','Machine')][string]$scope) {
 $key=if($scope -eq 'User'){
  [Microsoft.Win32.Registry]::CurrentUser.OpenSubKey('Environment',$false)
 }else{
  [Microsoft.Win32.Registry]::LocalMachine.OpenSubKey('SYSTEM\CurrentControlSet\Control\Session Manager\Environment',$false)
 }
 try{return Get-RawPathState $key}finally{if($null -ne $key){$key.Dispose()}}
}

function Test-RawPathStateEqual($left,$right) {
 return $left.Present -eq $right.Present -and [string]$left.Kind -ceq [string]$right.Kind -and [string]$left.Digest -ceq [string]$right.Digest
}
