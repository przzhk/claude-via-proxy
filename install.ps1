# Claude via Proxy 2.0 | Windows PowerShell 5.1 | Claude Desktop MSIX
# Основа: установленная версия https://nickvels.ru/proxy/win-desktop.ps1
# -Check проверяет сборку на ПК с действующей защитой v2 без установки.
# -Configure запрашивает новые параметры. Пароль хранится через Windows DPAPI.
# Правила действуют для пакета во всех профилях и не изолируют системную службу DNS.
[CmdletBinding()]
param([switch]$Check,[switch]$Configure)
$ErrorActionPreference='Stop'
if($PSVersionTable.PSEdition -ne 'Desktop'){throw 'Используйте Windows PowerShell 5.1 (powershell.exe).'}
$dir=Join-Path $env:LOCALAPPDATA ClaudeViaProxy
$pkg=Get-AppxPackage Claude | Where-Object PackageFamilyName -eq 'Claude_pzs8sxrjxfjjc' | Select-Object -First 1
if(!$pkg){throw 'Сначала установите Claude Desktop (MSIX) для текущего пользователя.'}
if(!(Get-Command New-NetFirewallRule).Parameters.ContainsKey('PackageFamilyName')){throw 'Windows не поддерживает правила по имени семейства пакета.'}
$files=@{}

function Get-VerifiedBytes($url,$hash){
 $client=New-Object Net.WebClient
 try{$bytes=$client.DownloadData($url)}finally{$client.Dispose()}
 $sha=[Security.Cryptography.SHA256]::Create()
 try{$actual=[BitConverter]::ToString($sha.ComputeHash($bytes)).Replace('-','')}finally{$sha.Dispose()}
 if($actual -ne $hash){throw "SHA-256 mismatch for $url. Installation stopped."}
 return ,$bytes
}
# Extract only the pinned source text. Never run the upstream installer.
$source=Get-VerifiedBytes 'https://nickvels.ru/proxy/win-desktop.ps1' 'B2E7CE3D4550894BDDBBD6B77F0739C5F68D3EA04688DBB0896E02498BFEC1DD'
$lines=[Text.Encoding]::UTF8.GetString($source) -split '\r?\n'
$relay=[Text.Encoding]::UTF8.GetString([Convert]::FromBase64String($lines[462].Split("'")[1])) -split '\r?\n'
$files['launch.vbs']=($lines[718..723] | ForEach-Object {$_.Trim().TrimEnd(',').Trim("'")}) -join "`r`n"
$launch=$lines[762..1093]

