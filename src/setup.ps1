function Set-LauncherFirewall {
 $required = @('CVP2-Guard-Family')
 foreach($exe in Get-ChildItem -LiteralPath $pkg.InstallLocation -Recurse -Filter *.exe -File){
  $required += "CVP2-Guard-$($pkg.Version)-$($exe.BaseName)"
 }
 $active = @(Get-NetFirewallRule -PolicyStore ActiveStore -Name 'CVP2-Guard-*' -ErrorAction SilentlyContinue |
  Where-Object { $_.Enabled -eq 'True' -and $_.Direction -eq 'Outbound' -and $_.Action -eq 'Block' -and $_.EnforcementStatus -contains 'Enforced' } |
  Select-Object -ExpandProperty Name)
 if(!@($required | Where-Object {$_ -notin $active}).Count){
  return
 }
 $principal = [Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()
 if($principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)){
  & ([scriptblock]::Create($files['firewall.ps1']))
  return
 }
 # Only the built-in firewall code goes to the elevated process. No credentials or temporary scripts.
 Say 'Подтвердите настройку брандмауэра в Windows.' Yellow
 $code = "try {" + [Environment]::NewLine + $files['firewall.ps1'] + [Environment]::NewLine + '} catch { exit 42 }'
 $encoded = [Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes($code))
 try {
  $child = Start-Process -FilePath "$PSHOME\powershell.exe" -Verb RunAs -WindowStyle Hidden -Wait -PassThru -ErrorAction Stop -ArgumentList "-NoProfile -NonInteractive -EncodedCommand $encoded"
 } catch {
  throw 'Запрос прав отменён или недоступен. Установка остановлена. / Elevation cancelled or unavailable. Setup stopped.'
 }
 if($child.ExitCode -ne 0){throw 'Не удалось настроить брандмауэр. / Firewall setup failed.'}
}


