function Enter-SyntheticTestProcess([string]$name,[string]$scriptPath,[switch]$sta) {
 if($name -cnotmatch '^[a-z0-9-]{1,40}$'){throw 'Invalid synthetic test name.'}
 $workspace=[IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..\..')).TrimEnd('\')
 $build=[IO.Path]::GetFullPath((Join-Path $workspace 'build'))
 for($item=[IO.DirectoryInfo]::new($build);$null -ne $item;$item=$item.Parent){if($item.Exists -and (($item.Attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0)){throw 'Synthetic fixture parent is redirected.'}}
 if($env:AITM_SYNTHETIC_FIXTURE_ROOT -and $env:AITM_SYNTHETIC_FIXTURE_TOKEN){
  $fixture=[IO.Path]::GetFullPath($env:AITM_SYNTHETIC_FIXTURE_ROOT);$token=$env:AITM_SYNTHETIC_FIXTURE_TOKEN
  $marker=Join-Path $fixture '.synthetic-test-fixture'
  if(-not $fixture.StartsWith(($build+'\synthetic-'+$name+'-'),[StringComparison]::OrdinalIgnoreCase) -or $token -cnotmatch '^[a-f0-9]{32}$' -or -not [IO.File]::Exists($marker)){throw 'Unverified synthetic fixture.'}
  if((([IO.File]::GetAttributes($fixture)) -band [IO.FileAttributes]::ReparsePoint) -ne 0 -or (([IO.File]::GetAttributes($marker)) -band [IO.FileAttributes]::ReparsePoint) -ne 0 -or [IO.File]::ReadAllText($marker) -cne $token){throw 'Synthetic fixture is redirected or unverified.'}
  return $fixture
 }
 $fixture=[IO.Path]::GetFullPath((Join-Path $build ('synthetic-'+$name+'-'+[guid]::NewGuid().ToString('N'))))
 if(-not $fixture.StartsWith($build+'\',[StringComparison]::OrdinalIgnoreCase) -or [IO.Directory]::Exists($fixture)){throw 'Unsafe synthetic fixture.'}
 [void][IO.Directory]::CreateDirectory($fixture)
 $token=[guid]::NewGuid().ToString('N');[IO.File]::WriteAllText((Join-Path $fixture '.synthetic-test-fixture'),$token)
 $env:AITM_SYNTHETIC_FIXTURE_ROOT=$fixture;$env:AITM_SYNTHETIC_FIXTURE_TOKEN=$token
 $env:USERPROFILE=Join-Path $fixture 'profile';$env:LOCALAPPDATA=Join-Path $fixture 'local';$env:APPDATA=Join-Path $fixture 'roaming';$env:TEMP=$fixture;$env:TMP=$fixture;$env:PSModuleAnalysisCachePath=Join-Path $fixture 'module-analysis.cache'
 foreach($folder in @($env:USERPROFILE,$env:LOCALAPPDATA,$env:APPDATA)){[void][IO.Directory]::CreateDirectory($folder)}
 $powershell=Join-Path ([Environment]::GetFolderPath('System')) 'WindowsPowerShell\v1.0\powershell.exe'
 if($sta){& $powershell -NoProfile -NonInteractive -ExecutionPolicy Bypass -Sta -File $scriptPath}else{& $powershell -NoProfile -NonInteractive -ExecutionPolicy Bypass -File $scriptPath}
 exit $LASTEXITCODE
}
