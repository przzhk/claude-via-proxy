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
 Say (Msg 'Подтвердите настройку брандмауэра в Windows.' 'Approve the Windows Firewall setup prompt.') Yellow
 $code = "try {" + [Environment]::NewLine + $files['firewall.ps1'] + [Environment]::NewLine + '} catch { exit 42 }'
 $encoded = [Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes($code))
 try {
  $child = Start-Process -FilePath "$PSHOME\powershell.exe" -Verb RunAs -WindowStyle Hidden -Wait -PassThru -ErrorAction Stop -ArgumentList "-NoProfile -NonInteractive -EncodedCommand $encoded"
 } catch {
  throw (Msg 'Запрос прав отменён или недоступен. Установка остановлена. / Elevation cancelled or unavailable. Setup stopped.' 'Elevation cancelled or unavailable. Setup stopped.')
 }
 if($child.ExitCode -ne 0){throw (Msg 'Не удалось настроить брандмауэр. / Firewall setup failed.' 'Firewall configuration failed.')}
}


function Convert-ProxyLine([string]$Line){
 $value=$Line.Trim()
 if($value -match '^("|'')(.*)\1$'){$value=$Matches[2].Trim()}
 if(!$value -or $value -match '[\x00-\x08\x0a-\x1f\x7f]'){throw (Msg 'Вставьте одну строку прокси.' 'Paste one proxy line.')}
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
 if(!$ok){throw (Msg 'Проверьте формат. Укажите IP вместо домена, например 203.0.113.10:8000:login:password.' 'Use a numeric IP, e.g. 203.0.113.10:8000:login:password.')}
 $rawIP=$Matches.ip.Trim('[',']')
 $port=[int]$Matches.port
 $user=[string]$Matches.user
 $password=[string]$Matches.pass
 $address=$rawIP -as [ipaddress]
 if(!$address -or ($address.AddressFamily -eq 'InterNetwork' -and $address.ToString() -ne $rawIP)){throw (Msg 'Проверьте IP-адрес.' 'Check the IP address.')}
 if($port -lt 1 -or $port -gt 65535){throw (Msg 'Порт должен быть от 1 до 65535.' 'Enter a port from 1 to 65535.')}
 if($scheme -eq 'socks5' -and ([Text.Encoding]::UTF8.GetByteCount($user) -gt 255 -or [Text.Encoding]::UTF8.GetByteCount($password) -gt 255)){
  throw (Msg 'SOCKS5 допускает до 255 байт на логин и пароль по отдельности.' 'SOCKS5 allows up to 255 bytes each for username and password.')
 }
 $encrypted=''
 if($user){$encrypted=ConvertFrom-SecureString (ConvertTo-SecureString $password -AsPlainText -Force)}
 return [pscustomobject]@{ProxyHost=$address.ToString();ProxyPort=$port;ProxyUser=$user;ProxyPass=$encrypted;ProxyTls=($scheme -eq 'https');ProxyProtocol=$scheme;LocalPort=8899}
}
function Read-ProxyLine {
 Section (Msg 'Настройка прокси' 'Proxy settings')
 Say (Msg 'Вставьте строку в одном из форматов' 'Paste one line in any of these formats')
 Say ''
 Say (Msg '  IP:порт:логин:пароль' '  IP:port:login:password')
 Say (Msg '  логин:пароль:IP:порт' '  login:password:IP:port')
 Say (Msg '  логин:пароль@IP:порт' '  login:password@IP:port')
 Say (Msg '  IP:порт@логин:пароль' '  IP:port@login:password')
 Say (Msg '  http://логин:пароль@IP:порт' '  http://login:password@IP:port')
 Say (Msg '  https://логин:пароль@IP:порт' '  https://login:password@IP:port')
 Say (Msg '  socks5://логин:пароль@IP:порт' '  socks5://login:password@IP:port')
 Say (Msg '  socks5://IP:порт           без авторизации' '  socks5://IP:port           no authentication')
 Say (Msg '  IP:порт                    без авторизации' '  IP:port                    no authentication')
 Say ''
 Say (Msg 'При вводе пароль виден.' 'The password is visible while typing.') Yellow
 Say (Msg 'Пустая строка — вернуться в меню.' 'Leave blank to return to the menu.') DarkGray
 while($true){
  Say ''
  $row=$null
  try{if(![Console]::IsInputRedirected -and ![Console]::IsOutputRedirected){$row=[Console]::CursorTop}}catch{}
  $line=Read-Host (Msg '  Прокси' '  Proxy')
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
  Section (Msg 'Проверьте данные' 'Review settings')
  Say (Msg "Адрес       $($parsed.ProxyHost)" "Address     $($parsed.ProxyHost)")
  Say (Msg "Порт        $($parsed.ProxyPort)" "Port        $($parsed.ProxyPort)")
  Say (Msg "Протокол    $protocol" "Protocol    $protocol")
  if($parsed.ProxyUser){
   Say (Msg "Логин       $($parsed.ProxyUser)" "Username    $($parsed.ProxyUser)")
   Say (Msg 'Пароль      ••••••••' 'Password    ••••••••')
  }else{Say (Msg 'Доступ      без авторизации' 'Access      no authentication')}
  Say ''
  Say (Msg '[Enter] Да    [Н] Исправить    [0] Назад' '[Enter] Yes   [N] Edit   [0] Back') Cyan
  $answer=Read-Host (Msg '  Всё верно?' '  Correct?')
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
 if(!($c.ProxyHost -as [ipaddress]) -or [int]$c.ProxyPort -lt 1 -or [int]$c.ProxyPort -gt 65535){throw (Msg 'Нужны IP и порт от 1 до 65535. Повторите с -Configure.' 'Use a numeric IP and port 1–65535. Retry with -Configure.')}
 if($c.ProxyUser -and $c.ProxyPass -notmatch '^01000000d08c9ddf'){$c.ProxyPass=ConvertFrom-SecureString (ConvertTo-SecureString $c.ProxyPass -AsPlainText -Force)}
 if(!$c.LocalPort){$c|Add-Member -NotePropertyName LocalPort -NotePropertyValue 8899 -Force}
 if([int]$c.LocalPort -lt 1 -or [int]$c.LocalPort -gt 65535){throw (Msg 'Неверный локальный порт.' 'Invalid local port.')}
 if(!$c.ProxyUser){$c.ProxyPass=''}
 return $c
}
