param([switch]$Probe,[switch]$CheckOnly)
$ErrorActionPreference='Stop'
$AppDir=$PSScriptRoot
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
 if($Probe -or $CheckOnly){Write-Output $_.Exception.Message}
 else{Alert $_.Exception.Message 'Error'}
 exit 1
}
function Get-ClaudeMsix {
 $package=Get-AppxPackage Claude | Where-Object PackageFamilyName -eq 'Claude_pzs8sxrjxfjjc' | Select-Object -First 1
 if(!$package){throw 'Установите Claude Desktop MSIX.'}
 $manifest=Get-AppxPackageManifest $package.PackageFullName
 $app=@($manifest.Package.Applications.Application | Where-Object Executable -like '*Claude.exe')[0]
 if(!$app){throw 'Не найдено приложение Claude в пакете.'}
 [pscustomobject]@{Aumid=$package.PackageFamilyName+'!'+$app.Id;Root=$package.InstallLocation}
}
function Get-DesktopProcesses {
 Get-Process -Name Claude -ErrorAction SilentlyContinue | Where-Object {$_.Path -like "$DesktopRoot*__pzs8sxrjxfjjc\*claude.exe"}
}
$DesktopRoot=Join-Path (Split-Path (Get-ClaudeMsix).Root) 'Claude_'
$cfg=[IO.File]::ReadAllText((Join-Path $AppDir config.json))|ConvertFrom-Json
Add-Type -Path (Join-Path $AppDir Bridge.cs)


function Assert-Guard {
 $r=Get-NetFirewallRule -PolicyStore ActiveStore -Name CVP2-Guard-Family
 $raw=Get-ItemPropertyValue 'HKLM:\SYSTEM\CurrentControlSet\Services\SharedAccess\Parameters\FirewallPolicy\FirewallRules' 'CVP2-Guard-Family'
 $ranges=($r|Get-NetFirewallAddressFilter).RemoteAddress
 if($raw -notlike '*|PFN=Claude_pzs8sxrjxfjjc|*' -or $r.Enabled -ne 'True' -or $r.Action -ne 'Block' -or $r.Direction -ne 'Outbound' -or $r.Profile -ne 'Any' -or $r.EnforcementStatus -notcontains 'Enforced' -or
 (Compare-Object @('0.0.0.0-127.0.0.0','127.0.0.2-255.255.255.255','::/1','8000::/1') $ranges) -or
 (Get-NetFirewallProfile -PolicyStore ActiveStore | Where-Object Enabled -ne True)){throw 'Проверьте защиту Windows Firewall. Запуск отменён.'}
}
function Test-Relay {
 $code=& "$env:SystemRoot\System32\curl.exe" -q -s -o NUL -w '%{http_code}' --noproxy 'no-bypass.invalid' --proxy "http://127.0.0.1:$port" --max-time 12 -I https://api.anthropic.com/ 2>$null
 return ($LASTEXITCODE -eq 0 -and "$code" -match '^[234]\d\d$' -and $bridge.Tunnels -gt 0)
}
function Start-Protected {
 Assert-Guard
 $pkg=Get-ClaudeMsix
 if(!$pkg -or $pkg.Aumid -notlike 'Claude_pzs8sxrjxfjjc!*'){throw 'Неизвестная версия Claude Desktop'}
 $id=[ViaProxy.Bridge]::Launch($pkg.Aumid,($flags -join ' '))
 Note "Запуск с прокси PID $id"
 Start-Sleep 3; if(!@(Get-DesktopProcesses).Count){throw "Claude завершился сразу после запуска. Проверьте совместимость параметров."}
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
if(!($cfg.ProxyHost -as [ipaddress])){throw "Нужен IP-адрес прокси. Локальное разрешение имени прокси запрещено."}
$passwordForRelay=""
if($cfg.ProxyUser){$secret=ConvertTo-SecureString $cfg.ProxyPass
$cred=New-Object System.Management.Automation.PSCredential($cfg.ProxyUser,$secret); $passwordForRelay=$cred.GetNetworkCredential().Password}
Assert-Guard
if($CheckOnly){'Guard OK';return}
$new=$false
if($Probe){
 $port=0
}
$wake=New-Object Threading.EventWaitHandle($false,[Threading.EventResetMode]::AutoReset,$(if($Probe){"Local\CVP2-Probe-$PID"}else{"Local\CVP2-Wake"}),[ref]$new)
if(!$new){$null=$wake.Set();exit 0}
$bridge=[ViaProxy.Bridge]::new($cfg.ProxyHost,$cfg.ProxyPort,$cfg.ProxyUser,$passwordForRelay,$port,[bool]$cfg.ProxyTls)
$port=$bridge.Port
$passwordForRelay=$null
try {
 $ready=$false
 foreach($pause in 0,2,5){
 Start-Sleep -Seconds $pause
 if(Test-Relay){$ready=$true;break}
 if($bridge.LastStatus -eq 407){throw 'Прокси отклонил логин или пароль (407).'}
 }
 if(!$ready){throw 'Прокси не прошёл проверку TLS. Запуск отменён.'}
 if($Probe){'Proxy TLS OK';return}
 if(!@(Get-DesktopProcesses).Count){Start-Protected}
 $stopIdle=[Threading.EventWaitHandle]::new($false,[Threading.EventResetMode]::AutoReset,'Local\CVP2-StopIdle')
 $signals=[Threading.WaitHandle[]]@($stopIdle,$wake)
 $idle=0;$repairs=@();$ticks=0;$seen=0
 while($true){
 $signal=[Threading.WaitHandle]::WaitAny($signals,2000)
 $manual=$signal -eq 1
 $ticks++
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
 continue
 }
 $repairs=@($repairs|Where-Object {$_ -gt (Get-Date).AddMinutes(-5)})
 if($repairs.Count -ge 2){throw 'Повторные запуски без прокси. Автозапуск приостановлен.'}
 $repairs+=Get-Date
 Note 'Обнаружен перезапуск без параметров прокси'
 $p=Get-Process -Id $m.ProcessId -ErrorAction SilentlyContinue
 if(!$p -or $p.Path -ne $m.ExecutablePath){continue}
 if($p.StartTime -lt (Get-Date).AddSeconds(-30) -and !(Ask 'Для работы через прокси нужно перезапустить Claude. Закрыть окно?')){return}
 $null=$p.CloseMainWindow()
 if(!$p.WaitForExit(5000)){
 Alert 'Выберите Quit в меню Claude у часов. После выхода Claude откроется через прокси.' 'Information'
 if(!$p.WaitForExit(120000)){return}
 }
 Start-Sleep 2
 while(!(Test-Relay)){Start-Sleep 15}
 Start-Protected
 }
} finally {
 $bridge.Dispose()
 if($stopIdle){$stopIdle.Dispose()}
 $wake.Dispose()
}
