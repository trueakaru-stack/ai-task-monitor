param([string]$InstallerPath='')
$ErrorActionPreference='Stop'
$app=[IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..\app'))
$names=@('CodexProgress.ps1','CodexRecentEventObserver.cs','SnapshotMailbox.cs','SourceSnapshotWorker.ps1','LoopDetection.ps1','DiagnosticCollector.ps1','DiagnosticRuntime.ps1')
$build=[IO.File]::ReadAllText((Join-Path $app 'Build-Installer-v2.ps1'))
$extractor=[IO.File]::ReadAllText((Join-Path $app 'CodexProgressInstaller.cs'))
$store=[IO.File]::ReadAllText((Join-Path $PSScriptRoot '..\msix\Build-StorePackage.ps1'))
$inventory=@(([IO.File]::ReadAllText((Join-Path $app 'Uninstall-Inventory.json'))|ConvertFrom-Json))
foreach($name in $names){
 if(-not [IO.File]::Exists((Join-Path $app $name))){throw ('A monitoring source is missing: '+$name)}
 if(-not $build.Contains("'$name'),$name")){throw ('The installer build is missing resource: '+$name)}
 if(-not $extractor.Contains(('Extract(installGuard, "{0}", Path.Combine(stageDirectory, "{0}"))' -f $name))){throw ('The installer does not extract: '+$name)}
 if(-not $store.Contains("'$name'")){throw ('The Store package is missing: '+$name)}
 if($inventory -cnotcontains $name){throw ('The uninstall inventory is missing: '+$name)}
}
if($InstallerPath){
 $installer=[IO.Path]::GetFullPath($InstallerPath)
 $assembly=[Reflection.Assembly]::ReflectionOnlyLoadFrom($installer)
 $resourceHashes=@{}
 foreach($name in $names){
  if($assembly.GetManifestResourceNames() -cnotcontains $name){throw ('The built installer is missing resource: '+$name)}
  $stream=$assembly.GetManifestResourceStream($name)
  if($null -eq $stream){throw ('The installer resource cannot be opened: '+$name)}
  $sha=[Security.Cryptography.SHA256]::Create()
  try{
   $packaged=[BitConverter]::ToString($sha.ComputeHash($stream))
   $file=[IO.File]::OpenRead((Join-Path $app $name))
   try{$expected=[BitConverter]::ToString($sha.ComputeHash($file))}finally{$file.Dispose()}
  }finally{$sha.Dispose();$stream.Dispose()}
  if($packaged -cne $expected){throw ('The packaged monitoring source differs: '+$name)}
  $resourceHashes[$name]=$packaged.Replace('-','')
 }
 $stream=$assembly.GetManifestResourceStream('Uninstall-CodexProgress.ps1')
 if($null -eq $stream){throw 'The installer has no embedded uninstaller.'}
 $reader=[IO.StreamReader]::new($stream,[Text.UTF8Encoding]::new($false,$true),$true)
 try{$uninstaller=$reader.ReadToEnd()}finally{$reader.Dispose()}
 $matches=[regex]::Matches($uninstaller,'(?m)^\$embeddedManifest = ''([A-Za-z0-9+/=]+)''\r?$')
 if($matches.Count -ne 1){throw 'The embedded uninstaller has no unique inventory.'}
 $manifestText=[Text.UTF8Encoding]::new($false,$true).GetString([Convert]::FromBase64String($matches[0].Groups[1].Value))
 $manifest=$manifestText|ConvertFrom-Json
 if($manifest.version -ne 1 -or $null -eq $manifest.files){throw 'The embedded uninstall inventory is invalid.'}
 foreach($name in $names){
  $entries=@($manifest.files.PSObject.Properties|Where-Object {$_.Name -ceq $name})
  if($entries.Count -ne 1 -or [string]$entries[0].Value -cne $resourceHashes[$name]){throw ('The uninstall digest differs from the packaged resource: '+$name)}
 }
 Write-Output 'Application, background collection and loop diagnostics resources, sources and embedded uninstall digests match.'
}else{Write-Output 'Application, background collection and loop diagnostics are declared in installer, Store and uninstall inventories; built payload not checked.'}