$files['launch.ps1']=@(
@'
param([switch]$Probe,[switch]$CheckOnly)
$env:PSModulePath="$PSHOME\Modules;$env:ProgramFiles\WindowsPowerShell\Modules"
'@
 $launch[0..7]
@'
try { Add-Type -AssemblyName System.Windows.Forms } catch { $CanDialog = $false }; if($Probe -or $CheckOnly){$CanDialog=$false}
'@
 $launch[9..11]
@'
  try { if($m -notmatch "^(Запуск с прокси PID|Параметры прокси подтверждены PID|Обнаружен перезапуск|сбой:)"){return}; if($m.StartsWith("сбой:")){$m="Ошибка запуска"}
'@
 $launch[13..36]
@'
  if($Probe -or $CheckOnly){Write-Output $_.Exception.Message;Write-Output $_.ScriptStackTrace}
  else {Alert $_.Exception.Message}
'@
 $launch[39..186]
@'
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
 return ($LASTEXITCODE -eq 0 -and "$code" -match '^[234]\d\d$' -and [ClaudeRelay]::Tunnels -gt 0)
}
function Start-Protected {
 Assert-Guard
 $pkg=Get-ClaudeMsix
 if(!$pkg -or $pkg.Aumid -notlike 'Claude_pzs8sxrjxfjjc!*'){throw 'Неизвестная версия Claude Desktop'}
 if(!('MsixLauncher' -as [type])){Add-Type -TypeDefinition $MsixSource -Language CSharp}
 try { $id=[MsixLauncher]::Launch($pkg.Aumid,($flags -join ' ')) }
 catch { $id=(Start-Process -FilePath $pkg.Exe -ArgumentList $flags -PassThru).Id }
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
 $testSocket=[Net.Sockets.TcpListener]::new([ipaddress]::Loopback,0)
 $testSocket.Start()
 $port=$testSocket.LocalEndpoint.Port
 $testSocket.Stop()
}
$wake=New-Object Threading.EventWaitHandle($false,[Threading.EventResetMode]::AutoReset,$(if($Probe){"Local\CVP2-Probe-$PID"}else{"Local\CVP2-Wake"}),[ref]$new)
if(!$new){$null=$wake.Set();exit 0}
. (Join-Path $AppDir 'relay.ps1')
if(!(Start-ClaudeRelay $cfg.ProxyHost $cfg.ProxyPort $cfg.ProxyUser $passwordForRelay $port $LogPath)){throw 'Локальный порт занят'}
try {
 $ready=$false
 foreach($pause in 0,2,5){
 Start-Sleep -Seconds $pause
 if(Test-Relay){$ready=$true;break}
 }
 if(!$ready){throw 'Прокси не прошёл проверку TLS. Запуск отменён.'}
 if($Probe){'Proxy TLS OK';return}
 if(!@(Get-DesktopProcesses).Count){Start-Protected}
 $idle=0;$repairs=@();$ticks=0;$seen=0
 while($true){
 $manual=$wake.WaitOne(2000)
 $ticks++
 $apps=@(Get-DesktopProcesses)
 if(!$apps.Count){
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
} finally {Stop-ClaudeRelay;$wake.Dispose()}




'@
) -join "`r`n"
$files['relay.ps1']=@(
 $relay[0..25]
@'
    static IPAddress UpAddress; static string UpHost; static int UpPort; static string Auth; static string LogPath;
'@
 $relay[27..49]
@'
        IPAddress address;
        if (!IPAddress.TryParse(host, out address)) { LastError = "Proxy IP required"; return false; }
        UpAddress = address;
'@
 $relay[50..98]
@'
            try { TrimLog(); File.AppendAllText(LogPath, "[" + DateTime.Now.ToString("yyyy-MM-dd HH:mm:ss") + "] " + (msg.StartsWith("CONNECT ") ? "CONNECT" : "relay event") + "\r\n", LogEnc); }
'@
 $relay[100..158]
@'
        TcpClient up = new TcpClient(UpAddress.AddressFamily);
'@
 $relay[160..162]
@'
            IAsyncResult ar = up.BeginConnect(UpAddress, UpPort, null, null);
'@
 $relay[164..413]
) -join "`r`n"
$files['firewall.ps1']=(@'
$ErrorActionPreference='Stop'
$family='Claude_pzs8sxrjxfjjc'
$app=Get-AppxPackage Claude | Where-Object PackageFamilyName -eq $family
if(!$app){throw 'Claude package missing'}
$remote=@('0.0.0.0-127.0.0.0','127.0.0.2-255.255.255.255','::/1','8000::/1')
function Install-Block($id,$filter) {
 $name="CVP2-Guard-$id"
 if(!(Get-NetFirewallRule -Name $name -ErrorAction SilentlyContinue)){
 New-NetFirewallRule -Name $name -DisplayName "Claude via Proxy - $id" -Direction Outbound -Action Block -Enabled True -Profile Any -Protocol Any -RemoteAddress $remote @filter | Out-Null
 }
}
Install-Block Family @{PackageFamilyName=$family}
foreach($f in (Get-ChildItem -LiteralPath $app.InstallLocation -Recurse -Filter *.exe -File)){
 Install-Block "$($app.Version)-$($f.BaseName)" @{Program=$f.FullName}
}

'@
).Replace('__END_LITERAL__',"'@")
function Set-LauncherFirewall {
 $required = @('CVP2-Guard-Family')
 foreach($exe in Get-ChildItem -LiteralPath $pkg.InstallLocation -Recurse -Filter *.exe -File){
  $required += "CVP2-Guard-$($pkg.Version)-$($exe.BaseName)"
 }
 $active = @(Get-NetFirewallRule -PolicyStore ActiveStore -Name 'CVP2-Guard-*' -ErrorAction SilentlyContinue |
  Where-Object { $_.Enabled -eq 'True' -and $_.Direction -eq 'Outbound' -and $_.Action -eq 'Block' -and $_.EnforcementStatus -contains 'Enforced' } |
  Select-Object -ExpandProperty Name)
 if(!@($required | Where-Object {$_ -notin $active}).Count){
  Write-Host 'Правила уже активны. / Firewall rules already active.'
  return
 }
 $principal = [Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()
 if($principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)){
  & ([scriptblock]::Create($files['firewall.ps1']))
  return
 }
 # Only the built-in firewall code goes to the elevated process. No credentials or temporary scripts.
 Write-Host 'Подтвердите настройку брандмауэра в окне Windows. / Approve the Windows Firewall setup prompt.'
 $code = "try {" + [Environment]::NewLine + $files['firewall.ps1'] + [Environment]::NewLine + '} catch { exit 42 }'
 $encoded = [Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes($code))
 try {
  $child = Start-Process -FilePath "$PSHOME\powershell.exe" -Verb RunAs -WindowStyle Hidden -Wait -PassThru -ErrorAction Stop -ArgumentList "-NoProfile -NonInteractive -EncodedCommand $encoded"
 } catch {
  throw 'Запрос прав отменён или недоступен. Установка остановлена. / Elevation cancelled or unavailable. Setup stopped.'
 }
 if($child.ExitCode -ne 0){throw 'Не удалось настроить брандмауэр. / Firewall setup failed.'}
}


function Read-Settings {
 $path=Join-Path $dir config.json
 if((Test-Path -LiteralPath $path) -and !$Configure){
  $c=[IO.File]::ReadAllText($path)|ConvertFrom-Json
  if($c.ProxyUser){
   if($c.ProxyPass -match '^01000000d08c9ddf'){
    $null=ConvertTo-SecureString $c.ProxyPass
   }else{
    $c.ProxyPass=ConvertFrom-SecureString (ConvertTo-SecureString $c.ProxyPass -AsPlainText -Force)
   }
  }
 }else{
  $ip=Read-Host 'IP-адрес HTTP-прокси'
  $port=[int](Read-Host 'Порт прокси')
  $user=Read-Host 'Логин (Enter для прокси без авторизации)'
  $pass=''
  if($user){$pass=ConvertFrom-SecureString (Read-Host 'Пароль' -AsSecureString)}
  $c=[pscustomobject]@{ProxyHost=$ip;ProxyPort=$port;ProxyUser=$user;ProxyPass=$pass;LocalPort=8899}
 }
 if(!($c.ProxyHost -as [ipaddress]) -or [int]$c.ProxyPort -lt 1 -or [int]$c.ProxyPort -gt 65535){throw 'Нужны IP и порт от 1 до 65535. Повторите с -Configure.'}
 if(!$c.LocalPort){$c|Add-Member -NotePropertyName LocalPort -NotePropertyValue 8899 -Force}
 if([int]$c.LocalPort -lt 1 -or [int]$c.LocalPort -gt 65535){throw 'Неверный локальный порт.'}
 if(!$c.ProxyUser){$c.ProxyPass=''}
 return $c
}
function New-LauncherLink($path){
 $link=(New-Object -ComObject WScript.Shell).CreateShortcut($path)
 $link.TargetPath="$env:SystemRoot\System32\wscript.exe"
 $link.WorkingDirectory=$dir
 $link.Arguments='"'+$dir+'\launch.vbs"'
 $link.IconLocation=(Join-Path $dir 'proxy.ico')+',0'
 $link.Description='Claude via Proxy 2.0'
 $link.Save()
}
$icon=Get-VerifiedBytes 'https://raw.githubusercontent.com/przzhk/claude-via-proxy/v2.0.1/assets/claude-via-proxy.ico' 'AD2E34EA0AA986AF4CFC0F5A85CA984C7C22DAEE6303497699737C0353E093A6'
$config=Read-Settings
$files['config.json']=$config|ConvertTo-Json -Depth 6
$stage=Join-Path ([IO.Path]::GetTempPath()) ('CVP-'+[guid]::NewGuid().ToString('N'))
$null=New-Item -ItemType Directory -Path $stage
try{
 foreach($name in $files.Keys){
  $encoding=if($name -eq 'launch.vbs'){[Text.Encoding]::ASCII}else{[Text.Encoding]::UTF8}
  [IO.File]::WriteAllText((Join-Path $stage $name),$files[$name],$encoding)
  if($name -like '*.ps1'){[void][scriptblock]::Create($files[$name])}
 }
 if(!$Check){Set-LauncherFirewall}
 $result=& "$PSHOME\powershell.exe" -NoProfile -ExecutionPolicy Bypass -File "$stage\launch.ps1" -Probe
 if($LASTEXITCODE -or $result -notcontains 'Proxy TLS OK'){
  $result|Write-Host
  throw 'Проверка не пройдена. Файлы не установлены. Созданные правила остаются активными. Проверьте прокси и брандмауэр.'
 }
 Write-Host 'Защита пакета и HTTPS через прокси проверены.' -ForegroundColor Green
 if($Check){return}
 $null=[IO.Directory]::CreateDirectory($dir)
 $backup=Join-Path $dir ('Backup-'+(Get-Date -Format yyyyMMdd-HHmmss-fff))
 $null=New-Item -ItemType Directory -Path $backup
 Add-Type -AssemblyName System.Security
 foreach($name in $files.Keys){
  $src=Join-Path $dir $name
  if(Test-Path -LiteralPath $src){
   if($name -eq 'config.json'){
    [IO.File]::WriteAllBytes("$backup\config.dpapi",[Security.Cryptography.ProtectedData]::Protect([IO.File]::ReadAllBytes($src),$null,'CurrentUser'))
   }else{Copy-Item -LiteralPath $src -Destination $backup}
  }
 }
 foreach($name in 'relay.ps1','firewall.ps1','config.json','launch.ps1','launch.vbs'){
  Copy-Item -LiteralPath (Join-Path $stage $name) -Destination $dir -Force
 }
 [IO.File]::WriteAllBytes((Join-Path $dir 'proxy.ico'),$icon)
 foreach($folder in 'DesktopDirectory','Programs'){
  $dest=[Environment]::GetFolderPath($folder)
  New-LauncherLink (Join-Path $dest 'Claude via Proxy.lnk')
 }
 Write-Host "Готово. Резервная копия — $backup"
 Write-Host 'Запускайте Claude via Proxy через ярлык. Если открыт старый лаунчер, выйдите из Claude через трей и подождите 3 минуты.'
}finally{
 foreach($name in @($files.Keys)+@('relay.log')){
  $item=Join-Path $stage $name
  if(Test-Path -LiteralPath $item){Remove-Item -LiteralPath $item -Force}
 }
 [IO.Directory]::Delete($stage)
}
