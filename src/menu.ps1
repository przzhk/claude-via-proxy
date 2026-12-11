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
 Say '✳  Claude via Proxy                         2.3.1' Cyan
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
function Show-Home([bool]$installed){
 Title
 if($installed){
  Action-Line 1 (Msg 'Запустить Claude      ↵ Enter' 'Launch Claude         ↵ Enter') Green
  Action-Line 2 (Msg 'Сменить прокси' 'Change proxy')
  Action-Line 3 (Msg 'Проверить связь, IP и страну' 'Check connection, IP and country')
  Write-Host ''
  Action-Line 4 (Msg 'Настройки и обслуживание' 'Settings and maintenance') Gray
 }else{
  Action-Line 1 (Msg 'Установить Claude via Proxy' 'Install Claude via Proxy') Green
  if(Get-ChildItem -LiteralPath $dir -Directory -Filter 'Backup-*' -ErrorAction SilentlyContinue){
   Action-Line 5 (Msg 'Восстановить из копии' 'Restore a backup')
  }
 }
 Action-Line 0 (Msg 'Выход' 'Exit') Gray
 if($installed){
  Bar
  try{
   $kind=(Get-ProxyProtocol ([IO.File]::ReadAllText($cfgPath)|ConvertFrom-Json)).ToUpperInvariant()
   $pin=if(Test-Path $pinFile){[IO.File]::ReadAllText($pinFile).Trim()}
   if($pin -cmatch '^[A-Z]{2}$'){
    Say (Msg "$kind   ·   Закреплена страна $pin" "$kind   ·   Pinned country $pin")
   }else{Say (Msg 'Страна не задана. Выберите [3].' 'No country set. Choose [3].') Yellow}
  }catch{Say (Msg 'Проверьте настройки прокси [2].' 'Check proxy settings [2].') Yellow}
  if($health.Color -ne 'DarkGray'){Say "HTTPS  ·   $($health.Result)" $health.Color}
 }
 Bar
 Action-Line 8 (Msg 'Switch to English' 'Переключить на русский') Gray
}
function Show-Settings {
 Section (Msg 'Настройки и обслуживание' 'Settings and maintenance')
 $v=Join-Path $dir version.txt
 $ver=if(Test-Path $v){[IO.File]::ReadAllText($v).Trim()}else{'—'}
 $auto=if(Test-Path $offFile){Msg 'выкл.' 'off'}else{Msg 'вкл.' 'on'}
 Say (Msg "Установлено   $ver" "Installed     $ver")
 if(Guard-State){Say (Msg 'Брандмауэр    правило активно' 'Firewall      rule active') Green}
 else{Say (Msg 'Брандмауэр    проверьте правила' 'Firewall      check rules') Yellow}
 $stamp=Join-Path $dir update-check.txt
 if(Test-Path $stamp){
  $when=(Get-Item $stamp).LastWriteTime.ToString('dd.MM HH:mm')
  Say (Msg "Обновления    запрос $when" "Updates       checked $when") Gray
 }
 Bar
 Action-Line 1 (Msg 'Обновить или переустановить' 'Update or reinstall')
 Action-Line 2 (Msg "Автообновление · $auto" "Auto-update · $auto")
 Action-Line 3 (Msg 'Восстановить настройки из копии' 'Restore settings from backup')
 Write-Host ''
 Action-Line 4 (Msg 'Удалить Claude via Proxy' 'Uninstall Claude via Proxy') Yellow
 Bar
 Action-Line 0 (Msg 'Назад' 'Back') Gray
}
function Switch-Language {
 $uiLanguage=if($uiLanguage -eq 'ru'){'en'}else{'ru'}
 $null=[IO.Directory]::CreateDirectory($dir)
 [IO.File]::WriteAllText("$dir\language.txt",$uiLanguage)
 $health.Result=Msg 'не проверено' 'not tested'
 $health.Color='DarkGray'
 return $uiLanguage
}
function Switch-Updates {
 if(Test-Path $offFile){
  if(Confirm-Change (Msg 'Включить автообновление?' 'Enable automatic updates?')){Remove-Item -LiteralPath $offFile}
 }elseif(Confirm-Change (Msg 'Отключить автообновление?' 'Disable automatic updates?')){
  [IO.File]::WriteAllText($offFile,'off')
 }
}
function Start-FromMenu {
 if(!(Test-Path $links[0])){throw (Msg 'Нет ярлыка. Выберите [4] → [1].' 'Shortcut missing. Choose [4] → [1].')}
 if(!(Guard-State)){throw (Msg 'Проверьте защиту через [4] → [1].' 'Check protection via [4] → [1].')}
 Start-Process -FilePath $links[0] -WindowStyle Hidden
 Say (Msg 'Команда запуска отправлена.' 'Launch requested.') Cyan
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
  $link.Description='Claude via Proxy 2.3.1'
  $link.Save()
 }
}
function Setup([switch]$Check,[switch]$Configure,$RestoreConfig,[switch]$ReviewCountry){
 if(!$pkg){throw (Msg 'Установите Claude Desktop MSIX для текущего пользователя.' 'Install Claude Desktop MSIX for this user.')}
 if(!(Get-Command New-NetFirewallRule).Parameters.ContainsKey('PackageFamilyName')){throw (Msg 'Windows не поддерживает правила для семейства пакета.' 'Windows does not support package family rules.')}
 if(!$Check){Require-Idle -ChangingProxy:($Configure -or $ReviewCountry)}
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
  if($ReviewCountry -and $pinned -ceq $cc){
   Say (Msg "Страна совпадает · $cc" "Country matches · $cc") Green
  }
  if(($ReviewCountry -and (!$pinned -or $mismatch)) -or (!$Check -and $mismatch)){
   Say (Msg "Новая страна прокси · $cc" "New proxy country · $cc") Yellow
   Say (Msg 'Если вы не меняли страну, нажмите Enter.' 'If you did not change countries, press Enter.')
   Say (Msg 'Сохранённая страна останется прежней.' 'Your saved country will stay unchanged.')
   if((Read-Host (Msg "Чтобы разрешить $cc, введите $cc" "To allow $cc, type $cc")) -ne $cc){return}
   Require-Idle -ChangingProxy
   if($ReviewCountry){
    [IO.File]::WriteAllText($pinFile,$cc)
    Say (Msg "Страна закреплена · $cc" "Country pinned · $cc") Green
   }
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
  [IO.File]::WriteAllText("$stage\version.txt",'2.3.1')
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
  Say (Msg 'Запуск Claude — Enter в главном меню или ярлык.' 'Press Enter on the home screen or use the shortcut.') Cyan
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
$settingsPage=$false
while($true){
 $installed=(Test-Path "$dir\launch.ps1") -and (Test-Path $cfgPath)
 if(!$installed){$settingsPage=$false}
 if($settingsPage){Show-Settings}else{Show-Home $installed}
 Write-Host ''
 $choice=Read-Host (Msg '  Выбор' '  Choice')
 if($null -eq $choice){return}
 $choice=$choice.Trim()
 try{
  if($settingsPage){
   if($choice -eq '' -or $choice -eq '0'){$settingsPage=$false;continue}
   switch($choice){
    '1'{Setup}
    '2'{Switch-Updates}
    '3'{$backupConfig=Choose-Backup;if($backupConfig){Setup -RestoreConfig $backupConfig}}
    '4'{Remove-Launcher}
    default{Say (Msg 'Выберите пункт от 0 до 4.' 'Choose 0 to 4.') Yellow}
   }
   continue
  }
  if($choice -eq '0'){return}
  if($choice -eq '8'){$uiLanguage=Switch-Language;continue}
  if(!$installed){
   if($choice -eq '1'){Setup}
   elseif($choice -eq '5'){$backupConfig=Choose-Backup;if($backupConfig){Setup -RestoreConfig $backupConfig}}
   else{Say (Msg 'Выберите [1] для установки.' 'Choose [1] to install.') Yellow}
   continue
  }
  switch($choice){
   ''{Start-FromMenu}
   '1'{Start-FromMenu}
   '2'{Setup -Configure}
   '3'{Setup -Check -ReviewCountry}
   '4'{$settingsPage=$true}
   '9'{Setup -Check -ReviewCountry}
   default{Say (Msg 'Выберите номер из меню.' 'Choose a number shown in the menu.') Yellow}
  }
 }catch{Say $_.Exception.Message Yellow}
}
