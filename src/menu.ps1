$dir=Join-Path $env:LOCALAPPDATA ClaudeViaProxy
$cfgPath=Join-Path $dir config.json
$family='Claude_pzs8sxrjxfjjc'
$pkg=Get-AppxPackage Claude | Where-Object PackageFamilyName -eq $family | Select-Object -First 1
$links=foreach($folder in 'DesktopDirectory','Programs'){
 Join-Path ([Environment]::GetFolderPath($folder)) 'Claude via Proxy.lnk'
}
$payload=@('launch.ps1','firewall.ps1','config.json','proxy.ico','version.txt')
$old=@('launch.vbs','relay.ps1','Bridge.cs')
$offFile=Join-Path $dir updates.off
$health=@{Result='не проверено';Color='DarkGray'}

Add-Type -AssemblyName System.Security
function Say($msg,$color='Gray'){
 if($env:NO_COLOR){Write-Host "  $msg"}else{Write-Host "  $msg" -ForegroundColor $color}
}
function Bar {Say ('─'*48) DarkGray}
function Section($caption) {
 Write-Host ''
 Say $caption Cyan
 Bar
}
function Title {
 Write-Host ''
 Say '✳  Claude via Proxy                         2.2.0' Cyan
 Bar
}
function Guard-State {
 try{
  $r=Get-NetFirewallRule -Name CVP2-Guard-Family -PolicyStore ActiveStore -ErrorAction Stop
  return ($r.Action -eq 'Block' -and $r.Direction -eq 'Outbound' -and $r.Enabled -eq 'True' -and $r.EnforcementStatus -contains 'Enforced')
 }catch{return $false}
}
function Action-Line($number,$label,$color='Cyan'){
 if($env:NO_COLOR){Say "[$number]  $label";return}
 Write-Host "  [$number]  " -NoNewline -ForegroundColor $color
 Write-Host $label
}
function Show-Menu {
 Title
 $v=Join-Path $dir version.txt
 if((Test-Path "$dir\launch.ps1") -and (Test-Path $cfgPath)){
  $ver=if(Test-Path $v){[IO.File]::ReadAllText($v).Trim()}else{'предыдущая версия'}
  Say "Лаунчер     установлен · $ver" Green
  try{
   $saved=[IO.File]::ReadAllText($cfgPath)|ConvertFrom-Json
   $kind=(Get-ProxyProtocol $saved).ToUpperInvariant()
   $mode=if($saved.ProxyUser){'с авторизацией'}else{'без авторизации'}
   Say "Прокси      $kind · $mode" Cyan
  }catch{Say 'Прокси      проверьте настройки' Yellow}
 }else{Say 'Лаунчер     не установлен' Yellow}
 if(Guard-State){Say 'Блокировка  правило пакета активно' Green}
 else{Say 'Блокировка  не подтверждена' Yellow}
 Say "HTTPS       $($health.Result)" $health.Color
 if(Test-Path $offFile){Say 'Обновления  отключены' Yellow}
 elseif(!(Test-Path $v) -or ($ver -as [version]) -lt [version]'2.2.0'){Say 'Обновления  доступны после установки [1]' DarkGray}
 else{
  Say 'Обновления  автоматически · раз в сутки' Cyan
  $stamp=Join-Path $dir update-check.txt
  if(Test-Path $stamp){
   $when=(Get-Item $stamp).LastWriteTime.ToString('dd.MM HH:mm')
   switch([IO.File]::ReadAllText($stamp)){
    'current'{Say "GitHub      проверено · $when" DarkGray}
    'updated'{Say "GitHub      обновлено · $when" Green}
    'pending'{Say "GitHub      нет результата · $when" DarkGray}
   }
  }
 }
 Bar
 Action-Line 1 'Установить или обновить' Cyan
 Action-Line 2 'Изменить прокси'
 Action-Line 3 'Проверить HTTPS, внешний IP и страну'
 Action-Line 4 'Запустить Claude' Cyan
 Action-Line 5 'Восстановить настройки из копии'
 Action-Line 6 'Удалить Claude via Proxy' Yellow
 Action-Line 7 'Настроить автообновление'
 Bar
 Action-Line 0 'Выход'
}
function Confirm-Change($question){
 return (Read-Host "  $question [д/N]") -match '^(д|да|y|yes)$'
}
function Test-Watcher {
 $handle=$null
 if(![Threading.EventWaitHandle]::TryOpenExisting('Local\CVP2-Wake',[ref]$handle)){return $false}
 $handle.Dispose()
 return $true
}
function Require-Idle {
 param([switch]$ChangingProxy)
 if(Get-Process Claude -ErrorAction SilentlyContinue | Where-Object Path -like '*\WindowsApps\Claude_*\*'){
  throw 'Сначала выберите Quit в меню Claude у часов.'
 }
 if(!(Test-Watcher)){return}
 if(!$ChangingProxy){throw 'Наблюдатель ещё работает. Подождите до трёх минут после выхода из Claude.'}
 $stop=$null
 if(![Threading.EventWaitHandle]::TryOpenExisting('Local\CVP2-StopIdle',[ref]$stop)){
  if(!(Test-Watcher)){return}
  throw 'Наблюдатель запускается или работает старая версия. Для версии 2.0.3 дождитесь её выхода один раз (до трёх минут).'
 }
 try{$null=$stop.Set()}finally{$stop.Dispose()}
 $timer=[Diagnostics.Stopwatch]::StartNew()
 while(Test-Watcher){
  if($timer.ElapsedMilliseconds -gt 3000){throw 'Наблюдатель занят. Проверьте, что Claude закрыт через Quit, и повторите.'}
  Start-Sleep -Milliseconds 50
 }
 Say 'Наблюдатель остановлен. Блокировка остаётся активной.' Green
}
function Save-Previous {
 if(!(Test-Path $cfgPath)){return}
 $b=Join-Path $dir ('Backup-'+(Get-Date -Format yyyyMMdd-HHmmss-fff))
 $null=New-Item -ItemType Directory -Path $b
 $blob=[Security.Cryptography.ProtectedData]::Protect([IO.File]::ReadAllBytes($cfgPath),$null,'CurrentUser')
 [IO.File]::WriteAllBytes("$b\config.dpapi",$blob)
 foreach($name in $payload+$old){
  if($name -ne 'config.json' -and (Test-Path "$dir\$name")){Copy-Item -LiteralPath "$dir\$name" -Destination $b}
 }
 Say "Копия       $(Split-Path $b -Leaf)" DarkGray
}
function Choose-Backup {
 $copies=@(Get-ChildItem -LiteralPath $dir -Directory -ErrorAction SilentlyContinue |
  Where-Object {($_.Name -like 'Backup-*' -or $_.Name -eq 'Original-v1') -and (Test-Path "$($_.FullName)\config.dpapi")} | Sort-Object LastWriteTime -Descending)
 if(!$copies.Count){throw 'Сохранённых настроек нет.'}
 for($i=0;$i -lt $copies.Count;$i++){Say "[$($i+1)]  $($copies[$i].Name)"}
 $num=[int](Read-Host '  Номер копии [0 — назад]')
 if(!$num){return}
 if($num -lt 1 -or $num -gt $copies.Count){throw 'Такого номера нет.'}
 if(!(Confirm-Change 'Вернуть настройки прокси? Перед заменой создадим копию.')){return}
 $path=Join-Path $copies[$num-1].FullName 'config.dpapi'
 $plain=[Security.Cryptography.ProtectedData]::Unprotect([IO.File]::ReadAllBytes($path),$null,'CurrentUser')
 return [Text.Encoding]::UTF8.GetString($plain).TrimStart([char]65279)|ConvertFrom-Json
}
function Write-Links {
 $shell=New-Object -ComObject WScript.Shell
 foreach($path in $links){
  $link=$shell.CreateShortcut($path)
  $link.TargetPath="$PSHOME\powershell.exe"
  $link.Arguments='-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "'+$dir+'\launch.ps1"'
  $link.WorkingDirectory=$dir
  $link.WindowStyle=7
  $link.IconLocation="$dir\proxy.ico,0"
  $link.Description='Claude via Proxy 2.2.0'
  $link.Save()
 }
}
function Setup([switch]$Check,[switch]$Configure,$RestoreConfig){
 if(!$pkg){throw 'Установите Claude Desktop MSIX для текущего пользователя.'}
 if(!(Get-Command New-NetFirewallRule).Parameters.ContainsKey('PackageFamilyName')){throw 'Windows не поддерживает правила для семейства пакета.'}
 if(!$Check){Require-Idle -ChangingProxy:$Configure}
 if($Check -and !(Test-Path $cfgPath)){throw 'Сначала настройте прокси в пункте 1.'}
 $settings=Read-Settings
 if(!$settings){return}
 $stage=Join-Path ([IO.Path]::GetTempPath()) ('CVP-'+[guid]::NewGuid().ToString('N'))
 $null=New-Item -ItemType Directory -Path $stage
 try{
  foreach($name in 'launch.ps1','firewall.ps1'){
   [IO.File]::WriteAllText("$stage\$name",$files[$name],[Text.Encoding]::UTF8)
  }
  [IO.File]::WriteAllText("$stage\config.json",($settings|ConvertTo-Json -Depth 6),[Text.Encoding]::UTF8)
  Section 'Проверка соединения'
  if(!$Check){Set-LauncherFirewall}
  Say 'Проверяем брандмауэр и HTTPS через прокси…'
  $probeArgs=@('-Probe')
  if($Check){$probeArgs+='-Inspect'}
  $result=& "$PSHOME\powershell.exe" -NoProfile -ExecutionPolicy Bypass -File "$stage\launch.ps1" @probeArgs
  if($LASTEXITCODE -or $result -notcontains 'Proxy TLS OK'){
   $health.Result='ошибка проверки'
   $health.Color='Yellow'
   if("$result" -match '^CVP: (.+)$'){throw $Matches[1]}
   throw 'Проверка не пройдена. Проверьте правила, IP, порт и авторизацию. Настройки не заменены.'
  }
  $elapsed=($result -match '^DurationMs=\d+$' | Select-Object -First 1) -replace '^DurationMs=',''
  $health.Result="OK · $elapsed мс · $(Get-Date -Format HH:mm:ss)"
  $health.Color='Green'
  Say "Блокировка активна. HTTPS работает · $elapsed мс" Green
  if($Check){
   Section 'Выход через прокси'
   $ip=($result -match '^ExitIP=' | Select-Object -First 1) -replace '^ExitIP=',''
   $cc=($result -match '^Country=' | Select-Object -First 1) -replace '^Country=',''
   if($ip -and $cc){
    $region=try{[Globalization.RegionInfo]::new($cc).DisplayName}catch{$cc}
    Say "Внешний IP  $ip" Cyan
    Say "Страна      $region ($cc)"
    Say 'Источник    IPinfo · приблизительно' DarkGray
   }else{Say 'IPinfo недоступен. Проверка HTTPS пройдена.' Yellow}
   return
  }
  [IO.File]::WriteAllBytes("$stage\proxy.ico",[Convert]::FromBase64String($icon64))
  [IO.File]::WriteAllText("$stage\version.txt",'2.2.0')
  $null=[IO.Directory]::CreateDirectory($dir)
  if($Configure){Require-Idle -ChangingProxy}
  Section 'Сохранение настроек'
  Save-Previous
  foreach($name in $payload){Copy-Item -LiteralPath "$stage\$name" -Destination $dir -Force}
  Write-Links
  foreach($name in $old){if(Test-Path "$dir\$name"){Remove-Item -LiteralPath "$dir\$name"}}
  Say 'Настройки сохранены.' Green
  Say ''
  Say 'Запуск Claude — пункт [4] или ярлык.' Cyan
  Bar
 }finally{
  foreach($name in $payload+@('relay.log')){
   if(Test-Path "$stage\$name"){Remove-Item -LiteralPath "$stage\$name" -Force}
  }
  [IO.Directory]::Delete($stage)
 }
}
function Remove-Launcher {
 Require-Idle
 Say 'Удалятся лаунчер, ярлыки и правила для всех пользователей.' Yellow
 Say 'Claude сможет подключаться напрямую. Резервные копии останутся.' Yellow
 if((Read-Host '  Введите УДАЛИТЬ для подтверждения') -ne 'УДАЛИТЬ'){return}
 if(Get-NetFirewallRule -Name 'CVP2-Guard-*' -ErrorAction SilentlyContinue){
  $remove='Get-NetFirewallRule -Name "CVP2-Guard-*" | Where-Object DisplayName -like "Claude via Proxy - *" | Remove-NetFirewallRule -ErrorAction Stop'
  $arg=[Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes($remove))
  $job=Start-Process "$PSHOME\powershell.exe" -Verb RunAs -WindowStyle Hidden -Wait -PassThru -ArgumentList "-NoProfile -NonInteractive -EncodedCommand $arg"
  if($job.ExitCode -or (Get-NetFirewallRule -Name 'CVP2-Guard-*' -ErrorAction SilentlyContinue)){throw 'Правила не удалены. Файлы сохранены.'}
 }
 foreach($path in $links){
  if(Test-Path $path){
   $link=(New-Object -ComObject WScript.Shell).CreateShortcut($path)
   if($link.Arguments.Contains($dir)){Remove-Item -LiteralPath $path}
  }
 }
 foreach($name in $payload+$old+@('relay.log','launch.previous.ps1','updates.off','update-check.txt')){
  if(Test-Path "$dir\$name"){Remove-Item -LiteralPath "$dir\$name"}
 }
 $health.Result='не проверено'
 $health.Color='DarkGray'
 Say 'Лаунчер удалён. Claude Desktop сохранён.' Green
}
if($Check){Setup -Check;return}
if($Configure){Setup -Configure;return}
if(!(Test-Path $cfgPath) -and !(Get-ChildItem -LiteralPath $dir -Directory -Filter "Backup-*" -ErrorAction SilentlyContinue)){
 Title
 Say 'Первая установка · HTTP / HTTPS / SOCKS5' Cyan
 Say 'Пароль сохраняется через Windows DPAPI.'
 try{Setup}catch{Say $_.Exception.Message Yellow}
}
while($true){
 Show-Menu
 Write-Host ''
 $choice=Read-Host '  Действие'
 if($null -eq $choice -or $choice -eq '0'){return}
 try{
  switch($choice){
   '1'{Setup}
   '2'{Setup -Configure}
   '3'{Setup -Check}
   '4'{
    if(!(Test-Path $links[0])){throw 'Сначала установите лаунчер через пункт 1.'}
    if(!(Guard-State)){throw 'Правило не подтверждено. Выберите 1.'}
    Start-Process -FilePath $links[0] -WindowStyle Hidden
    Say 'Команда запуска отправлена.' Cyan
   }
   '5'{$backupConfig=Choose-Backup;if($backupConfig){Setup -RestoreConfig $backupConfig}}
   '6'{Remove-Launcher}
   '7'{
    if(!(Test-Path "$dir\launch.ps1")){throw 'Сначала установите лаунчер через пункт 1.'}
    Section 'Автообновление лаунчера'
    Say 'Стабильные версии GitHub · через прокси'
    Say 'Новая версия работает со следующего запуска.'
    if(Test-Path $offFile){
     if(Confirm-Change 'Включить автообновление?'){Remove-Item -LiteralPath $offFile}
    }elseif(Confirm-Change 'Отключить автообновление?'){
     [IO.File]::WriteAllText($offFile,'off')
    }
   }
   default{Say 'Выберите номер от 0 до 7.' Yellow}
  }
 }catch{Say $_.Exception.Message Yellow}
}
