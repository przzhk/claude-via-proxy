# Windows Task Scheduler dispatches AppX completion events, without a resident service.
function Get-UpdateTaskName {
 'Claude via Proxy - MSIX - '+[Security.Principal.WindowsIdentity]::GetCurrent().User.Value
}
function Register-UpdateEvent {
 $sid=[Security.Principal.WindowsIdentity]::GetCurrent().User.Value
 $name=Get-UpdateTaskName
 $scheduler=New-Object -ComObject Schedule.Service
 $scheduler.Connect()
 $root=$scheduler.GetFolder('\')
 $task=$scheduler.NewTask(0)
 $task.RegistrationInfo.Description='Recheck the Claude Desktop proxy after an MSIX update for this signed-in user.'
 $task.Principal.UserId=$sid
 $task.Principal.LogonType=3
 $task.Principal.RunLevel=0
 $task.Settings.Enabled=$true
 $task.Settings.MultipleInstances=2
 $task.Settings.DisallowStartIfOnBatteries=$false
 $task.Settings.StopIfGoingOnBatteries=$false
 $task.Settings.ExecutionTimeLimit='PT0S'
 $trigger=$task.Triggers.Create(0)
 $trigger.Subscription='<QueryList><Query Id="0" Path="Microsoft-Windows-AppXDeploymentServer/Operational"><Select Path="Microsoft-Windows-AppXDeploymentServer/Operational">*[System[EventID=400] and EventData[Data[@Name="PackageDisplayName"]="Claude"]]</Select></Query></QueryList>'
 $action=$task.Actions.Create(0)
 $action.Path="$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe"
 $action.Arguments='-NoProfile -NonInteractive -WindowStyle Hidden -ExecutionPolicy Bypass -File "'+$dir+'\launch.ps1" -AfterUpdate'
 $null=$root.RegisterTaskDefinition($name,$task,6,$sid,$null,3)
}
function Unregister-UpdateEvent {
 $name=Get-UpdateTaskName
 $task=Get-ScheduledTask -TaskPath '\' -TaskName $name -ErrorAction SilentlyContinue
 if($task -and $task.Actions.Arguments -like '*\ClaudeViaProxy\launch.ps1" -AfterUpdate'){
  Unregister-ScheduledTask -TaskPath '\' -TaskName $name -Confirm:$false
 }
}
