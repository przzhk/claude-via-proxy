function Get-Main {
 Get-CimInstance Win32_Process -Filter "Name='claude.exe' AND SessionId=$desktopSession" | Where-Object {
 $_.ExecutablePath -like "$DesktopRoot*__pzs8sxrjxfjjc\*claude.exe" -and $_.CommandLine -and $_.CommandLine -notmatch '(?:^|\s)--type='
 }
}
function Test-Flags($line) {
 $arguments=@($line -split '\s+' | ForEach-Object {$_.Trim('"')})
 $proxy=@($arguments -like '--proxy-server=*')
 $bypass=@($arguments -like '--proxy-bypass-list=*')
 return ($proxy.Count -eq 1 -and $proxy[0] -ceq $flags[0] -and
   $bypass.Count -eq 1 -and $bypass[0] -ceq $flags[1] -and $arguments -ccontains '--disable-quic' -and
   !($arguments -match '^--(no-proxy-server|proxy-auto-detect|proxy-pac-url)(=|$)'))
}
function Stop-DirectTraffic {
  $count=$tcp.Suspended
  $bridge.Dispose()
  Note "External TCP detected. Suspended threads: $count"
  $warning=Msg 'У Claude обнаружено внешнее TCP-соединение. Релей закрыт. Закройте Claude Desktop через диспетчер задач, затем запустите ярлык заново.' 'External Claude TCP connection detected. Relay closed. End Claude Desktop in Task Manager, then reopen the shortcut.'
  if(!$count){$warning+=(Msg ' Не удалось приостановить процессы.' ' Process suspension failed.')}
  Alert $warning 'Error'
  while(@(Get-DesktopProcesses).Count){Start-Sleep -Seconds 1}
}
function Confirm-RunningGuard {
 if(Test-CvpGuard){return}
 $hold=[ViaProxy.DesktopGuard]::new()
 try{
  $paused=$hold.Hold()
  Note "Policy changed. Suspended threads: $paused"
  try{Assert-Guard}catch{
   $bridge.Dispose()
   Alert (Msg 'Не удалось восстановить блокировку. Завершите Claude Desktop в диспетчере задач.' 'Unable to restore the firewall. End Claude Desktop in Task Manager.') 'Error'
   while(@(Get-DesktopProcesses).Count){Start-Sleep -Seconds 1}
   throw
  }
 }finally{$hold.Dispose()}
}
