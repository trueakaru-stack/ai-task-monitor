param([string]$SourceRoot,[string]$InstallerPath)
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
if($env:CI -cne 'true' -or $env:GITHUB_ACTIONS -cne 'true' -or $env:RUNNER_ENVIRONMENT -cne 'github-hosted' -or $env:RUNNER_OS -cne 'Windows'){throw 'Disposable Windows runner required.'}
$test=Join-Path $SourceRoot '.github/legacy-uninstall-ci/Test-InstallerAndRemoval.ps1'
$full=Join-Path $SourceRoot '.github/legacy-uninstall-ci/Test-FullInstaller.ps1'
if(-not [IO.File]::Exists($test) -or -not [IO.File]::Exists($full) -or -not [IO.File]::Exists($InstallerPath)){throw 'Test fixture or verified installer is missing.'}
$env:VERIFIED_INSTALLER=[IO.Path]::GetFullPath($InstallerPath)
$source=[IO.File]::ReadAllText($test)
$needle="& (Join-Path `$PSScriptRoot 'Test-FullInstaller.ps1') -Installer `$exe -FixtureRoot `$root -ProcessValues `$values -SystemPowerShell `$ps"
$replacement="& (Join-Path `$PSScriptRoot 'Test-FullInstaller.ps1') -Installer `$env:VERIFIED_INSTALLER -FixtureRoot `$root -ProcessValues `$values -SystemPowerShell `$ps"
if(([regex]::Matches($source,[regex]::Escape($needle))).Count -ne 1){throw 'The exact full-install test call is unavailable.'}
$source=$source.Replace($needle,$replacement)
[IO.File]::WriteAllText($test,$source,[Text.UTF8Encoding]::new($true))
$source=[IO.File]::ReadAllText($full)
$needle="Check (`$monitorWindow.Current.Name -ceq 'AI task monitor') 'The synthetic monitor window did not open.'"
if(([regex]::Matches($source,[regex]::Escape($needle))).Count -ne 1){throw 'The installed window checkpoint is unavailable.'}
$source=$source.Replace($needle,$needle+[Environment]::NewLine+"    Save-DialogScreenshot `$monitorWindow `$monitor 'installed-empty'")
$needle="Check ([IO.File]::ReadAllText(`$oldSentinel) -ceq 'synthetic user data') 'The synthetic existing data was changed.'"
if(([regex]::Matches($source,[regex]::Escape($needle))).Count -ne 1){throw 'The installed preview checkpoint is unavailable.'}
$fixture=@'
    # Run the installed launcher from the exact verified installer. Only this
    # disposable runner and isolated fixture receive the preview arguments.
    $evidence=Join-Path $env:RUNNER_TEMP ('aitm-dialogs-'+$env:GITHUB_SHA)
    foreach($theme in @('light','dark')){
        $snapshot=Join-Path $tmp ('installed-render-'+$theme+'.png')
        $preferences=Join-Path $tmp ('installed-preferences-'+$theme+'.json')
        $diagnostic=Join-Path $tmp ('installed-diagnostic-'+$theme)
        $start=New-IsolatedStart $launcher $values
        $demoArguments=@('-PreviewActiveTasks','2','-PreviewScenario','planned','-PreviewRelatedAgents','-PreviewRelatedAgentsShowcase','-PreviewRelatedAgentsExpanded','-ThemeOverride',$theme,'-LanguageOverride','ru','-PreviewMotion','off','-PreviewMotionDelayMilliseconds','2500','-SnapshotFile',$snapshot,'-PreferencesFile',$preferences,'-DiagnosticDirectory',$diagnostic)
        foreach($arg in $demoArguments){[void]$start.ArgumentList.Add($arg)}
        $begin=[DateTime]::UtcNow
        $demoLauncher=[Diagnostics.Process]::Start($start)
        $demoHost=$null
        try{
            $demoHost=Find-LaunchedMonitor $appScript $begin 60
            $openedHandle=$demoHost.SafeHandle
            Check (-not $openedHandle.IsInvalid -and -not $openedHandle.IsClosed) 'The installed preview process handle is unavailable.'
            $demoWindow=Find-Window $demoHost 90
            Save-DialogScreenshot $demoWindow $demoHost ('installed-window-'+$theme)
            $windowFile=Join-Path $evidence ('installed-window-'+$theme+'.png')
            Check ([IO.File]::Exists($windowFile)) 'The installed application window screenshot is missing.'
            $finished=$demoHost.WaitForExit(30000)
            $exitCode=if($finished){$demoHost.ExitCode}else{-999}
            $hasSnapshot=[IO.File]::Exists($snapshot)
            Write-Output ('Installed preview result: finished='+$finished+'; exit='+$exitCode+'; snapshot='+$hasSnapshot)
            if($hasSnapshot){[IO.File]::Copy($snapshot,(Join-Path $evidence ('installed-render-'+$theme+'.png')),$false)}
            if(-not $finished -or $exitCode -ne 0 -or -not $hasSnapshot){
                if(-not $demoHost.HasExited){$demoHost.Kill();[void]$demoHost.WaitForExit(10000)}
                $debug=New-IsolatedStart $SystemPowerShell $values
                $debug.WindowStyle=[Diagnostics.ProcessWindowStyle]::Hidden
                $debug.RedirectStandardOutput=$true;$debug.RedirectStandardError=$true
                $debugArgs=@($demoArguments.Clone());$index=[Array]::IndexOf($debugArgs,'-SnapshotFile');$debugArgs[$index+1]=Join-Path $tmp ('installed-debug-'+$theme+'.png')
                foreach($arg in @('-NoProfile','-NonInteractive','-ExecutionPolicy','Bypass','-Sta','-File',$appScript)+$debugArgs){[void]$debug.ArgumentList.Add($arg)}
                $debugProcess=[Diagnostics.Process]::Start($debug)
                try{
                    $debugOut=$debugProcess.StandardOutput.ReadToEndAsync();$debugErr=$debugProcess.StandardError.ReadToEndAsync()
                    if($debugProcess.WaitForExit(90000)){Write-Warning ('Installed preview diagnosis: exit='+$debugProcess.ExitCode+'; stdout='+$debugOut.Result+'; stderr='+$debugErr.Result)}
                    else{$debugProcess.Kill();[void]$debugProcess.WaitForExit(10000);Write-Warning 'Installed preview diagnosis timed out.'}
                }finally{$debugProcess.Dispose()}
            }
            Check ($finished -and $exitCode -eq 0 -and $hasSnapshot) 'The installed application preview did not complete.'
            Write-Output ('Installed exact EXE preview captured: '+$theme)
        }finally{
            if($null -ne $demoHost){if(-not $demoHost.HasExited){$demoHost.Kill();[void]$demoHost.WaitForExit(10000)};$demoHost.Dispose()}
            if($null -ne $demoLauncher){if(-not $demoLauncher.HasExited){$demoLauncher.Kill();[void]$demoLauncher.WaitForExit(10000)};$demoLauncher.Dispose()}
        }
    }
'@
$source=$source.Replace($needle,$fixture+[Environment]::NewLine+'    '+$needle)
[IO.File]::WriteAllText($full,$source,[Text.UTF8Encoding]::new($true))
Write-Output 'The disposable test fixture now uses the already verified installer and captures its installed window.'
