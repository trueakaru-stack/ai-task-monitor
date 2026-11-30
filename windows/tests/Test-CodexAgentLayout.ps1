$ErrorActionPreference='Stop'
if([Threading.Thread]::CurrentThread.GetApartmentState() -ne 'STA'){throw 'Run this isolated WPF check with -Sta.'}
Add-Type -AssemblyName PresentationFramework,PresentationCore,WindowsBase
$source=Join-Path $PSScriptRoot '..\app\CodexProgress.ps1'
$tokens=$null;$errors=$null;$ast=[Management.Automation.Language.Parser]::ParseFile($source,[ref]$tokens,[ref]$errors)
if($errors.Count){throw 'The monitor source did not parse.'}
$names=@('Prop','Brush','Text','Get-CursorHintPosition','New-CursorHint','Update-ConditionalHint','Add-ConditionalHint','Localized-TaskActivity','Related-AgentStatus','Related-AgentActivity','Task-VisualActive','Get-LoopWarning','Related-FirstLoopIndex','Add-LoopWarning','Add-RelatedAgentContent')
$definitions=foreach($name in $names){
 $node=$ast.Find({param($item) $item -is [Management.Automation.Language.FunctionDefinitionAst] -and $item.Name -eq $name},$true)
 if($null -eq $node){throw "Missing function: $name"};$node.Extent.Text
}
$checks=@'
function Require([bool]$condition,[string]$message){if(-not $condition){throw $message}}
function Tr([string]$text){return 'Last: '}
$script:palette=@{Activity='#888888';Primary='#111111'};$script:resolvedTheme='light';$script:resolvedLanguage='en';$script:relatedAgentsExpanded=@{parent=$true}
$HintSnapshotFile='';$PreviewActiveTasks=1;$script:diagnosticRuntime=$null;$script:claudeLoopStates=@{}
$agent=[PSCustomObject]@{AgentNickname='A-very-long-agent-name-for-testing-ellipsis';Provider='codex';Status='unknown';Active=$false;Paused=$false;Activity='';AgentLastActivity='A very long historical action that must be shortened and still be accessible in a complete hover hint'}
$task=[PSCustomObject]@{Id='parent';RelatedAgents=@($agent)}
$window=New-Object Windows.Window;$window.WindowStyle='None';$window.Left=-10000;$window.Top=-10000;$window.Width=350;$window.Height=130;$window.ShowActivated=$false;$window.ShowInTaskbar=$false
$surface=New-Object Windows.Controls.StackPanel;$window.Content=$surface
try{
 Add-RelatedAgentContent $surface $task $false
 $window.Show();$window.UpdateLayout()
 $row=$surface.Children[0].Content.Children[0];$name=$row.Children[0];$action=$row.Children[1]
 Update-ConditionalHint $name;Update-ConditionalHint $action
 $namePoint=$name.TranslatePoint([Windows.Point]::new(0,0),$surface);$actionPoint=$action.TranslatePoint([Windows.Point]::new(0,0),$surface)
 Require ([Math]::Abs($namePoint.Y-$actionPoint.Y) -lt 1 -and $actionPoint.X -ge ($namePoint.X+$name.ActualWidth) -and $action.ActualWidth -gt 100) 'The action is not visible on the same line after the name.'
 Require ($name.FontWeight -eq [Windows.FontWeights]::SemiBold -and $name.FontSize -eq 12 -and -not $name.Text.EndsWith(':') -and $action.FontSize -eq 12 -and $action.Margin.Left -eq 3) 'The agent name or its spacing differs from the approved presentation.'
 Require ($name.Foreground.Color -eq (Brush $script:palette.Primary).Color -and $action.Foreground.Color -eq (Brush $script:palette.Activity).Color) 'The agent name and action colors are incorrect.'
 $script:resolvedTheme='dark';$script:palette.Primary='#F1F1F1';$script:palette.Activity='#989898';$surface.Children.Clear();Add-RelatedAgentContent $surface $task $false;$window.UpdateLayout()
 $darkRow=$surface.Children[0].Content.Children[0];$darkName=$darkRow.Children[0];$darkAction=$darkRow.Children[1]
 Require ($darkName.Foreground.Color -eq (Brush $script:palette.Primary).Color -and $darkAction.Foreground.Color -eq (Brush $script:palette.Activity).Color) 'The dark-theme agent name and action colors are incorrect.'
 Require ($name.TextTrimming -eq [Windows.TextTrimming]::CharacterEllipsis -and $action.TextTrimming -eq [Windows.TextTrimming]::CharacterEllipsis) 'Long labels are not trimmed.'
 Require ($name.ToolTip -is [Windows.Controls.ToolTip] -and [string]$name.ToolTip.Content -ceq $name.Text -and $action.ToolTip -is [Windows.Controls.ToolTip] -and [string]$action.ToolTip.Content -ceq $action.Text) 'A truncated name or action lost its full hint.'
 Require ($action.Text.StartsWith('Last: ',[StringComparison]::Ordinal)) 'Historical work was shown as current.'
 Write-Output ('Offscreen WPF agent row: one line; name width '+[Math]::Round($name.ActualWidth,1)+' px; action width '+[Math]::Round($action.ActualWidth,1)+' px; both hover hints available.')
}finally{$window.Close()}
'@
& ([scriptblock]::Create(($definitions -join "`n")+"`n"+$checks))
