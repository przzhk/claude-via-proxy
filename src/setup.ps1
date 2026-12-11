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
  $ip=Read-Host '  IP прокси  [Enter — назад]'
  if(!$ip){return}
  $port=[int](Read-Host 'Порт прокси')
  $user=Read-Host 'Логин (Enter для прокси без авторизации)'
  $pass=''
  if($user){$pass=ConvertFrom-SecureString (Read-Host 'Пароль' -AsSecureString)}
  $c=[pscustomobject]@{ProxyHost=$ip;ProxyPort=$port;ProxyUser=$user;ProxyPass=$pass;LocalPort=8899}
 }
 if(!($c.ProxyHost -as [ipaddress]) -or [int]$c.ProxyPort -lt 1 -or [int]$c.ProxyPort -gt 65535){throw 'Нужны IP и порт от 1 до 65535. Повторите с -Configure.'}
 if($c.ProxyUser -and $c.ProxyPass -notmatch '^01000000d08c9ddf'){$c.ProxyPass=ConvertFrom-SecureString (ConvertTo-SecureString $c.ProxyPass -AsPlainText -Force)}
 if(!$c.LocalPort){$c|Add-Member -NotePropertyName LocalPort -NotePropertyValue 8899 -Force}
 if([int]$c.LocalPort -lt 1 -or [int]$c.LocalPort -gt 65535){throw 'Неверный локальный порт.'}
 if(!$c.ProxyUser){$c.ProxyPass=''}
 return $c
}
