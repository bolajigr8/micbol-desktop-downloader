# Answers the "choose a folder" window that integration_test/choose_folder_test.dart opens. Touches only our own app.
param([Parameter(Mandatory)][string]$Folder, [int]$Seconds = 240)
Add-Type -AssemblyName UIAutomationClient, UIAutomationTypes
Add-Type -Namespace Win -Name Msg -MemberDefinition @'
[DllImport("user32.dll", CharSet=CharSet.Unicode)] public static extern IntPtr SendMessageW(IntPtr h, uint m, IntPtr w, string l);
[DllImport("user32.dll")] public static extern bool PostMessageW(IntPtr h, uint m, IntPtr w, IntPtr l);
'@
$A = [Windows.Automation.AutomationElement]; $all = [Windows.Automation.TreeScope]::Descendants
function Find($from, $prop, $value) { $from.FindFirst($all, (New-Object Windows.Automation.PropertyCondition $prop, $value)) }
$end = (Get-Date).AddSeconds($Seconds)
while ((Get-Date) -lt $end) {
  Start-Sleep -Milliseconds 500
  foreach ($app in Get-Process micbol_downloader -ErrorAction SilentlyContinue | Where-Object Path -like '*\build\*') {
    if ($app.MainWindowHandle -eq 0) { continue }
    $button = Find ($A::FromHandle($app.MainWindowHandle)) $A::NameProperty 'Save here'
    if (-not $button) { continue }
    $dialog = [Windows.Automation.TreeWalker]::ControlViewWalker.GetParent($button)
    $edit = Find $dialog $A::AutomationIdProperty '1152'
    if (-not $edit) { continue }
    [void][Win.Msg]::SendMessageW($edit.Current.NativeWindowHandle, 0x000C, 0, $Folder) # WM_SETTEXT
    Start-Sleep -Milliseconds 300
    [void][Win.Msg]::PostMessageW($button.Current.NativeWindowHandle, 0x00F5, 0, 0) # BM_CLICK
    'answered'; exit 0
  }
}
'the window never came'; exit 1
