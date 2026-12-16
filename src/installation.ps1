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
  $link.Description='Claude via Proxy __VERSION__'
  $link.Save()
 }
}
function Setup([switch]$Check,[switch]$Configure,$RestoreConfig,[switch]$ReviewCountry,[switch]$ProfileTest){
 if(!$Check){Assert-NotOlder $dir '__VERSION__'}
 $pkg=Get-AppxPackage Claude | Where-Object PackageFamilyName -eq $family | Sort-Object Version -Descending | Select-Object -First 1
 if(!$pkg){
  if(!$Check -and (Confirm-Change (Msg 'Claude Desktop не найден. Скачать с сайта Anthropic?' 'Claude Desktop is missing. Download from Anthropic?'))){Save-Desktop;return}
  throw (Msg 'Сначала установите Claude Desktop. Загрузка — [5].' 'Install Claude Desktop first. Download with [5].')
 }
 if(!(Get-Command New-NetFirewallRule).Parameters.ContainsKey('PackageFamilyName')){throw (Msg 'Windows не поддерживает правила для семейства пакета.' 'Windows does not support package family rules.')}
 if(!$Check){Require-Idle -ChangingProxy}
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
  if($Check -and !$ProfileTest -and (Test-Path $pinFile)){Copy-Item -LiteralPath $pinFile -Destination $stage}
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
  if($ProfileTest){
   if(!($result -match '^Country=[A-Z]{2}$')){throw 'Country unavailable'}
   Say "$quality · $elapsed $unit" $color
   return
  }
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
    Set-AtomicBytes $pinFile ([Text.Encoding]::UTF8.GetBytes($cc))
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
  [IO.File]::WriteAllText("$stage\version.txt",'__VERSION__')
  $null=[IO.Directory]::CreateDirectory($dir)
  Require-Idle -ChangingProxy
  Section (Msg 'Сохранение настроек' 'Saving settings')
  Save-Previous
  $onlySettings=($Configure -or $RestoreConfig) -and (Test-Components $dir) -and ([IO.File]::ReadAllText("$dir\version.txt").Trim() -eq '__VERSION__')
  $changes=[ordered]@{}
  foreach($name in $payload){
   if(!$onlySettings -or $name -eq 'config.json'){$changes[$name]=[IO.File]::ReadAllBytes("$stage\$name")}
  }
  $changes['country.txt']=[Text.Encoding]::UTF8.GetBytes($cc)
  if(!$onlySettings){$changes['manifest.json']=Get-ComponentManifest $changes}
  Invoke-VerifiedCommit $dir $changes {
   if(!(Test-Components $dir)){throw 'Component verification failed'}
   $null=([IO.File]::ReadAllText($cfgPath)|ConvertFrom-Json)
   if(!$onlySettings){
    Write-Links
    Register-UpdateEvent
   }
  }
  Import-ActiveProfile
  Say (Msg "Страна закреплена · $cc" "Country pinned · $cc") Green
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
 if(Get-NetFirewallRule -PolicyStore ActiveStore -Name 'CVP2-Guard-*' -ErrorAction SilentlyContinue){
  $remove='Get-NetFirewallRule -Name "CVP2-Guard-*" | Where-Object DisplayName -like "Claude via Proxy - *" | Remove-NetFirewallRule -ErrorAction Stop'
  $remove+='; if(Get-NetFirewallRule -PolicyStore localhost -Name CVP2-Guard-Policy -ErrorAction SilentlyContinue){Remove-NetFirewallRule -PolicyStore localhost -Name CVP2-Guard-Policy -ErrorAction Stop;gpupdate.exe /target:computer /wait:20 | Out-Null}'
  $arg=[Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes($remove))
  $job=Start-Process "$PSHOME\powershell.exe" -Verb RunAs -WindowStyle Hidden -Wait -PassThru -ArgumentList "-NoProfile -NonInteractive -EncodedCommand $arg"
  if($job.ExitCode -or (Get-NetFirewallRule -PolicyStore ActiveStore -Name 'CVP2-Guard-*' -ErrorAction SilentlyContinue)){throw (Msg 'Правила не удалены. Файлы сохранены.' 'Firewall rules still present. Files kept.')}
 }
 Unregister-UpdateEvent
 foreach($path in $links){
  if(Test-Path $path){
   $link=(New-Object -ComObject WScript.Shell).CreateShortcut($path)
   if($link.Arguments.Contains($dir)){Remove-Item -LiteralPath $path}
  }
 }
 foreach($name in $payload+$old+@('manifest.json','profiles.dpapi','commit.lock','task-version.txt','relay.log','launch.previous.ps1','updates.off','update-check.txt','country.txt','language.txt')){
  if(Test-Path "$dir\$name"){Remove-Item -LiteralPath "$dir\$name"}
 }
 $health.Result=(Msg 'не проверено' 'not tested')
 $health.Color='DarkGray'
 Say (Msg 'Лаунчер удалён. Claude Desktop сохранён.' 'Launcher removed. Claude Desktop remains.') Green
}
