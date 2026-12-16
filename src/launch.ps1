param([switch]$Probe,[switch]$CheckOnly,[switch]$Inspect,[int]$UpdatePort,[switch]$AfterUpdate,[switch]$RuntimeTest)
$LauncherVersion='__VERSION__'
$ErrorActionPreference='Stop'
$AppDir=$PSScriptRoot
$nativePayload='BRIDGE_BASE64'
# PROTOCOL_HELPER
# LOCALIZATION
# COUNTRY_GUARD
$env:PSModulePath="$PSHOME\Modules;$env:ProgramFiles\WindowsPowerShell\Modules"
function Note([string]$message){
 try{
  $log=Join-Path $AppDir relay.log
  if((Test-Path $log) -and (Get-Item $log).Length -gt 524288){Clear-Content $log}
  # Never persist raw URLs, arguments, credentials, location or exception text.
  $event= switch -Regex ($message){
   '^code-admitted$' {'code-admitted';break}
   '^client-denied$' {'client-denied';break}
   'MSIX deployment' {'package-update';break}
   'Unexpected restart|перезапуск' {'restart';break}
   'Firewall restored' {'firewall-restored';break}
   'verification failed|Policy changed' {'firewall-check';break}
   'country policy' {'country-lock';break}
   'External TCP' {'network-lock';break}
   'Launcher updated' {'updated';break}
   'Update skipped|Update check' {'update-check';break}
   'подтверждены' {'flags-verified';break}
   'Запуск с прокси' {'start';break}
   default {'check'}
  }
  $row=[ordered]@{utc=[datetime]::UtcNow.ToString('s');version=$LauncherVersion;event=$event}
  Add-Content $log -Value ($row|ConvertTo-Json -Compress) -Encoding UTF8
 }catch{}
}
function Alert($message,$icon='Warning'){
 Add-Type -AssemblyName System.Windows.Forms
 [void][Windows.Forms.MessageBox]::Show($message,'Claude via Proxy','OK',$icon)
}
function Ask($message){
 Add-Type -AssemblyName System.Windows.Forms
 return [Windows.Forms.MessageBox]::Show($message,'Claude via Proxy','YesNo','Question') -eq 'Yes'
}
trap{
 if($UpdatePort){exit 1}
 if($Probe -or $CheckOnly -or $RuntimeTest){Write-Output $_.Exception.Message}
 else{Alert $_.Exception.Message 'Error'}
 exit 1
}
# PACKAGE_HELPER
# TRANSACTION_HELPER
# UPDATE_TASK
# UPDATE_HELPER
if($RuntimeTest){
 Add-Type -TypeDefinition ([Text.Encoding]::UTF8.GetString([Convert]::FromBase64String($nativePayload))) -Language CSharp
 $monitor=[ViaProxy.TcpMonitor]::new()
 try{if($monitor.DirectConnection()){throw 'Direct connection'}}finally{$monitor.Dispose()}
 'Runtime OK'
 return
}
if($UpdatePort){
 $relaySecret=$env:CVP_SESSION
 $env:CVP_SESSION=$null
 try{Invoke-LauncherUpdate $UpdatePort}catch{Note 'Update skipped. Current launcher retained.'}
 return
}
if($AfterUpdate){
 # Never turn an installation or a manual quit into an unsolicited launch.
 $eventHandle=$null
 if([Threading.EventWaitHandle]::TryOpenExisting('Local\CVP-DesktopUpdated',[ref]$eventHandle)){
  try{$null=$eventHandle.Set()}finally{$eventHandle.Dispose()}
  return
 }
 if(!(Test-Path "$AppDir\config.json")){return}
}
if(!$Probe -and !$CheckOnly){
 $script:initialPackage=Get-ClaudeMsix
 $DesktopRoot=Join-Path (Split-Path $script:initialPackage.Root) 'Claude_'
 if($AfterUpdate){
  $until=[datetime]::UtcNow.AddSeconds(90)
  while(!@(Get-DesktopProcesses).Count){
   if([datetime]::UtcNow -gt $until){return}
   Start-Sleep -Milliseconds 750
  }
 }
}
$cfg=[IO.File]::ReadAllText((Join-Path $AppDir config.json))|ConvertFrom-Json
Add-Type -TypeDefinition ([Text.Encoding]::UTF8.GetString([Convert]::FromBase64String($nativePayload))) -Language CSharp


# FIREWALL_GUARD
# ACTIVATION_HELPER
# CONTAINMENT_HELPER
$port=[int]$cfg.LocalPort
if(!$port){$port=8899}
$flags=@("--proxy-server=http://127.0.0.1:$port",'--proxy-bypass-list=<-loopback>','--disable-quic')
$env:HTTP_PROXY=$env:HTTPS_PROXY="http://127.0.0.1:$port"
$env:NO_PROXY=''
if(!($cfg.ProxyHost -as [ipaddress])){throw (Msg "Нужен IP-адрес прокси. Локальное разрешение имени прокси запрещено." "Numeric proxy IP required. Local proxy name lookup is disabled.")}
$passwordForRelay=""
if($cfg.ProxyUser){$secret=ConvertTo-SecureString $cfg.ProxyPass
$cred=New-Object System.Management.Automation.PSCredential($cfg.ProxyUser,$secret); $passwordForRelay=$cred.GetNetworkCredential().Password}
if($CheckOnly){Assert-Guard;'Guard OK';return}
if(!$Probe -and !$AfterUpdate){
 # Older updaters only replaced launch.ps1. Reconcile the per-user task on first launch.
 $dir=$AppDir
 $taskStamp=Join-Path $AppDir 'task-version.txt'
 if(!(Test-Path $taskStamp) -or [IO.File]::ReadAllText($taskStamp) -ne $LauncherVersion){
  try{Register-UpdateEvent;[IO.File]::WriteAllText($taskStamp,$LauncherVersion)}
  catch{Note 'Update check unavailable.'}
 }
}
$new=$false
if($Probe){
 $port=0
}
$wake=New-Object Threading.EventWaitHandle($false,[Threading.EventResetMode]::AutoReset,$(if($Probe){"Local\CVP2-Probe-$PID"}else{"Local\CVP2-Wake"}),[ref]$new)
if(!$new){if(!$AfterUpdate){$null=$wake.Set()};$wake.Dispose();return}
$tcp=[ViaProxy.TcpMonitor]::new()
$relaySecret=[guid]::NewGuid().ToString('N')
$bridge=$tcp.CreateRelay($cfg.ProxyHost,$cfg.ProxyPort,$cfg.ProxyUser,$passwordForRelay,$port,(Get-ProxyProtocol $cfg),(!$Probe),$relaySecret)
$port=$bridge.Port
$passwordForRelay=$null
try {
 if($Probe){
  Assert-Guard
  if($Inspect){Inspect-Location}
  Assert-Relay
  'Proxy TLS OK'
  return
 }
 $updated=[Threading.EventWaitHandle]::new($false,[Threading.EventResetMode]::AutoReset,'Local\CVP-DesktopUpdated')
 $tcp.Start($bridge)
# WATCH_LOOP
} finally {
 if($tcp){$tcp.Dispose()}
 $bridge.Dispose()
 foreach($item in @($codeWatcher,$exitSignal,$tracked,$localRules,$policyRules,$stopIdle,$lockSignal,$updated,$wake)){
  if($item){$item.Dispose()}
 }
}
