$ErrorActionPreference='Stop'
. (Join-Path $PSScriptRoot 'Path-State.ps1')
function Require([bool]$condition,[string]$message){if(-not $condition){throw $message}}
$old=[Environment]::GetEnvironmentVariable('AITM_SYNTH_PATH_PROFILE','Process')
try{
 $env:AITM_SYNTH_PATH_PROFILE='synthetic-before'
 $raw='%AITM_SYNTH_PATH_PROFILE%\bin'
 # An in-memory key reproduces the RegistryKey choice between an expanded
 # value and the original expandable value without writing to the registry.
 $key=[PSCustomObject]@{Raw=$raw;Kind='ExpandString';Present=$true}
 $key|Add-Member ScriptMethod GetValueNames {if($this.Present){return @('Path')}else{return @()}}
 $key|Add-Member ScriptMethod GetValue {param($name,$default,$options)
  if($name -cne 'Path'){return $default}
  if($options -eq [Microsoft.Win32.RegistryValueOptions]::DoNotExpandEnvironmentNames){return $this.Raw}
  return [Environment]::ExpandEnvironmentVariables($this.Raw)
 }
 $key|Add-Member ScriptMethod GetValueKind {param($name) return $this.Kind}
 $before=Get-RawPathState $key
 $expandedBefore=[Environment]::ExpandEnvironmentVariables($raw)
 $env:AITM_SYNTH_PATH_PROFILE='synthetic-after'
 $expandedAfter=[Environment]::ExpandEnvironmentVariables($raw)
 $after=Get-RawPathState $key
 Require ($expandedBefore -cne $expandedAfter -and (Test-RawPathStateEqual $before $after)) 'A process-only environment change changed the raw PATH state.'
 $key.Raw=$raw+';other'
 Require (-not (Test-RawPathStateEqual $before (Get-RawPathState $key))) 'A raw PATH change was not detected.'
 $key.Raw=$raw;$key.Kind='String'
 Require (-not (Test-RawPathStateEqual $before (Get-RawPathState $key))) 'A PATH registry type change was not detected.'
 Require (-not (Test-RawPathStateEqual $before (New-RawPathState $false '' $null))) 'A removed PATH was not detected.'
 Require (Test-RawPathStateEqual (New-RawPathState $false '' $null) (New-RawPathState $false '' $null)) 'Two missing PATH values did not match.'
 Require (-not (Test-RawPathStateEqual (New-RawPathState $false '' $null) (New-RawPathState $true 'String' ''))) 'A missing PATH was confused with an empty PATH.'
 $badTypeRejected=$false
 try{[void](New-RawPathState $true 'Binary' ([byte[]]@(1,2)))}catch{$badTypeRejected=$true}
 Require $badTypeRejected 'An unexpected PATH registry type was accepted.'
 $invalidTextRejected=$false
 try{[void](New-RawPathState $true 'String' ([string][char]0xD800))}catch{$invalidTextRejected=$true}
 Require $invalidTextRejected 'An invalid PATH string was silently normalized.'
 $key.Kind='None';$key.Raw=$null
 $nullTypeRejected=$false
 try{[void](Get-RawPathState $key)}catch{$nullTypeRejected=$true}
 Require $nullTypeRejected 'A present PATH with an unsupported null type was treated as missing.'
 $key.Present=$false
 Require (Test-RawPathStateEqual (Get-RawPathState $key) (New-RawPathState $false '' $null)) 'A missing PATH value was not detected.'
 Write-Output 'Raw PATH state: process-only expansion, value, type and removal checks passed.'
}finally{[Environment]::SetEnvironmentVariable('AITM_SYNTH_PATH_PROFILE',$old,'Process')}
