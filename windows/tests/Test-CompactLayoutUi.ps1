$ErrorActionPreference = 'Stop'

function Read-PersistentPathState([string]$scope) {
    $key = if ($scope -eq 'User') {
        [Microsoft.Win32.Registry]::CurrentUser.OpenSubKey('Environment', $false)
    } else {
        [Microsoft.Win32.Registry]::LocalMachine.OpenSubKey('SYSTEM\CurrentControlSet\Control\Session Manager\Environment', $false)
    }
    try {
        $value = $key.GetValue('Path', $null, [Microsoft.Win32.RegistryValueOptions]::DoNotExpandEnvironmentNames)
        $kind = if ($null -eq $value) { 'Missing' } else { [string]$key.GetValueKind('Path') }
        return [PSCustomObject]@{ Value = [string]$value; Kind = $kind }
    } finally { if ($null -ne $key) { $key.Dispose() } }
}

$beforeUser = Read-PersistentPathState 'User'
$beforeMachine = Read-PersistentPathState 'Machine'
$temporaryRoot = [IO.Path]::GetFullPath([IO.Path]::GetTempPath()).TrimEnd('\') + '\'
$root = [IO.Path]::GetFullPath((Join-Path $temporaryRoot ('aitm-compact-layout-' + [Guid]::NewGuid().ToString('N'))))
if (-not $root.StartsWith($temporaryRoot, [StringComparison]::OrdinalIgnoreCase) -or [IO.Directory]::Exists($root)) {
    throw 'The compact-layout preview directory is unsafe.'
}
[void][IO.Directory]::CreateDirectory($root)
$app = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..\app\CodexProgress.ps1'))
$powershell = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'

try {
    foreach ($theme in @('light', 'dark')) {
        foreach ($language in @('ru', 'en')) {
            $case = Join-Path $root ($theme + '-' + $language)
            foreach ($name in @('', 'profile', 'appdata', 'localappdata', 'codex', 'frames')) {
                [void][IO.Directory]::CreateDirectory((Join-Path $case $name))
            }
            $snapshot = Join-Path $case 'frames\main.png'
            $arguments = @(
                '-NoProfile', '-STA', '-NonInteractive', '-ExecutionPolicy', 'Bypass', '-File', $app,
                '-PreviewActiveTasks', '1', '-PreviewScenario', 'planned', '-PreviewOffscreen',
                '-PreviewCompactLayoutUiTest', '-CompactMode', '-ThemeOverride', $theme, '-LanguageOverride', $language,
                '-SnapshotFile', $snapshot, '-PreferencesFile', (Join-Path $case 'preferences.json'),
                '-DiagnosticDirectory', (Join-Path $case 'diagnostics')
            )
            foreach ($argument in $arguments) {
                if ($argument.Contains('"') -or $argument.EndsWith('\')) { throw 'Unsupported compact-layout preview argument.' }
            }
            $start = [Diagnostics.ProcessStartInfo]::new()
            $start.FileName = $powershell
            $start.Arguments = ($arguments | ForEach-Object { '"' + $_ + '"' }) -join ' '
            $start.WorkingDirectory = $case
            $start.UseShellExecute = $false
            $start.CreateNoWindow = $true
            $start.WindowStyle = [Diagnostics.ProcessWindowStyle]::Hidden
            $start.RedirectStandardOutput = $true
            $start.RedirectStandardError = $true
            $start.EnvironmentVariables.Clear()
            $variables = @{
                SystemRoot = $env:SystemRoot; windir = $env:SystemRoot
                PATH = ((Join-Path $env:SystemRoot 'System32') + ';' + $env:SystemRoot)
                USERPROFILE = (Join-Path $case 'profile'); APPDATA = (Join-Path $case 'appdata')
                LOCALAPPDATA = (Join-Path $case 'localappdata'); CODEX_HOME = (Join-Path $case 'codex')
                TEMP = $case; TMP = $case; DOTNET_ADD_GLOBAL_TOOLS_TO_PATH = '0'
                DOTNET_GENERATE_ASPNET_CERTIFICATE = '0'; DOTNET_CLI_TELEMETRY_OPTOUT = '1'
            }
            foreach ($name in $variables.Keys) { $start.EnvironmentVariables[$name] = [string]$variables[$name] }
            $process = [Diagnostics.Process]::Start($start)
            try {
                $stdout = $process.StandardOutput.ReadToEndAsync(); $stderr = $process.StandardError.ReadToEndAsync()
                if (-not $process.WaitForExit(90000)) { $process.Kill(); throw 'The compact-layout preview timed out.' }
                if ($process.ExitCode -ne 0) { throw ('The compact-layout preview failed: ' + $stderr.Result + $stdout.Result) }
                if (-not [IO.File]::Exists($snapshot) -or $stdout.Result -notmatch 'Compact layout UI:') {
                    throw 'The compact-layout measurement or screenshot is missing.'
                }
                Write-Output ($theme + '/' + $language + ': ' + $stdout.Result.Trim())
            } finally { $process.Dispose() }
        }
    }
    Write-Output ('Compact layout screenshots: ' + $root)
} finally {
    $afterUser = Read-PersistentPathState 'User'; $afterMachine = Read-PersistentPathState 'Machine'
    if ($beforeUser.Value -cne $afterUser.Value -or $beforeUser.Kind -cne $afterUser.Kind -or
        $beforeMachine.Value -cne $afterMachine.Value -or $beforeMachine.Kind -cne $afterMachine.Kind) {
        throw 'The persistent PATH value or registry type changed.'
    }
}