function Convert-ProxyLine([string]$Line){
 $value=$Line.Trim()
 if($value -match '^("|'')(.*)\1$'){$value=$Matches[2].Trim()}
 if(!$value -or $value -match '[\x00-\x08\x0a-\x1f\x7f]'){throw 'Вставьте одну строку прокси.'}
 $scheme='http'
 if($value -match '^([a-z][a-z0-9+.-]*)://'){
  $scheme=Get-ProxyProtocol @{ProxyProtocol=$Matches[1]}
  $value=$value.Substring($Matches[0].Length)
 }
 $endpoint='(?<ip>(?:[0-9]{1,3}\.){3}[0-9]{1,3}|\[[0-9a-f:.]+\]):(?<port>[0-9]{1,5})'
 $auth='(?<user>[^:@\s]+):(?<pass>.+)'
 $ok=$false
 foreach($form in @($value,($value -replace '[\s,;|]+',':'))){
  foreach($pattern in @("$endpoint/?","$auth@$endpoint/?","$endpoint@$auth","$($endpoint):$auth","$($auth):$endpoint/?")){
   if($form -match "^$pattern$"){$ok=$true;break}
  }
  if($ok){break}
 }
 if(!$ok){throw 'Проверьте формат. Укажите IP вместо домена, например 203.0.113.10:8000:login:password.'}
 $rawIP=$Matches.ip.Trim('[',']')
 $port=[int]$Matches.port
 $user=[string]$Matches.user
 $password=[string]$Matches.pass
 $address=$rawIP -as [ipaddress]
 if(!$address -or ($address.AddressFamily -eq 'InterNetwork' -and $address.ToString() -ne $rawIP)){throw 'Проверьте IP-адрес.'}
 if($port -lt 1 -or $port -gt 65535){throw 'Порт должен быть от 1 до 65535.'}
 if($scheme -eq 'socks5' -and ([Text.Encoding]::UTF8.GetByteCount($user) -gt 255 -or [Text.Encoding]::UTF8.GetByteCount($password) -gt 255)){
  throw 'SOCKS5 допускает до 255 байт на логин и пароль по отдельности.'
 }
 $encrypted=''
 if($user){$encrypted=ConvertFrom-SecureString (ConvertTo-SecureString $password -AsPlainText -Force)}
 return [pscustomobject]@{ProxyHost=$address.ToString();ProxyPort=$port;ProxyUser=$user;ProxyPass=$encrypted;ProxyTls=($scheme -eq 'https');ProxyProtocol=$scheme;LocalPort=8899}
}
function Read-ProxyLine {
 Section 'Настройка прокси'
 Say 'Вставьте строку в одном из форматов'
 Say ''
 Say '  IP:порт:логин:пароль'
 Say '  логин:пароль:IP:порт'
 Say '  логин:пароль@IP:порт'
 Say '  IP:порт@логин:пароль'
 Say '  http://логин:пароль@IP:порт'
 Say '  https://логин:пароль@IP:порт'
 Say '  socks5://логин:пароль@IP:порт'
 Say '  socks5://IP:порт           без авторизации'
 Say '  IP:порт                    без авторизации'
 Say ''
 Say 'При вводе пароль виден.' Yellow
 Say 'Пустая строка — вернуться в меню.' DarkGray
 while($true){
  Say ''
  $row=$null
  try{if(![Console]::IsInputRedirected -and ![Console]::IsOutputRedirected){$row=[Console]::CursorTop}}catch{}
  $line=Read-Host '  Прокси'
  if([string]::IsNullOrWhiteSpace($line)){return}
  # Best effort: remove the input from the visible console before showing the summary.
  if($null -ne $row){
   try{
    $end=[Console]::CursorTop
    $width=[Console]::BufferWidth
    if($end -gt $row -and $end-$row -le 2+[Math]::Ceiling($line.Length/$width)){
     for($y=$row;$y -lt $end;$y++){
      [Console]::SetCursorPosition(0,$y)
      [Console]::Write(' '*$width)
     }
     [Console]::SetCursorPosition(0,$row)
    }
   }catch{}
  }
  try{
   $parsed=Convert-ProxyLine $line
  }catch{
   Say $_.Exception.Message Yellow
   continue
  }finally{$line=$null}
  $protocol=(Get-ProxyProtocol $parsed).ToUpperInvariant()
  Section 'Проверьте данные'
  Say "Адрес       $($parsed.ProxyHost)"
  Say "Порт        $($parsed.ProxyPort)"
  Say "Протокол    $protocol"
  if($parsed.ProxyUser){
   Say "Логин       $($parsed.ProxyUser)"
   Say 'Пароль      ••••••••'
  }else{Say 'Доступ      без авторизации'}
  Say ''
  Say '[Enter] Да    [Н] Исправить    [0] Назад' Cyan
  $answer=Read-Host '  Всё верно?'
  if($answer -eq '0'){return}
  if($null -ne $answer -and $answer.Trim() -match '^(|д|да|y|yes)$'){return $parsed}
 }
}
function Read-Settings {
 $path=Join-Path $dir config.json
 if($RestoreConfig){$c=$RestoreConfig}
 elseif((Test-Path -LiteralPath $path) -and !$Configure){
  $c=[IO.File]::ReadAllText($path)|ConvertFrom-Json
  if($c.ProxyUser){
   if($c.ProxyPass -match '^01000000d08c9ddf'){
    $null=ConvertTo-SecureString $c.ProxyPass
   }else{
    $c.ProxyPass=ConvertFrom-SecureString (ConvertTo-SecureString $c.ProxyPass -AsPlainText -Force)
   }
  }
 }else{
  $c=Read-ProxyLine
  if(!$c){return}
 }
 if(!($c.ProxyHost -as [ipaddress]) -or [int]$c.ProxyPort -lt 1 -or [int]$c.ProxyPort -gt 65535){throw 'Нужны IP и порт от 1 до 65535. Повторите с -Configure.'}
 if($c.ProxyUser -and $c.ProxyPass -notmatch '^01000000d08c9ddf'){$c.ProxyPass=ConvertFrom-SecureString (ConvertTo-SecureString $c.ProxyPass -AsPlainText -Force)}
 if(!$c.LocalPort){$c|Add-Member -NotePropertyName LocalPort -NotePropertyValue 8899 -Force}
 if([int]$c.LocalPort -lt 1 -or [int]$c.LocalPort -gt 65535){throw 'Неверный локальный порт.'}
 if(!$c.ProxyUser){$c.ProxyPass=''}
 return $c
}
