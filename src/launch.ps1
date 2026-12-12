param([switch]$Probe,[switch]$CheckOnly,[switch]$Inspect,[int]$UpdatePort)
$LauncherVersion='__VERSION__'
$ErrorActionPreference='Stop'
$AppDir=$PSScriptRoot
# PROTOCOL_HELPER
# LOCALIZATION
# COUNTRY_GUARD
$env:PSModulePath="$PSHOME\Modules;$env:ProgramFiles\WindowsPowerShell\Modules"
function Note([string]$message){
 try{
  $log=Join-Path $AppDir relay.log
  if((Test-Path $log) -and (Get-Item $log).Length -gt 524288){Clear-Content $log}
  Add-Content $log -Value "[$(Get-Date -Format s)] $message" -Encoding UTF8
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
 if($Probe -or $CheckOnly){Write-Output $_.Exception.Message}
 else{Alert $_.Exception.Message 'Error'}
 exit 1
}
function Get-ClaudeMsix {
 $package=Get-AppxPackage Claude | Where-Object PackageFamilyName -eq 'Claude_pzs8sxrjxfjjc' | Select-Object -First 1
 if(!$package){throw (Msg 'Установите Claude Desktop MSIX.' 'Install Claude Desktop MSIX.')}
 $manifest=Get-AppxPackageManifest $package.PackageFullName
 $app=@($manifest.Package.Applications.Application | Where-Object Executable -like '*Claude.exe')[0]
 if(!$app){throw (Msg 'Не найдено приложение Claude в пакете.' 'Claude executable not found in the package.')}
 [pscustomobject]@{Aumid=$package.PackageFamilyName+'!'+$app.Id;Root=$package.InstallLocation}
}
function Get-DesktopProcesses {
 Get-Process -Name Claude -ErrorAction SilentlyContinue | Where-Object {$_.Path -like "$DesktopRoot*__pzs8sxrjxfjjc\*claude.exe"}
}
# UPDATE_HELPER
if($UpdatePort){
 try{Invoke-LauncherUpdate $UpdatePort}catch{Note 'Update skipped. Current launcher retained.'}
 return
}
if(!$Probe -and !$CheckOnly){
 $script:initialPackage=Get-ClaudeMsix
 $DesktopRoot=Join-Path (Split-Path $script:initialPackage.Root) 'Claude_'
}
$cfg=[IO.File]::ReadAllText((Join-Path $AppDir config.json))|ConvertFrom-Json
Add-Type -TypeDefinition ([Text.Encoding]::UTF8.GetString([Convert]::FromBase64String('BRIDGE_BASE64'))) -Language CSharp


function Assert-Guard {
 $r=Get-NetFirewallRule -PolicyStore ActiveStore -Name CVP2-Guard-Family
 $raw=Get-ItemPropertyValue 'HKLM:\SYSTEM\CurrentControlSet\Services\SharedAccess\Parameters\FirewallPolicy\FirewallRules' 'CVP2-Guard-Family'
 $ranges=($r|Get-NetFirewallAddressFilter).RemoteAddress
 if($raw -notlike '*|PFN=Claude_pzs8sxrjxfjjc|*' -or $r.Enabled -ne 'True' -or $r.Action -ne 'Block' -or $r.Direction -ne 'Outbound' -or $r.Profile -ne 'Any' -or $r.EnforcementStatus -notcontains 'Enforced' -or
 (Compare-Object @('0.0.0.0-127.0.0.0','127.0.0.2-255.255.255.255','::/1','8000::/1') $ranges) -or
 (Get-NetFirewallProfile -PolicyStore ActiveStore | Where-Object Enabled -ne True)){throw (Msg 'Проверьте защиту Windows Firewall. Запуск отменён.' 'Check Windows Firewall. Launch cancelled.')}
}
function Invoke-RelayProbe {
 $before=$bridge.Tunnels
 $bridge.LastStatus=0
 $code=& "$env:SystemRoot\System32\curl.exe" -q -s -o NUL -w '%{http_code}' --noproxy 'no-bypass.invalid' --proxy "http://127.0.0.1:$port" --max-time 12 -I https://api.anthropic.com/ 2>$null
 return [pscustomobject]@{ExitCode=$LASTEXITCODE;Http="$code";Status=$bridge.LastStatus;Fresh=($bridge.Tunnels -gt $before)}
}
function Assert-Relay {
 foreach($pause in 0,2,5){
  if($pause){Start-Sleep -Seconds $pause}
  $clock=[Diagnostics.Stopwatch]::StartNew()
  $probeResult=Invoke-RelayProbe
  $clock.Stop()
  $status=$probeResult.Status
  # HEAD / at api.anthropic.com normally returns 404 without API credentials.
  if($probeResult.Fresh -and $probeResult.ExitCode -eq 0 -and $probeResult.Http -match '^(2\d\d|404|405)$'){
   if($Probe){Write-Output "DurationMs=$($clock.ElapsedMilliseconds)"}
   return
  }
  if($status -eq -10){$why=(Msg 'Некорректный ответ SOCKS5. Проверьте протокол и порт.' 'Invalid SOCKS5 response. Check protocol and port.');break}
  if($status -eq -11){$why=(Msg 'SOCKS5 не принял способ авторизации. Проверьте, нужен ли логин.' 'SOCKS5 rejected the authentication method. Check login requirements.');break}
  if($status -eq -12){$why=(Msg 'SOCKS5 отклонил логин или пароль. Проверьте их в пункте 2.' 'SOCKS5 rejected the username or password. Check option 2.');break}
  if($status -le -101){$why=(Msg "SOCKS5 отказал в подключении к api.anthropic.com (код $(-100-$status))." "SOCKS5 rejected api.anthropic.com (code $(-100-$status)).");break}
  if($status -eq 407){$why=(Msg 'Прокси отклонил логин или пароль (407). Проверьте их в пункте 2.' 'Proxy authentication failed (407). Check option 2.');break}
  if($status -eq -1 -or $probeResult.ExitCode -in 35,51,58,60,77){
   $why=(Msg 'Не удалось установить защищённое соединение TLS. Проверьте сертификат и тип прокси.' 'TLS connection failed. Check certificate and proxy type.');break
  }
  if($status -eq -2 -or $probeResult.ExitCode -eq 28){$why=(Msg 'Истекло время ожидания ответа. Проверьте доступность прокси.' 'Request timed out. Check the proxy.')}
  elseif($status -ge 300){$why=(Msg "Прокси отказал в подключении (HTTP $status). Проверьте доступ к api.anthropic.com." "Proxy refused the connection (HTTP $status). Check access to api.anthropic.com.")}
  elseif($probeResult.ExitCode -eq 0 -and $probeResult.Fresh){
   $why=(Msg "Проверка api.anthropic.com вернула HTTP $($probeResult.Http). Повторите позже." "api.anthropic.com returned HTTP $($probeResult.Http). Try again later.")
   if($probeResult.Http -in '403','429'){break}
  }else{$why=(Msg 'Нет соединения через прокси. Проверьте IP, порт и доступность сервера.' 'Proxy unreachable. Check IP, port and service availability.')}
 }
 Note "Проверка прокси не пройдена. $why"
 if($Probe){throw "CVP: $why"}
 throw ((Msg "Claude не запущен." "Claude did not start.") + [Environment]::NewLine + [Environment]::NewLine + $why)
}
function Start-Protected {
 Assert-Guard
 Assert-Country
 $pkg=if($script:initialPackage){$script:initialPackage}else{Get-ClaudeMsix}
 $script:initialPackage=$null
 if(!$pkg -or $pkg.Aumid -notlike 'Claude_pzs8sxrjxfjjc!*'){throw (Msg 'Неизвестная версия Claude Desktop' 'Unknown Claude Desktop version')}
 Assert-Relay
 if($bridge.Closed -or [datetime]::UtcNow -ge $script:nextLocation){Assert-Country}
 $id=[ViaProxy.Bridge]::Launch($pkg.Aumid,($flags -join ' '))
 Note "Запуск с прокси PID $id"
 # Wait only until the new process is visible, with a bounded startup grace period.
 for($attempt=0;$attempt -lt 12;$attempt++){
  Start-Sleep -Milliseconds 250
  if(@(Get-DesktopProcesses).Count){break}
 }
 if(!@(Get-DesktopProcesses).Count){throw (Msg "Claude завершился сразу после запуска. Проверьте совместимость параметров." "Claude exited immediately. Verify launch options.")}
 try{Start-UpdateCheck $port}catch{Note 'Update check unavailable.'}
}
function Get-Main {
 Get-CimInstance Win32_Process -Filter "Name='claude.exe'" | Where-Object {
 $_.ExecutablePath -like "$DesktopRoot*__pzs8sxrjxfjjc\*claude.exe" -and $_.CommandLine -and $_.CommandLine -notmatch '(?:^|\s)--type='
 }
}
function Test-Flags($line) {
 return ($line.Contains($flags[0]) -and $line.Contains('--disable-quic'))
}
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
$new=$false
if($Probe){
 $port=0
}
$wake=New-Object Threading.EventWaitHandle($false,[Threading.EventResetMode]::AutoReset,$(if($Probe){"Local\CVP2-Probe-$PID"}else{"Local\CVP2-Wake"}),[ref]$new)
if(!$new){$null=$wake.Set();exit 0}
$bridge=[ViaProxy.Bridge]::new($cfg.ProxyHost,$cfg.ProxyPort,$cfg.ProxyUser,$passwordForRelay,$port,(Get-ProxyProtocol $cfg),(!$Probe))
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
 if(!@(Get-DesktopProcesses).Count){Start-Protected}else{Assert-Guard;Assert-Country}
 $stopIdle=[Threading.EventWaitHandle]::new($false,[Threading.EventResetMode]::AutoReset,'Local\CVP2-StopIdle')
 $lockSignal=[Threading.EventWaitHandle]::new($false,[Threading.EventResetMode]::AutoReset,'Local\CVP23-Lock')
 $signals=[Threading.WaitHandle[]]@($stopIdle,$wake,$lockSignal)
 $idle=0;$repairs=@();$ticks=0;$seen=0;$tracked=$null
 while($true){
 $signal=[Threading.WaitHandle]::WaitAny($signals,2000)
 if($signal -eq 2){
  $bridge.Dispose()
  throw (Msg 'Страна не подтверждена. Сеть Claude заблокирована.' 'Country not verified. Claude network locked.')
 }
 $manual=$signal -eq 1
 if($bridge.Closed -or [datetime]::UtcNow -ge $script:nextLocation){Assert-Country}
 $ticks++
 # Keep the verified process handle until exit. Audit all processes once per minute.
 if($tracked -and !$tracked.HasExited -and $ticks%30 -ne 0){continue}
 if($tracked){$tracked.Dispose();$tracked=$null}
 $apps=@(Get-DesktopProcesses)
 if(!$apps.Count){
 if($signal -eq 0){break}
 $idle++
 if($manual){Start-Protected;$idle=0}
 elseif($idle -ge 90){break}
 continue
 }
 $idle=0
 if($ticks%30 -eq 0){Assert-Guard}
 $main=@(Get-Main)
 if(!$main.Count){continue}
 $m=$main[0]
 if(Test-Flags $m.CommandLine){
 if($seen -ne $m.ProcessId){Note "Параметры прокси подтверждены PID $($m.ProcessId)";$seen=$m.ProcessId}
 $tracked=$apps | Where-Object Id -eq $seen | Select-Object -First 1
 continue
 }
 $repairs=@($repairs|Where-Object {$_ -gt (Get-Date).AddMinutes(-5)})
 if($repairs.Count -ge 2){throw (Msg 'Повторные запуски без прокси. Автозапуск приостановлен.' 'Repeated launches without proxy. Automatic restart paused.')}
 $repairs+=Get-Date
 Note 'Обнаружен перезапуск без параметров прокси'
 $p=Get-Process -Id $m.ProcessId -ErrorAction SilentlyContinue
 if(!$p -or $p.Path -ne $m.ExecutablePath){continue}
 if($p.StartTime -lt (Get-Date).AddSeconds(-30) -and !(Ask (Msg 'Для работы через прокси нужно перезапустить Claude. Закрыть окно?' 'Claude needs to restart with proxy settings. Close its window?'))){return}
 $null=$p.CloseMainWindow()
 if(!$p.WaitForExit(5000)){
 Alert (Msg 'Выберите Quit в меню Claude у часов. После выхода Claude откроется через прокси.' 'Select Quit in the Claude tray menu. Claude will reopen through the proxy.') 'Information'
 if(!$p.WaitForExit(120000)){return}
 }
 Start-Sleep 2
 Start-Protected
 }
} finally {
 $bridge.Dispose()
 if($tracked){$tracked.Dispose()}
 if($stopIdle){$stopIdle.Dispose()}
 if($lockSignal){$lockSignal.Dispose()}
 $wake.Dispose()
}
