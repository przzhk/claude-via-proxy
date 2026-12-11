$dir=Join-Path $env:LOCALAPPDATA ClaudeViaProxy
$uiLanguage=Read-Language $dir
$pinFile=Join-Path $dir country.txt
$cfgPath=Join-Path $dir config.json
$family='Claude_pzs8sxrjxfjjc'
$pkg=Get-AppxPackage Claude | Where-Object PackageFamilyName -eq $family | Select-Object -First 1
$links=foreach($folder in 'DesktopDirectory','Programs'){
 Join-Path ([Environment]::GetFolderPath($folder)) 'Claude via Proxy.lnk'
}
$payload=@('launch.ps1','firewall.ps1','config.json','proxy.ico','version.txt')
$old=@('launch.vbs','relay.ps1','Bridge.cs')
$offFile=Join-Path $dir updates.off
$health=@{Result=(Msg 'не проверено' 'not tested');Color='DarkGray'}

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
 Say '✳  Claude via Proxy                         2.3.0' Cyan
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
  $ver=if(Test-Path $v){[IO.File]::ReadAllText($v).Trim()}else{(Msg 'предыдущая версия' 'earlier version')}
  Say (Msg "Лаунчер     установлен · $ver" "Launcher    installed · $ver") Green
  try{
   $saved=[IO.File]::ReadAllText($cfgPath)|ConvertFrom-Json
   $kind=(Get-ProxyProtocol $saved).ToUpperInvariant()
   $mode=if($saved.ProxyUser){(Msg 'с авторизацией' 'authenticated')}else{(Msg 'без авторизации' 'no authentication')}
   Say (Msg "Прокси      $kind · $mode" "Proxy       $kind · $mode") Cyan
  }catch{Say (Msg 'Прокси      проверьте настройки' 'Proxy       check settings') Yellow}
 }else{Say (Msg 'Лаунчер     не установлен' 'Launcher    not installed') Yellow}
 if(Guard-State){Say (Msg 'Блокировка  правило пакета активно' 'Firewall    package rule active') Green}
 else{Say (Msg 'Блокировка  не подтверждена' 'Firewall    unverified') Yellow}
 Say "HTTPS       $($health.Result)" $health.Color
 if(Test-Path $pinFile){
  $pin=[IO.File]::ReadAllText($pinFile).Trim()
  Say (Msg "Страна      $pin · контроль каждые 30 с" "Country     $pin · check every 30 s") Cyan
 }else{Say (Msg 'Страна      не закреплена' 'Country     not pinned') Yellow}
 if(Test-Path $offFile){Say (Msg 'Обновления  отключены' 'Updates     disabled') Yellow}
 elseif(!(Test-Path $v) -or ($ver -as [version]) -lt [version]'2.3.0'){Say (Msg 'Обновления  доступны после установки [1]' 'Updates     available after setup [1]') DarkGray}
 else{
  Say (Msg 'Обновления  автоматически · раз в сутки' 'Updates     automatic · once daily') Cyan
  $stamp=Join-Path $dir update-check.txt
  if(Test-Path $stamp){
   $when=(Get-Item $stamp).LastWriteTime.ToString('dd.MM HH:mm')
   switch([IO.File]::ReadAllText($stamp)){
    'current'{Say (Msg "GitHub      проверено · $when" "GitHub      checked · $when") DarkGray}
    'updated'{Say (Msg "GitHub      обновлено · $when" "GitHub      updated · $when") Green}
    'pending'{Say (Msg "GitHub      нет результата · $when" "GitHub      no result · $when") DarkGray}
   }
  }
 }
 Bar
 Action-Line 1 (Msg 'Установить или обновить' 'Install or upgrade') Cyan
 Action-Line 2 (Msg 'Изменить прокси' 'Change proxy')
 Action-Line 3 (Msg 'Проверить HTTPS, внешний IP и страну' 'Check HTTPS, exit IP and country')
 Action-Line 4 (Msg 'Запустить Claude' 'Launch Claude') Cyan
 Action-Line 5 (Msg 'Восстановить настройки из копии' 'Restore settings from backup')
 Action-Line 6 (Msg 'Удалить Claude via Proxy' 'Remove Claude via Proxy') Yellow
 Action-Line 7 (Msg 'Настроить автообновление' 'Configure auto-update')
 Action-Line 8 'Язык / Language    RU · EN'
 Action-Line 9 (Msg 'Подтвердить страну прокси' 'Approve proxy country')
 Bar
 Action-Line 0 (Msg 'Выход' 'Exit')
}
function Confirm-Change($question){
 return (Read-Host (Msg "  $question [д/N]" "  $question [y/N]")) -match '^(д|да|y|yes)$'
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
  throw (Msg 'Сначала выберите Quit в меню Claude у часов.' 'Select Quit in the Claude tray menu first.')
 }
 if(!(Test-Watcher)){return}
 if(!$ChangingProxy){throw (Msg 'Наблюдатель ещё работает. Подождите до трёх минут после выхода из Claude.' 'The watcher is active. Wait up to three minutes after quitting Claude.')}
 $stop=$null
 if(![Threading.EventWaitHandle]::TryOpenExisting('Local\CVP2-StopIdle',[ref]$stop)){
  if(!(Test-Watcher)){return}
  throw (Msg 'Наблюдатель запускается или работает старая версия. Для версии 2.0.3 дождитесь её выхода один раз (до трёх минут).' 'Watcher starting or outdated. Allow up to three minutes for version 2.0.3 to exit.')
 }
 try{$null=$stop.Set()}finally{$stop.Dispose()}
 $timer=[Diagnostics.Stopwatch]::StartNew()
 while(Test-Watcher){
  if($timer.ElapsedMilliseconds -gt 3000){throw (Msg 'Наблюдатель занят. Проверьте, что Claude закрыт через Quit, и повторите.' 'Watcher busy. Quit Claude from the tray and retry.')}
  Start-Sleep -Milliseconds 50
 }
 Say (Msg 'Наблюдатель остановлен. Блокировка остаётся активной.' 'Watcher stopped. Firewall protection is still active.') Green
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
 Say (Msg "Копия       $(Split-Path $b -Leaf)" "Backup      $(Split-Path $b -Leaf)") DarkGray
}
function Choose-Backup {
 $copies=@(Get-ChildItem -LiteralPath $dir -Directory -ErrorAction SilentlyContinue |
  Where-Object {($_.Name -like 'Backup-*' -or $_.Name -eq 'Original-v1') -and (Test-Path "$($_.FullName)\config.dpapi")} | Sort-Object LastWriteTime -Descending)
 if(!$copies.Count){throw (Msg 'Сохранённых настроек нет.' 'No settings backups found.')}
 for($i=0;$i -lt $copies.Count;$i++){Say "[$($i+1)]  $($copies[$i].Name)"}
 $num=[int](Read-Host (Msg '  Номер копии [0 — назад]' '  Backup number [0 to go back]'))
 if(!$num){return}
 if($num -lt 1 -or $num -gt $copies.Count){throw (Msg 'Такого номера нет.' 'Invalid selection.')}
 if(!(Confirm-Change (Msg 'Вернуть настройки прокси? Перед заменой создадим копию.' 'Restore proxy settings after making a backup?'))){return}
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
  $link.Description='Claude via Proxy 2.3.0'
  $link.Save()
 }
}
function Setup([switch]$Check,[switch]$Configure,$RestoreConfig,[switch]$Approve){
 if(!$pkg){throw (Msg 'Установите Claude Desktop MSIX для текущего пользователя.' 'Install Claude Desktop MSIX for this user.')}
 if(!(Get-Command New-NetFirewallRule).Parameters.ContainsKey('PackageFamilyName')){throw (Msg 'Windows не поддерживает правила для семейства пакета.' 'Windows does not support package family rules.')}
 if(!$Check -or $Approve){Require-Idle -ChangingProxy:($Configure -or $Approve)}
 if($Check -and !(Test-Path $cfgPath)){throw (Msg 'Сначала настройте прокси в пункте 1.' 'Configure a proxy with option 1 first.')}
 $settings=Read-Settings
 if(!$settings){return}
 $stage=Join-Path ([IO.Path]::GetTempPath()) ('CVP-'+[guid]::NewGuid().ToString('N'))
 $null=New-Item -ItemType Directory -Path $stage
 try{
  foreach($name in 'launch.ps1','firewall.ps1'){
   [IO.File]::WriteAllText("$stage\$name",$files[$name],[Text.Encoding]::UTF8)
  }
  [IO.File]::WriteAllText("$stage\config.json",($settings|ConvertTo-Json -Depth 6),[Text.Encoding]::UTF8)
  Section (Msg 'Проверка соединения' 'Connection check')
  if(!$Check){Set-LauncherFirewall}
  Say (Msg 'Проверяем брандмауэр и HTTPS через прокси…' 'Checking firewall and HTTPS through the proxy…')
  [IO.File]::WriteAllText("$stage\language.txt",$uiLanguage)
  if($Check -and (Test-Path $pinFile)){Copy-Item -LiteralPath $pinFile -Destination $stage}
  $probeArgs=@('-Probe','-Inspect')
  $result=& "$PSHOME\powershell.exe" -NoProfile -ExecutionPolicy Bypass -File "$stage\launch.ps1" @probeArgs
  if($LASTEXITCODE -or $result -notcontains 'Proxy TLS OK'){
   $health.Result=(Msg 'ошибка проверки' 'check failed')
   $health.Color='Yellow'
   if("$result" -match '^CVP: (.+)$'){throw $Matches[1]}
   throw (Msg 'Проверка не пройдена. Проверьте правила, IP, порт и авторизацию. Настройки не заменены.' 'Check failed. Verify rules, IP, port and login. Settings unchanged.')
  }
  $elapsed=($result -match '^DurationMs=\d+$' | Select-Object -First 1) -replace '^DurationMs=',''
  $quality,$color=Get-Quality $elapsed
  $unit=Msg 'мс' 'ms'
  $health.Result="$quality · $elapsed $unit · $(Get-Date -Format HH:mm:ss)"
  $health.Color=$color
  Say "HTTPS       $($health.Result)" $color
  $cc=($result -match '^Country=[A-Z]{2}$' | Select-Object -First 1) -replace '^Country=',''
  $pinned=if(Test-Path $pinFile){[IO.File]::ReadAllText($pinFile).Trim()}
  if(!$cc){throw (Msg 'Страна неизвестна. Запуск заблокирован.' 'Unknown country. Launch blocked.')}
  $mismatch=$pinned -and $pinned -cne $cc
  if($mismatch){
   Say (Msg "Страна изменилась: $pinned → $cc" "Country changed: $pinned → $cc") Yellow
  }
  if($Approve -or (!$Check -and $mismatch)){
   if((Read-Host (Msg "Для смены страны введите $cc" "Type $cc to approve this country")) -ne $cc){return}
   Require-Idle -ChangingProxy
   if($Approve){[IO.File]::WriteAllText($pinFile,$cc);return}
  }
  if($Check){
   Section (Msg 'Выход через прокси' 'Proxy exit')
   $ip=($result -match '^ExitIP=' | Select-Object -First 1) -replace '^ExitIP=',''
   if($ip -and $cc){
    $region=try{if($uiLanguage -eq 'en'){[Globalization.RegionInfo]::new($cc).EnglishName}else{[Globalization.RegionInfo]::new($cc).DisplayName}}catch{$cc}
    Say (Msg "Внешний IP  $ip" "Exit IP     $ip") Cyan
    Say (Msg "Страна      $region ($cc)" "Country     $region ($cc)")
    Say (Msg 'Источник    Cloudflare · приблизительно' 'Source      Cloudflare · approximate') DarkGray
   }
   return
  }
  [IO.File]::WriteAllBytes("$stage\proxy.ico",[Convert]::FromBase64String($icon64))
  [IO.File]::WriteAllText("$stage\version.txt",'2.3.0')
  $null=[IO.Directory]::CreateDirectory($dir)
  if($Configure){Require-Idle -ChangingProxy}
  Section (Msg 'Сохранение настроек' 'Saving settings')
  Save-Previous
  foreach($name in $payload){Copy-Item -LiteralPath "$stage\$name" -Destination $dir -Force}
  [IO.File]::WriteAllText($pinFile,$cc)
  Say (Msg "Страна закреплена · $cc" "Country pinned · $cc") Green
  Write-Links
  foreach($name in $old){if(Test-Path "$dir\$name"){Remove-Item -LiteralPath "$dir\$name"}}
  Say (Msg 'Настройки сохранены.' 'Settings saved.') Green
  Say ''
  Say (Msg 'Запуск Claude — пункт [4] или ярлык.' 'Launch Claude via [4] or the shortcut.') Cyan
  Bar
 }finally{
  foreach($name in $payload+@('relay.log','language.txt','country.txt')){
   if(Test-Path "$stage\$name"){Remove-Item -LiteralPath "$stage\$name" -Force}
  }
  [IO.Directory]::Delete($stage)
 }
}
function Remove-Launcher {
 Require-Idle
 Say (Msg 'Удалятся лаунчер, ярлыки и правила для всех пользователей.' 'Removes launcher, shortcuts and rules for all users.') Yellow
 Say (Msg 'Claude сможет подключаться напрямую. Резервные копии останутся.' 'Claude can connect directly again. Backups remain.') Yellow
 if((Read-Host (Msg '  Введите УДАЛИТЬ для подтверждения' '  Type REMOVE to confirm')) -ne (Msg 'УДАЛИТЬ' 'REMOVE')){return}
 if(Get-NetFirewallRule -Name 'CVP2-Guard-*' -ErrorAction SilentlyContinue){
  $remove='Get-NetFirewallRule -Name "CVP2-Guard-*" | Where-Object DisplayName -like "Claude via Proxy - *" | Remove-NetFirewallRule -ErrorAction Stop'
  $arg=[Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes($remove))
  $job=Start-Process "$PSHOME\powershell.exe" -Verb RunAs -WindowStyle Hidden -Wait -PassThru -ArgumentList "-NoProfile -NonInteractive -EncodedCommand $arg"
  if($job.ExitCode -or (Get-NetFirewallRule -Name 'CVP2-Guard-*' -ErrorAction SilentlyContinue)){throw (Msg 'Правила не удалены. Файлы сохранены.' 'Firewall rules still present. Files kept.')}
 }
 foreach($path in $links){
  if(Test-Path $path){
   $link=(New-Object -ComObject WScript.Shell).CreateShortcut($path)
   if($link.Arguments.Contains($dir)){Remove-Item -LiteralPath $path}
  }
 }
 foreach($name in $payload+$old+@('relay.log','launch.previous.ps1','updates.off','update-check.txt','country.txt','language.txt')){
  if(Test-Path "$dir\$name"){Remove-Item -LiteralPath "$dir\$name"}
 }
 $health.Result=(Msg 'не проверено' 'not tested')
 $health.Color='DarkGray'
 Say (Msg 'Лаунчер удалён. Claude Desktop сохранён.' 'Launcher removed. Claude Desktop remains.') Green
}
if($Check){Setup -Check;return}
if($Configure){Setup -Configure;return}
if(!(Test-Path $cfgPath) -and !(Get-ChildItem -LiteralPath $dir -Directory -Filter "Backup-*" -ErrorAction SilentlyContinue)){
 Title
 Say (Msg 'Первая установка · HTTP / HTTPS / SOCKS5' 'First setup · HTTP / HTTPS / SOCKS5') Cyan
 Say (Msg 'Пароль сохраняется через Windows DPAPI.' 'Windows DPAPI protects the saved password.')
 try{Setup}catch{Say $_.Exception.Message Yellow}
}
while($true){
 Show-Menu
 Write-Host ''
 $choice=Read-Host (Msg '  Действие' '  Action')
 if($null -eq $choice -or $choice -eq '0'){return}
 try{
  switch($choice){
   '1'{Setup}
   '2'{Setup -Configure}
   '3'{Setup -Check}
   '4'{
    if(!(Test-Path $links[0])){throw (Msg 'Сначала установите лаунчер через пункт 1.' 'Install the launcher with option 1 first.')}
    if(!(Guard-State)){throw (Msg 'Правило не подтверждено. Выберите 1.' 'Rule unverified. Choose 1.')}
    Start-Process -FilePath $links[0] -WindowStyle Hidden
    Say (Msg 'Команда запуска отправлена.' 'Launch requested.') Cyan
   }
   '5'{$backupConfig=Choose-Backup;if($backupConfig){Setup -RestoreConfig $backupConfig}}
   '6'{Remove-Launcher}
   '7'{
    if(!(Test-Path "$dir\launch.ps1")){throw (Msg 'Сначала установите лаунчер через пункт 1.' 'Install the launcher with option 1 first.')}
    Section (Msg 'Автообновление лаунчера' 'Automatic updates')
    Say (Msg 'Стабильные версии GitHub · через прокси' 'Stable GitHub releases through your proxy')
    Say (Msg 'Новая версия работает со следующего запуска.' 'Updates apply on the next launcher start.')
    if(Test-Path $offFile){
     if(Confirm-Change (Msg 'Включить автообновление?' 'Enable automatic updates?')){Remove-Item -LiteralPath $offFile}
    }elseif(Confirm-Change (Msg 'Отключить автообновление?' 'Disable automatic updates?')){
     [IO.File]::WriteAllText($offFile,'off')
    }
   }
   '8'{
    $uiLanguage=if($uiLanguage -eq 'ru'){'en'}else{'ru'}
    $null=[IO.Directory]::CreateDirectory($dir)
    [IO.File]::WriteAllText("$dir\language.txt",$uiLanguage)
    $health.Result=Msg 'не проверено' 'not tested'
    $health.Color='DarkGray'
   }
   '9'{Setup -Check -Approve}
   default{Say (Msg 'Выберите номер от 0 до 9.' 'Select 0 to 9.') Yellow}
  }
 }catch{Say $_.Exception.Message Yellow}
}
