param([string]$InstallerPath='')
$ErrorActionPreference='Stop'
Set-StrictMode -Version 2.0
$app=[IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..\app'))
$build=[IO.File]::ReadAllText((Join-Path $app 'Build-Installer-v2.ps1'))
$extractor=[IO.File]::ReadAllText((Join-Path $app 'CodexProgressInstaller.cs'))
$store=[IO.File]::ReadAllText((Join-Path $PSScriptRoot '..\msix\Build-StorePackage.ps1'))
$inventory=@(([IO.File]::ReadAllText((Join-Path $app 'Uninstall-Inventory.json'))|ConvertFrom-Json))
$names=@('ProviderDiscovery.ps1','ProviderDiscoveryHost.ps1')
foreach($name in $names){
 $source=Join-Path (Join-Path $app 'integrations') $name
 if(-not [IO.File]::Exists($source) -or -not $build.Contains("'integrations\$name'),integrations.$name") -or
    -not $extractor.Contains(('"'+$name+'"')) -or -not $store.Contains("'$name'") -or
    $inventory -cnotcontains ('integrations/'+$name)){throw ('Discovery source is missing from a package or inventory: '+$name)}
}
if($InstallerPath){
 $assembly=[Reflection.Assembly]::ReflectionOnlyLoadFrom([IO.Path]::GetFullPath($InstallerPath))
 $resourceHashes=@{}
 foreach($name in $names){
  $stream=$assembly.GetManifestResourceStream('integrations.'+$name)
  if($null -eq $stream){throw ('Installer resource is missing: '+$name)}
  $sha=[Security.Cryptography.SHA256]::Create()
  try{
   $packaged=([BitConverter]::ToString($sha.ComputeHash($stream))).Replace('-','')
   $file=[IO.File]::OpenRead((Join-Path (Join-Path $app 'integrations') $name))
   try{$expected=([BitConverter]::ToString($sha.ComputeHash($file))).Replace('-','')}finally{$file.Dispose()}
  }finally{$sha.Dispose();$stream.Dispose()}
  if($packaged -cne $expected){throw ('Installer resource differs from source: '+$name)}
  $resourceHashes[$name]=$packaged
 }
 $stream=$assembly.GetManifestResourceStream('Uninstall-CodexProgress.ps1')
 if($null -eq $stream){throw 'The installer has no embedded uninstaller.'}
 $reader=[IO.StreamReader]::new($stream,[Text.UTF8Encoding]::new($false,$true),$true)
 try{$uninstaller=$reader.ReadToEnd()}finally{$reader.Dispose()}
 $matches=[regex]::Matches($uninstaller,'(?m)^\$embeddedManifest = ''([A-Za-z0-9+/=]+)''\r?$')
 if($matches.Count -ne 1){throw 'The embedded uninstaller has no unique inventory.'}
 $manifestText=[Text.UTF8Encoding]::new($false,$true).GetString([Convert]::FromBase64String($matches[0].Groups[1].Value))
 $manifest=$manifestText|ConvertFrom-Json
 foreach($name in $names){
  $relative='integrations/'+$name
  $entries=@($manifest.files.PSObject.Properties|Where-Object {$_.Name -ceq $relative})
  if($entries.Count -ne 1 -or [string]$entries[0].Value -cne $resourceHashes[$name]){throw ('Uninstall inventory differs from the embedded resource: '+$relative)}
 }
 Write-Output 'Discovery packaging: EXE resources, source hashes and embedded uninstall inventory match.'
}else{Write-Output 'Discovery packaging declarations and inventory verified; built payload not checked.'}
