$dir=Join-Path $env:LOCALAPPDATA ClaudeViaProxy
$uiLanguage=Read-Language $dir
$pinFile=Join-Path $dir country.txt
$cfgPath=Join-Path $dir config.json
$family='Claude_pzs8sxrjxfjjc'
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
 Say '✳  Claude via Proxy                         __VERSION__' Cyan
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
   Action-Line 6 (Msg 'Восстановить из копии' 'Restore a backup')
  }
 }
 Action-Line 5 (Msg 'Скачать Claude Desktop' 'Download Claude Desktop') Gray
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
if($DownloadDesktop){Save-Desktop;return}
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
  if($choice -eq '5'){Save-Desktop;continue}
  if($choice -eq '8'){$uiLanguage=Switch-Language;continue}
  if(!$installed){
   if($choice -eq '1'){Setup}
   elseif($choice -eq '6'){$backupConfig=Choose-Backup;if($backupConfig){Setup -RestoreConfig $backupConfig}}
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
