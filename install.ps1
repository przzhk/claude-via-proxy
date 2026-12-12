# Claude via Proxy 3.0.0 | Windows PowerShell 5.1
[CmdletBinding()]
param([switch]$Check,[switch]$Configure,[switch]$DownloadDesktop)
$ErrorActionPreference='Stop'
if($PSVersionTable.PSEdition -ne 'Desktop'){throw 'Откройте Windows PowerShell 5.1 (powershell.exe).'}
$files=@{}
function Get-ProxyProtocol($Settings){
 if(!$Settings.ProxyProtocol){
  if($Settings.ProxyTls){return 'https'}
  return 'http'
 }
 $scheme=([string]$Settings.ProxyProtocol).ToLowerInvariant()
 if($scheme -eq 'socks5h'){return 'socks5'}
 if($scheme -notin 'http','https','socks5'){throw (Msg 'Нужен HTTP, HTTPS или SOCKS5.' 'Use HTTP, HTTPS or SOCKS5.')}
 return $scheme
}

function Msg([string]$ru,[string]$en){
 if($uiLanguage -eq 'en'){return $en}
 return $ru
}
function Read-Language($folder){
 $path=Join-Path $folder 'language.txt'
 if((Test-Path $path) -and [IO.File]::ReadAllText($path).Trim() -eq 'en'){return 'en'}
 return 'ru'
}
function Get-Quality([int]$milliseconds){
 if($milliseconds -le 1000){return @((Msg 'быстро' 'fast'),'Green')}
 if($milliseconds -le 2500){return @((Msg 'нормально' 'normal'),'Cyan')}
 return @((Msg 'медленно' 'slow'),'Yellow')
}

$files['launch.ps1']=@'
param([switch]$Probe,[switch]$CheckOnly,[switch]$Inspect,[int]$UpdatePort)
$LauncherVersion='3.0.0'
$ErrorActionPreference='Stop'
$AppDir=$PSScriptRoot
function Get-ProxyProtocol($Settings){
 if(!$Settings.ProxyProtocol){
  if($Settings.ProxyTls){return 'https'}
  return 'http'
 }
 $scheme=([string]$Settings.ProxyProtocol).ToLowerInvariant()
 if($scheme -eq 'socks5h'){return 'socks5'}
 if($scheme -notin 'http','https','socks5'){throw (Msg 'Нужен HTTP, HTTPS или SOCKS5.' 'Use HTTP, HTTPS or SOCKS5.')}
 return $scheme
}

function Msg([string]$ru,[string]$en){
 if($uiLanguage -eq 'en'){return $en}
 return $ru
}
function Read-Language($folder){
 $path=Join-Path $folder 'language.txt'
 if((Test-Path $path) -and [IO.File]::ReadAllText($path).Trim() -eq 'en'){return 'en'}
 return 'ru'
}
function Get-Quality([int]$milliseconds){
 if($milliseconds -le 1000){return @((Msg 'быстро' 'fast'),'Green')}
 if($milliseconds -le 2500){return @((Msg 'нормально' 'normal'),'Cyan')}
 return @((Msg 'медленно' 'slow'),'Yellow')
}

$uiLanguage=Read-Language $AppDir
function Stop-ActiveRelay {
 $signal=$null
 if([Threading.EventWaitHandle]::TryOpenExisting('Local\CVP23-Lock',[ref]$signal)){
  try{$null=$signal.Set()}finally{$signal.Dispose()}
 }
}
function Inspect-Location {
 $pin=Join-Path $AppDir country.txt
 try{
  $result=@(Get-ExitLocation $port)
  if(Test-Path $pin){
   $expected=[IO.File]::ReadAllText($pin).Trim()
   if($result -cnotcontains "Country=$expected"){Stop-ActiveRelay}
  }
  $result
 }catch{
  if(Test-Path $pin){Stop-ActiveRelay}
  'LocationUnavailable'
 }
}
function Assert-Country {
 if($bridge.Closed){throw (Msg 'Сеть Claude заблокирована. Проверка просрочена.' 'Claude network locked. Country check expired.')}
 $pin=Join-Path $AppDir country.txt
 $expected=''
 $actual=''
 try{
  if(Test-Path $pin){$expected=[IO.File]::ReadAllText($pin).Trim()}
  $result=@(Get-ExitLocation $port)
  $actual=($result -cmatch '^Country=[A-Z]{2}$' | Select-Object -First 1) -replace '^Country=',''
 }catch{$actual=''}
 if(!$actual -or $expected -cne $actual){
  $bridge.Dispose()
  $reason=if(!$actual){Msg 'Не удалось определить страну.' 'Country lookup failed.'}
   elseif(!$expected){Msg 'Страна ещё не закреплена.' 'No country is pinned yet.'}
   else{Msg "Смена страны: $expected → $actual." "Country changed: $expected → $actual."}
  Note 'Network locked by country policy'
  throw ($reason+[Environment]::NewLine+(Msg 'Сеть Claude заблокирована. Верните прежний прокси или проверьте страну в пункте 3, затем откройте ярлык.' 'Claude network locked. Restore the previous proxy or check the country with option 3, then open the shortcut.'))
 }
 $bridge.Renew(50)
 $script:nextLocation=[datetime]::UtcNow.AddSeconds(30)
}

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
 if($UpdatePort){exit 1}
 if($Probe -or $CheckOnly){Write-Output $_.Exception.Message}
 else{Alert $_.Exception.Message 'Error'}
 exit 1
}
function Get-ClaudeMsix {
 $package=Get-AppxPackage Claude | Where-Object PackageFamilyName -eq 'Claude_pzs8sxrjxfjjc' | Select-Object -First 1
 if(!$package){throw (Msg 'Установите Claude Desktop MSIX.' 'Install Claude Desktop MSIX.')}
 $manifest=Get-AppxPackageManifest $package.PackageFullName
 $app=@($manifest.Package.Applications.Application | Where-Object Executable -like '*Claude.exe')[0]
 if(!$app){throw (Msg 'Не найдено приложение Claude в пакете.' 'Claude executable not found in the package.')}
 [pscustomobject]@{Aumid=$package.PackageFamilyName+'!'+$app.Id;Root=$package.InstallLocation}
}
function Get-DesktopProcesses {
 Get-Process -Name Claude -ErrorAction SilentlyContinue | Where-Object {$_.Path -like "$DesktopRoot*__pzs8sxrjxfjjc\*claude.exe"}
}
# All launcher-side requests go through the local CONNECT relay. No direct fallback.
function Request-ThroughRelay([int]$RelayPort,[string]$Url,[string]$OutputFile){
 if($RelayPort -lt 1 -or $RelayPort -gt 65535){throw 'Invalid relay port'}
 $opts=@('-q','--silent','--fail','--proto','=https','--noproxy','no-bypass.invalid',
  '--proxy',"http://127.0.0.1:$RelayPort",'--user-agent','Claude-via-Proxy',
  '--max-time','10','--max-filesize','2097152')
 if($OutputFile){$opts+=@('--output',$OutputFile)}
 $response=& "$env:SystemRoot\System32\curl.exe" @opts $Url 2>$null
 if($LASTEXITCODE){throw 'Relay request failed'}
 if(!$OutputFile){return ($response -join [Environment]::NewLine)}
}
function Get-ExitLocation([int]$RelayPort){
 $trace=Request-ThroughRelay $RelayPort 'https://www.cloudflare.com/cdn-cgi/trace'
 $ip=[regex]::Match($trace,'(?m)^ip=([0-9a-fA-F:.]+)\r?$').Groups[1].Value -as [ipaddress]
 $cc=[regex]::Match($trace,'(?m)^loc=([A-Z]{2})\r?$').Groups[1].Value
 if(!$ip -or !$cc -or $cc -in 'XX','T1'){throw 'Location unavailable'}
 "ExitIP=$($ip.ToString())"
 "Country=$cc"
}
function Test-UpdateDue {
 if(Test-Path "$AppDir\updates.off"){return $false}
 $stamp=Join-Path $AppDir 'update-check.txt'
 if(!(Test-Path $stamp)){return $true}
 return (Get-Item $stamp).LastWriteTimeUtc -lt [datetime]::UtcNow.AddDays(-1)
}
function Start-UpdateCheck([int]$RelayPort){
 if(!(Test-UpdateDue)){return}
 $argv='-NoProfile -NonInteractive -ExecutionPolicy Bypass -File "'+$AppDir+'\launch.ps1" -UpdatePort '+$RelayPort
 Start-Process -FilePath "$PSHOME\powershell.exe" -ArgumentList $argv -WindowStyle Hidden
}
function Get-StableRelease($Release,[version]$Current){
 if($Release.draft -ne $false -or $Release.prerelease -ne $false -or
    $Release.tag_name -cnotmatch '^v[0-9]+\.[0-9]+\.[0-9]+$'){throw 'Not a stable release'}
 $next=[version]$Release.tag_name.Substring(1)
 if($next -le $Current){return}
 $asset=@($Release.assets | Where-Object {$_.name -ceq 'install.ps1' -and $_.state -eq 'uploaded'})
 if($asset.Count -ne 1 -or $asset[0].digest -notmatch '^sha256:[0-9a-f]{64}$'){throw 'Missing SHA-256'}
 [pscustomobject]@{Version=$next.ToString();Hash=$asset[0].digest.Substring(7)}
}
function Read-VerifiedLauncher($Path,$Release){
 $bytes=[IO.File]::ReadAllBytes($Path)
 $sha=[Security.Cryptography.SHA256]::Create()
 try{$actual=[BitConverter]::ToString($sha.ComputeHash($bytes)).Replace('-','')}finally{$sha.Dispose()}
 if($actual -ne $Release.Hash){throw 'Checksum mismatch'}
 # The installer is data. Extract only its literal launcher block.
 $body=[Text.Encoding]::UTF8.GetString($bytes).Replace("`r`n","`n")
 $prefix='$files[''launch.ps1'']=@'''+ "`n"
 $pos=$body.IndexOf($prefix,[StringComparison]::Ordinal)
 if($pos -lt 0){throw 'Launcher missing'}
 $pos+=$prefix.Length
 $end=$body.IndexOf("`n'@`n",$pos,[StringComparison]::Ordinal)
 if($end -le $pos){throw 'Incomplete launcher'}
 $launcher=$body.Substring($pos,$end-$pos)
 $marker='$LauncherVersion='''+$Release.Version+''''
 if(!$launcher.Contains($marker) -or !$launcher.Contains('ViaProxy.Bridge')){throw 'Invalid launcher version'}
 [void][scriptblock]::Create($launcher)
 return $launcher
}
function Invoke-LauncherUpdate([int]$RelayPort){
 if(!(Test-UpdateDue)){return}
 $principal=[Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()
 if($principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)){return}
 $active=Join-Path $AppDir launch.ps1
 $verFile=Join-Path $AppDir version.txt
 $original=(Get-FileHash $active).Hash
 if([IO.File]::ReadAllText($verFile).Trim() -ne $LauncherVersion){return}
 $stamp=Join-Path $AppDir update-check.txt
 [IO.File]::WriteAllText($stamp,'pending')
 $api='https://api.github.com/repos/przzhk/claude-via-proxy/releases/latest'
 $release=Get-StableRelease (Request-ThroughRelay $RelayPort $api | ConvertFrom-Json) ([version]$LauncherVersion)
 if(!$release){[IO.File]::WriteAllText($stamp,'current');return}
 $tmp=Join-Path $AppDir ([guid]::NewGuid().ToString('N')+'.tmp')
 try{
  $url="https://raw.githubusercontent.com/przzhk/claude-via-proxy/v$($release.Version)/install.ps1"
  Request-ThroughRelay $RelayPort $url $tmp
  $launch=Read-VerifiedLauncher $tmp $release
  [IO.File]::WriteAllText($tmp,$launch,[Text.Encoding]::UTF8)
  if((Test-Path "$AppDir\updates.off") -or (Get-FileHash $active).Hash -ne $original){return}
  $backup=Join-Path $AppDir 'launch.previous.ps1'
  [IO.File]::Replace($tmp,$active,$backup)
  try{[IO.File]::WriteAllText($verFile,$release.Version)}
  catch{[IO.File]::Copy($backup,$active,$true);throw}
  [IO.File]::WriteAllText($stamp,'updated')
  Note "Launcher updated to $($release.Version)"
 }finally{if(Test-Path -LiteralPath $tmp){Remove-Item -LiteralPath $tmp}}
}

if($UpdatePort){
 try{Invoke-LauncherUpdate $UpdatePort}catch{Note 'Update skipped. Current launcher retained.'}
 return
}
if(!$Probe -and !$CheckOnly){
 $script:initialPackage=Get-ClaudeMsix
 $DesktopRoot=Join-Path (Split-Path $script:initialPackage.Root) 'Claude_'
}
$cfg=[IO.File]::ReadAllText((Join-Path $AppDir config.json))|ConvertFrom-Json
Add-Type -TypeDefinition ([Text.Encoding]::UTF8.GetString([Convert]::FromBase64String('dXNpbmcgU3lzdGVtOwp1c2luZyBTeXN0ZW0uSU87CnVzaW5nIFN5c3RlbS5OZXQ7CnVzaW5nIFN5c3RlbS5OZXQuU29ja2V0czsKdXNpbmcgU3lzdGVtLlRleHQ7CnVzaW5nIFN5c3RlbS5UaHJlYWRpbmc7CnVzaW5nIFN5c3RlbS5UaHJlYWRpbmcuVGFza3M7CnVzaW5nIFN5c3RlbS5SdW50aW1lLkludGVyb3BTZXJ2aWNlczsKCm5hbWVzcGFjZSBWaWFQcm94eSB7CiAgICBbQ29tSW1wb3J0LCBHdWlkKCIyRTk0MTE0MS03Rjk3LTQ3NTYtQkExRC05REVDREU4OTRBM0QiKSwKICAgICBJbnRlcmZhY2VUeXBlKENvbUludGVyZmFjZVR5cGUuSW50ZXJmYWNlSXNJVW5rbm93bildCiAgICBpbnRlcmZhY2UgSUFjdGl2YXRlIHsKICAgICAgICBbUHJlc2VydmVTaWddIGludCBBY3RpdmF0ZUFwcGxpY2F0aW9uKAogICAgICAgICAgICBbTWFyc2hhbEFzKFVubWFuYWdlZFR5cGUuTFBXU3RyKV0gc3RyaW5nIGFwcCwKICAgICAgICAgICAgW01hcnNoYWxBcyhVbm1hbmFnZWRUeXBlLkxQV1N0cildIHN0cmluZyBhcmdzLCB1aW50IGZsYWdzLCBvdXQgdWludCBwaWQpOwogICAgfQogICAgcHVibGljIHNlYWxlZCBjbGFzcyBCcmlkZ2UgOiBJRGlzcG9zYWJsZSB7CiAgICAgICAgcHVibGljIHN0YXRpYyB1aW50IExhdW5jaChzdHJpbmcgYXBwLCBzdHJpbmcgYXJncykgewogICAgICAgICAgICBvYmplY3Qgb2JqID0gQWN0aXZhdG9yLkNyZWF0ZUluc3RhbmNlKFR5cGUuR2V0VHlwZUZyb21DTFNJRCgKICAgICAgICAgICAgICAgIG5ldyBHdWlkKCI0NUJBMTI3RC0xMEE4LTQ2RUEtOEFCNy01NkVBOTA3ODk0M0MiKSkpOwogICAgICAgICAgICB0cnkgewogICAgICAgICAgICAgICAgdWludCBwaWQ7CiAgICAgICAgICAgICAgICBNYXJzaGFsLlRocm93RXhjZXB0aW9uRm9ySFIoKChJQWN0aXZhdGUpb2JqKS5BY3RpdmF0ZUFwcGxpY2F0aW9uKGFwcCxhcmdzLDAsb3V0IHBpZCkpOwogICAgICAgICAgICAgICAgcmV0dXJuIHBpZDsKICAgICAgICAgICAgfSBmaW5hbGx5IHsgTWFyc2hhbC5SZWxlYXNlQ29tT2JqZWN0KG9iaik7IH0KICAgICAgICB9CiAgICAgICAgcmVhZG9ubHkgSVBFbmRQb2ludCBlbmRwb2ludDsKICAgICAgICByZWFkb25seSBzdHJpbmcgcHJvdG9jb2w7CiAgICAgICAgcmVhZG9ubHkgYnl0ZVtdIGNyZWRlbnRpYWxzOwogICAgICAgIHJlYWRvbmx5IFRjcExpc3RlbmVyIGxpc3RlbmVyOwogICAgICAgIHJlYWRvbmx5IFNlbWFwaG9yZVNsaW0gc2xvdHMgPSBuZXcgU2VtYXBob3JlU2xpbSg5Nik7CiAgICAgICAgcmVhZG9ubHkgb2JqZWN0IGdhdGUgPSBuZXcgb2JqZWN0KCk7CiAgICAgICAgcmVhZG9ubHkgU3lzdGVtLkNvbGxlY3Rpb25zLkdlbmVyaWMuSGFzaFNldDxUY3BDbGllbnQ+IHNvY2tldHMgPQogICAgICAgICAgICBuZXcgU3lzdGVtLkNvbGxlY3Rpb25zLkdlbmVyaWMuSGFzaFNldDxUY3BDbGllbnQ+KCk7CiAgICAgICAgcmVhZG9ubHkgVGltZXIgZGVhZGxpbmU7CiAgICAgICAgbG9uZyBleHBpcmVzOwogICAgICAgIHZvbGF0aWxlIGJvb2wgdmVyaWZpZWQ7CiAgICAgICAgdm9sYXRpbGUgYm9vbCBjbG9zZWQ7CiAgICAgICAgcHVibGljIGJvb2wgQ2xvc2VkIHtnZXQge3JldHVybiBjbG9zZWQ7fX0KICAgICAgICBwdWJsaWMgaW50IFR1bm5lbHM7CiAgICAgICAgcHVibGljIHZvbGF0aWxlIGludCBMYXN0U3RhdHVzOwogICAgICAgIHB1YmxpYyBpbnQgUG9ydCB7IGdldCB7IHJldHVybiAoKElQRW5kUG9pbnQpbGlzdGVuZXIuTG9jYWxFbmRwb2ludCkuUG9ydDsgfSB9CiAgICAgICAgcHVibGljIEJyaWRnZShzdHJpbmcgaXAsaW50IHBvcnQsc3RyaW5nIHVzZXIsc3RyaW5nIHBhc3N3b3JkLGludCBsb2NhbCxzdHJpbmcgc2NoZW1lLGJvb2wgZ3VhcmRlZCkgewogICAgICAgICAgICBwcm90b2NvbD1zY2hlbWUuVG9Mb3dlckludmFyaWFudCgpOwogICAgICAgICAgICBpZihwcm90b2NvbCE9Imh0dHAiICYmIHByb3RvY29sIT0iaHR0cHMiICYmIHByb3RvY29sIT0ic29ja3M1IikKICAgICAgICAgICAgICAgIHRocm93IG5ldyBBcmd1bWVudEV4Y2VwdGlvbigiVW5zdXBwb3J0ZWQgcHJveHkgcHJvdG9jb2wiKTsKICAgICAgICAgICAgZW5kcG9pbnQgPSBuZXcgSVBFbmRQb2ludChJUEFkZHJlc3MuUGFyc2UoaXApLHBvcnQpOwogICAgICAgICAgICBpZighU3RyaW5nLklzTnVsbE9yRW1wdHkodXNlcikpIHsKICAgICAgICAgICAgICAgIGNyZWRlbnRpYWxzPXByb3RvY29sPT0ic29ja3M1IiA/IFNvY2tzQ3JlZGVudGlhbHModXNlcixwYXNzd29yZCkgOgogICAgICAgICAgICAgICAgICAgIEVuY29kaW5nLkFTQ0lJLkdldEJ5dGVzKCJQcm94eS1BdXRob3JpemF0aW9uOiBCYXNpYyAiICsKICAgICAgICAgICAgICAgICAgICAgICAgQ29udmVydC5Ub0Jhc2U2NFN0cmluZyhFbmNvZGluZy5VVEY4LkdldEJ5dGVzKHVzZXIrIjoiK3Bhc3N3b3JkKSkgKyAiXHJcbiIpOwogICAgICAgICAgICB9CiAgICAgICAgICAgIGxpc3RlbmVyID0gbmV3IFRjcExpc3RlbmVyKElQQWRkcmVzcy5Mb29wYmFjayxsb2NhbCk7CiAgICAgICAgICAgIGxpc3RlbmVyLkV4Y2x1c2l2ZUFkZHJlc3NVc2UgPSB0cnVlOwogICAgICAgICAgICB2ZXJpZmllZD0hZ3VhcmRlZDsKICAgICAgICAgICAgaWYoZ3VhcmRlZCkgZGVhZGxpbmU9bmV3IFRpbWVyKENoZWNrRGVhZGxpbmUsbnVsbCxUaW1lb3V0LkluZmluaXRlLFRpbWVvdXQuSW5maW5pdGUpOwogICAgICAgICAgICBsaXN0ZW5lci5TdGFydCgpOwogICAgICAgICAgICBsaXN0ZW5lci5CZWdpbkFjY2VwdFRjcENsaWVudChBY2NlcHQsbnVsbCk7CiAgICAgICAgfQogICAgICAgIHB1YmxpYyB2b2lkIFJlbmV3KGludCBzZWNvbmRzKSB7CiAgICAgICAgICAgIGxvY2soZ2F0ZSkgewogICAgICAgICAgICAgICAgaWYoY2xvc2VkIHx8IGRlYWRsaW5lPT1udWxsIHx8IHNlY29uZHM8MSB8fCBzZWNvbmRzPjUwKSB0aHJvdyBuZXcgSW52YWxpZE9wZXJhdGlvbkV4Y2VwdGlvbigpOwogICAgICAgICAgICAgICAgZXhwaXJlcz1EYXRlVGltZS5VdGNOb3cuQWRkU2Vjb25kcyhzZWNvbmRzKS5UaWNrczsKICAgICAgICAgICAgICAgIHZlcmlmaWVkPXRydWU7CiAgICAgICAgICAgICAgICBkZWFkbGluZS5DaGFuZ2Uoc2Vjb25kcyoxMDAwLFRpbWVvdXQuSW5maW5pdGUpOwogICAgICAgICAgICB9CiAgICAgICAgfQogICAgICAgIHZvaWQgQ2hlY2tEZWFkbGluZShvYmplY3Qgc3RhdGUpIHsKICAgICAgICAgICAgbG9jayhnYXRlKSB7CiAgICAgICAgICAgICAgICBpZihjbG9zZWQpIHJldHVybjsKICAgICAgICAgICAgICAgIGxvbmcgcmVtYWluaW5nPShleHBpcmVzLURhdGVUaW1lLlV0Y05vdy5UaWNrcykvVGltZVNwYW4uVGlja3NQZXJNaWxsaXNlY29uZDsKICAgICAgICAgICAgICAgIGlmKHJlbWFpbmluZzw9MCkgRGlzcG9zZSgpOwogICAgICAgICAgICAgICAgZWxzZSBkZWFkbGluZS5DaGFuZ2UoKGludClNYXRoLk1pbihyZW1haW5pbmcsNTAwMDBMKSxUaW1lb3V0LkluZmluaXRlKTsKICAgICAgICAgICAgfQogICAgICAgIH0KICAgICAgICBib29sIFRyYWNrKFRjcENsaWVudCBzb2NrZXQpIHsKICAgICAgICAgICAgbG9jayhnYXRlKSB7CiAgICAgICAgICAgICAgICBpZihjbG9zZWQgfHwgKHZlcmlmaWVkICYmIGRlYWRsaW5lIT1udWxsICYmIERhdGVUaW1lLlV0Y05vdy5UaWNrcz49ZXhwaXJlcykpIHJldHVybiBmYWxzZTsKICAgICAgICAgICAgICAgIHNvY2tldHMuQWRkKHNvY2tldCk7CiAgICAgICAgICAgICAgICByZXR1cm4gdHJ1ZTsKICAgICAgICAgICAgfQogICAgICAgIH0KICAgICAgICBwdWJsaWMgdm9pZCBEaXNwb3NlKCkgewogICAgICAgICAgICBsb2NrKGdhdGUpIHsKICAgICAgICAgICAgICAgIGlmKGNsb3NlZCkgcmV0dXJuOwogICAgICAgICAgICAgICAgY2xvc2VkPXRydWU7CiAgICAgICAgICAgICAgICBpZihkZWFkbGluZSE9bnVsbCkgZGVhZGxpbmUuRGlzcG9zZSgpOwogICAgICAgICAgICAgICAgbGlzdGVuZXIuU3RvcCgpOwogICAgICAgICAgICAgICAgZm9yZWFjaCh2YXIgc29ja2V0IGluIHNvY2tldHMpIHRyeSB7c29ja2V0LkNsb3NlKCk7fSBjYXRjaCB7fQogICAgICAgICAgICAgICAgc29ja2V0cy5DbGVhcigpOwogICAgICAgICAgICB9CiAgICAgICAgfQogICAgICAgIHZvaWQgQWNjZXB0KElBc3luY1Jlc3VsdCBhcikgewogICAgICAgICAgICBUY3BDbGllbnQgY2xpZW50ID0gbnVsbDsKICAgICAgICAgICAgdHJ5IHsKICAgICAgICAgICAgICAgIGNsaWVudCA9IGxpc3RlbmVyLkVuZEFjY2VwdFRjcENsaWVudChhcik7CiAgICAgICAgICAgICAgICBsaXN0ZW5lci5CZWdpbkFjY2VwdFRjcENsaWVudChBY2NlcHQsbnVsbCk7CiAgICAgICAgICAgICAgICBpZiAoIXNsb3RzLldhaXQoMCkpIHsgY2xpZW50LkNsb3NlKCk7IHJldHVybjsgfQogICAgICAgICAgICAgICAgU2VydmUoY2xpZW50KTsKICAgICAgICAgICAgfSBjYXRjaCB7IGlmIChjbGllbnQgIT0gbnVsbCkgY2xpZW50LkNsb3NlKCk7IH0KICAgICAgICB9CiAgICAgICAgLy8gUGFyc2UgaGVhZGVycyBpbiBibG9ja3MuIEEgVENQIHJlYWQgbWF5IGluY2x1ZGUgdGhlIGZpcnN0IFRMUyByZWNvcmQuCiAgICAgICAgc3RhdGljIHN0cmluZyBGaXJzdExpbmUoU3RyZWFtIHN0cmVhbSwgb3V0IEFycmF5U2VnbWVudDxieXRlPiB0YWlsKSB7CiAgICAgICAgICAgIGJ5dGVbXSBidWY9bmV3IGJ5dGVbMjA0OF07CiAgICAgICAgICAgIGludCB1c2VkPTAsIGZpcnN0PS0xOwogICAgICAgICAgICB3aGlsZSh1c2VkPDE2Mzg0KSB7CiAgICAgICAgICAgICAgICBpZih1c2VkPT1idWYuTGVuZ3RoKSBBcnJheS5SZXNpemUocmVmIGJ1ZixidWYuTGVuZ3RoKjIpOwogICAgICAgICAgICAgICAgaW50IGNvdW50PXN0cmVhbS5SZWFkKGJ1Zix1c2VkLGJ1Zi5MZW5ndGgtdXNlZCk7CiAgICAgICAgICAgICAgICBpZihjb3VudD09MCkgYnJlYWs7CiAgICAgICAgICAgICAgICBpbnQgZW5kPXVzZWQrY291bnQ7CiAgICAgICAgICAgICAgICBmb3IoaW50IGk9dXNlZDtpPGVuZDtpKyspIHsKICAgICAgICAgICAgICAgICAgICBpZihmaXJzdDwwICYmIGJ1ZltpXT09MTMpIGZpcnN0PWk7CiAgICAgICAgICAgICAgICAgICAgaWYoaT49MyAmJiBidWZbaV09PTEwICYmIGJ1ZltpLTFdPT0xMyAmJiBidWZbaS0yXT09MTAgJiYgYnVmW2ktM109PTEzKSB7CiAgICAgICAgICAgICAgICAgICAgICAgIHRhaWw9bmV3IEFycmF5U2VnbWVudDxieXRlPihidWYsaSsxLGVuZC1pLTEpOwogICAgICAgICAgICAgICAgICAgICAgICByZXR1cm4gRW5jb2RpbmcuQVNDSUkuR2V0U3RyaW5nKGJ1ZiwwLGZpcnN0KTsKICAgICAgICAgICAgICAgICAgICB9CiAgICAgICAgICAgICAgICB9CiAgICAgICAgICAgICAgICB1c2VkPWVuZDsKICAgICAgICAgICAgfQogICAgICAgICAgICB0aHJvdyBuZXcgSW52YWxpZERhdGFFeGNlcHRpb24oKTsKICAgICAgICB9CiAgICAgICAgc3RhdGljIHZvaWQgU2VuZChTdHJlYW0gc3RyZWFtLHN0cmluZyBtZXNzYWdlKSB7CiAgICAgICAgICAgIGJ5dGVbXSBiPUVuY29kaW5nLkFTQ0lJLkdldEJ5dGVzKG1lc3NhZ2UpOwogICAgICAgICAgICBzdHJlYW0uV3JpdGUoYiwwLGIuTGVuZ3RoKTsKICAgICAgICB9CiAgICAgICAgc3RhdGljIGJ5dGVbXSBTb2Nrc0NyZWRlbnRpYWxzKHN0cmluZyB1c2VyLHN0cmluZyBwYXNzd29yZCkgewogICAgICAgICAgICBieXRlW10gdT1FbmNvZGluZy5VVEY4LkdldEJ5dGVzKHVzZXIpLCBwPUVuY29kaW5nLlVURjguR2V0Qnl0ZXMocGFzc3dvcmQpOwogICAgICAgICAgICBpZih1Lkxlbmd0aD4yNTUgfHwgcC5MZW5ndGg8MSB8fCBwLkxlbmd0aD4yNTUpIHRocm93IG5ldyBBcmd1bWVudEV4Y2VwdGlvbigiU09DS1M1IGNyZWRlbnRpYWxzIG11c3QgYmUgMS0yNTUgYnl0ZXMiKTsKICAgICAgICAgICAgYnl0ZVtdIHBhY2tldD1uZXcgYnl0ZVszK3UuTGVuZ3RoK3AuTGVuZ3RoXTsKICAgICAgICAgICAgcGFja2V0WzBdPTE7CiAgICAgICAgICAgIHBhY2tldFsxXT0oYnl0ZSl1Lkxlbmd0aDsKICAgICAgICAgICAgdS5Db3B5VG8ocGFja2V0LDIpOwogICAgICAgICAgICBwYWNrZXRbMit1Lkxlbmd0aF09KGJ5dGUpcC5MZW5ndGg7CiAgICAgICAgICAgIHAuQ29weVRvKHBhY2tldCwzK3UuTGVuZ3RoKTsKICAgICAgICAgICAgcmV0dXJuIHBhY2tldDsKICAgICAgICB9CiAgICAgICAgc3RhdGljIGJ5dGVbXSBSZWFkRXhhY3QoU3RyZWFtIHMsaW50IGNvdW50KSB7CiAgICAgICAgICAgIGJ5dGVbXSBkYXRhPW5ldyBieXRlW2NvdW50XTsKICAgICAgICAgICAgZm9yKGludCBwb3M9MDtwb3M8Y291bnQ7KSB7CiAgICAgICAgICAgICAgICBpbnQgbj1zLlJlYWQoZGF0YSxwb3MsY291bnQtcG9zKTsKICAgICAgICAgICAgICAgIGlmKG49PTApIHRocm93IG5ldyBFbmRPZlN0cmVhbUV4Y2VwdGlvbigpOwogICAgICAgICAgICAgICAgcG9zKz1uOwogICAgICAgICAgICB9CiAgICAgICAgICAgIHJldHVybiBkYXRhOwogICAgICAgIH0KICAgICAgICB2b2lkIEZhaWwoaW50IHN0YXR1cykgewogICAgICAgICAgICBMYXN0U3RhdHVzPXN0YXR1czsKICAgICAgICAgICAgdGhyb3cgbmV3IEludmFsaWREYXRhRXhjZXB0aW9uKCk7CiAgICAgICAgfQogICAgICAgIC8vIFJGQyAxOTI4IENPTk5FQ1Qgb25seS4gTmV2ZXIgcmVzb2x2ZSBhIGRlc3RpbmF0aW9uIGhvc3RuYW1lIG9uIHRoaXMgY29tcHV0ZXIuCiAgICAgICAgdm9pZCBPcGVuU29ja3MoU3RyZWFtIHMsc3RyaW5nIGhvc3QsaW50IHBvcnQpIHsKICAgICAgICAgICAgYnl0ZSBtZXRob2Q9KGJ5dGUpKGNyZWRlbnRpYWxzPT1udWxsID8gMCA6IDIpOwogICAgICAgICAgICBzLldyaXRlKG5ldyBieXRlW117NSwxLG1ldGhvZH0sMCwzKTsKICAgICAgICAgICAgdmFyIGdyZWV0aW5nPVJlYWRFeGFjdChzLDIpOwogICAgICAgICAgICBpZihncmVldGluZ1swXSE9NSkgRmFpbCgtMTApOwogICAgICAgICAgICBpZihncmVldGluZ1sxXSE9bWV0aG9kKSBGYWlsKC0xMSk7CiAgICAgICAgICAgIGlmKGNyZWRlbnRpYWxzIT1udWxsKSB7CiAgICAgICAgICAgICAgICBzLldyaXRlKGNyZWRlbnRpYWxzLDAsY3JlZGVudGlhbHMuTGVuZ3RoKTsKICAgICAgICAgICAgICAgIHZhciBhdXRoPVJlYWRFeGFjdChzLDIpOwogICAgICAgICAgICAgICAgaWYoYXV0aFswXSE9MSB8fCBhdXRoWzFdIT0wKSBGYWlsKC0xMik7CiAgICAgICAgICAgIH0KICAgICAgICAgICAgSVBBZGRyZXNzIGlwOwogICAgICAgICAgICB1c2luZyh2YXIgcmVxdWVzdD1uZXcgTWVtb3J5U3RyZWFtKCkpIHsKICAgICAgICAgICAgICAgIHJlcXVlc3QuV3JpdGUobmV3IGJ5dGVbXXs1LDEsMH0sMCwzKTsKICAgICAgICAgICAgICAgIGlmKElQQWRkcmVzcy5UcnlQYXJzZShob3N0LG91dCBpcCkpIHsKICAgICAgICAgICAgICAgICAgICBieXRlW10gYWRkcmVzcz1pcC5HZXRBZGRyZXNzQnl0ZXMoKTsKICAgICAgICAgICAgICAgICAgICByZXF1ZXN0LldyaXRlQnl0ZSgoYnl0ZSkoYWRkcmVzcy5MZW5ndGg9PTQgPyAxIDogNCkpOwogICAgICAgICAgICAgICAgICAgIHJlcXVlc3QuV3JpdGUoYWRkcmVzcywwLGFkZHJlc3MuTGVuZ3RoKTsKICAgICAgICAgICAgICAgIH0gZWxzZSB7CiAgICAgICAgICAgICAgICAgICAgYnl0ZVtdIGRvbWFpbj1FbmNvZGluZy5BU0NJSS5HZXRCeXRlcyhob3N0KTsKICAgICAgICAgICAgICAgICAgICBpZihkb21haW4uTGVuZ3RoPT0wIHx8IGRvbWFpbi5MZW5ndGg+MjU1KSBGYWlsKC0xMCk7CiAgICAgICAgICAgICAgICAgICAgcmVxdWVzdC5Xcml0ZUJ5dGUoMyk7CiAgICAgICAgICAgICAgICAgICAgcmVxdWVzdC5Xcml0ZUJ5dGUoKGJ5dGUpZG9tYWluLkxlbmd0aCk7CiAgICAgICAgICAgICAgICAgICAgcmVxdWVzdC5Xcml0ZShkb21haW4sMCxkb21haW4uTGVuZ3RoKTsKICAgICAgICAgICAgICAgIH0KICAgICAgICAgICAgICAgIHJlcXVlc3QuV3JpdGVCeXRlKChieXRlKShwb3J0Pj44KSk7CiAgICAgICAgICAgICAgICByZXF1ZXN0LldyaXRlQnl0ZSgoYnl0ZSkocG9ydCYyNTUpKTsKICAgICAgICAgICAgICAgIHJlcXVlc3QuV3JpdGVUbyhzKTsKICAgICAgICAgICAgfQogICAgICAgICAgICB2YXIgcmVwbHk9UmVhZEV4YWN0KHMsNCk7CiAgICAgICAgICAgIGlmKHJlcGx5WzBdIT01IHx8IHJlcGx5WzJdIT0wKSBGYWlsKC0xMCk7CiAgICAgICAgICAgIGlmKHJlcGx5WzFdIT0wKSBGYWlsKC0xMDAtcmVwbHlbMV0pOwogICAgICAgICAgICBpbnQgc2l6ZT1yZXBseVszXT09MSA/IDQgOiByZXBseVszXT09NCA/IDE2IDogcmVwbHlbM109PTMgPyBSZWFkRXhhY3QocywxKVswXSA6IDA7CiAgICAgICAgICAgIGlmKHNpemU9PTApIEZhaWwoLTEwKTsKICAgICAgICAgICAgUmVhZEV4YWN0KHMsc2l6ZSsyKTsKICAgICAgICAgICAgTGFzdFN0YXR1cz0yMDA7CiAgICAgICAgfQogICAgICAgIFN0cmVhbSBPcGVuVHVubmVsKFN0cmVhbSByZW1vdGUsc3RyaW5nIGF1dGhvcml0eSxpbnQgc2VwYXJhdG9yLGludCBwb3J0LG91dCBBcnJheVNlZ21lbnQ8Ynl0ZT4gdGFpbCkgewogICAgICAgICAgICB0YWlsPWRlZmF1bHQoQXJyYXlTZWdtZW50PGJ5dGU+KTsKICAgICAgICAgICAgaWYocHJvdG9jb2w9PSJzb2NrczUiKSB7CiAgICAgICAgICAgICAgICBPcGVuU29ja3MocmVtb3RlLGF1dGhvcml0eS5TdWJzdHJpbmcoMCxzZXBhcmF0b3IpLlRyaW0oJ1snLCddJykscG9ydCk7CiAgICAgICAgICAgICAgICByZXR1cm4gcmVtb3RlOwogICAgICAgICAgICB9CiAgICAgICAgICAgIGlmKHByb3RvY29sPT0iaHR0cHMiKSB7CiAgICAgICAgICAgICAgICB2YXIgc2VjdXJlPW5ldyBTeXN0ZW0uTmV0LlNlY3VyaXR5LlNzbFN0cmVhbShyZW1vdGUsZmFsc2UpOwogICAgICAgICAgICAgICAgc2VjdXJlLkF1dGhlbnRpY2F0ZUFzQ2xpZW50KGVuZHBvaW50LkFkZHJlc3MuVG9TdHJpbmcoKSk7CiAgICAgICAgICAgICAgICByZW1vdGU9c2VjdXJlOwogICAgICAgICAgICB9CiAgICAgICAgICAgIFNlbmQocmVtb3RlLCJDT05ORUNUICIrYXV0aG9yaXR5KyIgSFRUUC8xLjFcclxuSG9zdDogIithdXRob3JpdHkrIlxyXG4iKTsKICAgICAgICAgICAgaWYoY3JlZGVudGlhbHMhPW51bGwpIHJlbW90ZS5Xcml0ZShjcmVkZW50aWFscywwLGNyZWRlbnRpYWxzLkxlbmd0aCk7CiAgICAgICAgICAgIFNlbmQocmVtb3RlLCJcclxuIik7CiAgICAgICAgICAgIHN0cmluZ1tdIHJlc3BvbnNlPUZpcnN0TGluZShyZW1vdGUsb3V0IHRhaWwpLlNwbGl0KCcgJyk7CiAgICAgICAgICAgIGludCBzdGF0dXM9aW50LlBhcnNlKHJlc3BvbnNlWzFdKTsKICAgICAgICAgICAgTGFzdFN0YXR1cz1zdGF0dXM7CiAgICAgICAgICAgIGlmKHN0YXR1czwyMDAgfHwgc3RhdHVzPj0zMDApIHRocm93IG5ldyBJT0V4Y2VwdGlvbigpOwogICAgICAgICAgICByZXR1cm4gcmVtb3RlOwogICAgICAgIH0KICAgICAgICBhc3luYyB2b2lkIFNlcnZlKFRjcENsaWVudCBjbGllbnQpIHsKICAgICAgICAgICAgYm9vbCBvcGVuZWQ9ZmFsc2U7CiAgICAgICAgICAgIFRjcENsaWVudCB0cmFja2VkPW51bGw7CiAgICAgICAgICAgIHRyeSB7CiAgICAgICAgICAgICAgICBpZighVHJhY2soY2xpZW50KSkgcmV0dXJuOwogICAgICAgICAgICAgICAgY2xpZW50LlJlY2VpdmVUaW1lb3V0PTEwMDAwOwogICAgICAgICAgICAgICAgTmV0d29ya1N0cmVhbSBsb2NhbD1jbGllbnQuR2V0U3RyZWFtKCk7CiAgICAgICAgICAgICAgICBBcnJheVNlZ21lbnQ8Ynl0ZT4gcmVxdWVzdFRhaWwsIHJlc3BvbnNlVGFpbDsKICAgICAgICAgICAgICAgIHN0cmluZ1tdIHJlcXVlc3Q9Rmlyc3RMaW5lKGxvY2FsLG91dCByZXF1ZXN0VGFpbCkuU3BsaXQoJyAnKTsKICAgICAgICAgICAgICAgIGlmKHJlcXVlc3QuTGVuZ3RoIT0zIHx8IHJlcXVlc3RbMF0hPSJDT05ORUNUIikgewogICAgICAgICAgICAgICAgICAgIFNlbmQobG9jYWwsIkhUVFAvMS4xIDQwNSBNZXRob2QgTm90IEFsbG93ZWRcclxuQ29ubmVjdGlvbjogY2xvc2VcclxuXHJcbiIpOwogICAgICAgICAgICAgICAgICAgIHJldHVybjsKICAgICAgICAgICAgICAgIH0KICAgICAgICAgICAgICAgIHN0cmluZyBhdXRob3JpdHk9cmVxdWVzdFsxXTsKICAgICAgICAgICAgICAgIGlmKCF2ZXJpZmllZCAmJiBhdXRob3JpdHkhPSJ3d3cuY2xvdWRmbGFyZS5jb206NDQzIikgcmV0dXJuOwogICAgICAgICAgICAgICAgaWYoIVN5c3RlbS5UZXh0LlJlZ3VsYXJFeHByZXNzaW9ucy5SZWdleC5Jc01hdGNoKGF1dGhvcml0eSwKICAgICAgICAgICAgICAgICAgICBAIlxBKD86W0EtWmEtejAtOS5fLV0rfFxbWzAtOUEtRmEtZjpdK1xdKTpbMC05XXsxLDV9XHoiKSkgcmV0dXJuOwogICAgICAgICAgICAgICAgaW50IHNlcGFyYXRvcj1hdXRob3JpdHkuTGFzdEluZGV4T2YoJzonKTsKICAgICAgICAgICAgICAgIGludCBwb3J0PWludC5QYXJzZShhdXRob3JpdHkuU3Vic3RyaW5nKHNlcGFyYXRvcisxKSk7CiAgICAgICAgICAgICAgICBpZihwb3J0PDEgfHwgcG9ydD42NTUzNSkgcmV0dXJuOwogICAgICAgICAgICAgICAgdXNpbmcodmFyIHVwc3RyZWFtPW5ldyBUY3BDbGllbnQoZW5kcG9pbnQuQWRkcmVzc0ZhbWlseSkpIHsKICAgICAgICAgICAgICAgICAgICB0cmFja2VkPXVwc3RyZWFtOwogICAgICAgICAgICAgICAgICAgIGlmKCFUcmFjayh1cHN0cmVhbSkpIHJldHVybjsKICAgICAgICAgICAgICAgICAgICB2YXIgZGlhbD11cHN0cmVhbS5Db25uZWN0QXN5bmMoZW5kcG9pbnQuQWRkcmVzcyxlbmRwb2ludC5Qb3J0KTsKICAgICAgICAgICAgICAgICAgICBpZihhd2FpdCBUYXNrLldoZW5BbnkoZGlhbCxUYXNrLkRlbGF5KDkwMDApKSE9ZGlhbCkgdGhyb3cgbmV3IFRpbWVvdXRFeGNlcHRpb24oKTsKICAgICAgICAgICAgICAgICAgICBhd2FpdCBkaWFsOwogICAgICAgICAgICAgICAgICAgIHVwc3RyZWFtLlJlY2VpdmVUaW1lb3V0PTEwMDAwOwogICAgICAgICAgICAgICAgICAgIFN0cmVhbSByZW1vdGU9T3BlblR1bm5lbCh1cHN0cmVhbS5HZXRTdHJlYW0oKSxhdXRob3JpdHksc2VwYXJhdG9yLHBvcnQsb3V0IHJlc3BvbnNlVGFpbCk7CiAgICAgICAgICAgICAgICAgICAgY2xpZW50LlJlY2VpdmVUaW1lb3V0PXVwc3RyZWFtLlJlY2VpdmVUaW1lb3V0PTA7CiAgICAgICAgICAgICAgICAgICAgU2VuZChsb2NhbCwiSFRUUC8xLjEgMjAwIENvbm5lY3Rpb24gRXN0YWJsaXNoZWRcclxuXHJcbiIpOwogICAgICAgICAgICAgICAgICAgIG9wZW5lZD10cnVlOwogICAgICAgICAgICAgICAgICAgIEludGVybG9ja2VkLkluY3JlbWVudChyZWYgVHVubmVscyk7CiAgICAgICAgICAgICAgICAgICAgaWYocmVzcG9uc2VUYWlsLkNvdW50IT0wKSBsb2NhbC5Xcml0ZShyZXNwb25zZVRhaWwuQXJyYXkscmVzcG9uc2VUYWlsLk9mZnNldCxyZXNwb25zZVRhaWwuQ291bnQpOwogICAgICAgICAgICAgICAgICAgIGlmKHJlcXVlc3RUYWlsLkNvdW50IT0wKSByZW1vdGUuV3JpdGUocmVxdWVzdFRhaWwuQXJyYXkscmVxdWVzdFRhaWwuT2Zmc2V0LHJlcXVlc3RUYWlsLkNvdW50KTsKICAgICAgICAgICAgICAgICAgICB2YXIgb3V0Ym91bmQ9bG9jYWwuQ29weVRvQXN5bmMocmVtb3RlKTsKICAgICAgICAgICAgICAgICAgICB2YXIgaW5ib3VuZD1yZW1vdGUuQ29weVRvQXN5bmMobG9jYWwpOwogICAgICAgICAgICAgICAgICAgIGF3YWl0IFRhc2suV2hlbkFueShvdXRib3VuZCxpbmJvdW5kKTsKICAgICAgICAgICAgICAgICAgICB1cHN0cmVhbS5DbG9zZSgpOwogICAgICAgICAgICAgICAgICAgIGNsaWVudC5DbG9zZSgpOwogICAgICAgICAgICAgICAgICAgIGF3YWl0IFRhc2suV2hlbkFsbChvdXRib3VuZCxpbmJvdW5kKTsKICAgICAgICAgICAgICAgIH0KICAgICAgICAgICAgfSBjYXRjaCAoRXhjZXB0aW9uIGVycm9yKSB7CiAgICAgICAgICAgICAgICBpZiAoIW9wZW5lZCAmJiBMYXN0U3RhdHVzID09IDApIHsKICAgICAgICAgICAgICAgICAgICBpZiAoZXJyb3IgaXMgU3lzdGVtLlNlY3VyaXR5LkF1dGhlbnRpY2F0aW9uLkF1dGhlbnRpY2F0aW9uRXhjZXB0aW9uKSBMYXN0U3RhdHVzPS0xOwogICAgICAgICAgICAgICAgICAgIGVsc2UgaWYgKGVycm9yIGlzIFRpbWVvdXRFeGNlcHRpb24pIExhc3RTdGF0dXM9LTI7CiAgICAgICAgICAgICAgICAgICAgZWxzZSBpZiAoZXJyb3IgaXMgU29ja2V0RXhjZXB0aW9uKSBMYXN0U3RhdHVzPS0zOwogICAgICAgICAgICAgICAgfQogICAgICAgICAgICAgICAgaWYoIW9wZW5lZCkgdHJ5IHsgU2VuZChjbGllbnQuR2V0U3RyZWFtKCksIkhUVFAvMS4xIDUwMiBCYWQgR2F0ZXdheVxyXG5Db25uZWN0aW9uOiBjbG9zZVxyXG5cclxuIik7IH0gY2F0Y2gge30KICAgICAgICAgICAgfSBmaW5hbGx5IHsKICAgICAgICAgICAgICAgIGxvY2soZ2F0ZSl7c29ja2V0cy5SZW1vdmUoY2xpZW50KTtpZih0cmFja2VkIT1udWxsKSBzb2NrZXRzLlJlbW92ZSh0cmFja2VkKTt9CiAgICAgICAgICAgICAgICBjbGllbnQuQ2xvc2UoKTsKICAgICAgICAgICAgICAgIHNsb3RzLlJlbGVhc2UoKTsKICAgICAgICAgICAgfQogICAgICAgIH0KICAgIH0KfQo='))) -Language CSharp


function Assert-Guard {
 $r=Get-NetFirewallRule -PolicyStore ActiveStore -Name CVP2-Guard-Family
 $raw=Get-ItemPropertyValue 'HKLM:\SYSTEM\CurrentControlSet\Services\SharedAccess\Parameters\FirewallPolicy\FirewallRules' 'CVP2-Guard-Family'
 $ranges=($r|Get-NetFirewallAddressFilter).RemoteAddress
 if($raw -notlike '*|PFN=Claude_pzs8sxrjxfjjc|*' -or $r.Enabled -ne 'True' -or $r.Action -ne 'Block' -or $r.Direction -ne 'Outbound' -or $r.Profile -ne 'Any' -or $r.EnforcementStatus -notcontains 'Enforced' -or
 (Compare-Object @('0.0.0.0-127.0.0.0','127.0.0.2-255.255.255.255','::/1','8000::/1') $ranges) -or
 (Get-NetFirewallProfile -PolicyStore ActiveStore | Where-Object Enabled -ne True)){throw (Msg 'Проверьте защиту Windows Firewall. Запуск отменён.' 'Check Windows Firewall. Launch cancelled.')}
}
function Invoke-RelayProbe {
 $before=$bridge.Tunnels
 $bridge.LastStatus=0
 $code=& "$env:SystemRoot\System32\curl.exe" -q -s -o NUL -w '%{http_code}' --noproxy 'no-bypass.invalid' --proxy "http://127.0.0.1:$port" --max-time 12 -I https://api.anthropic.com/ 2>$null
 return [pscustomobject]@{ExitCode=$LASTEXITCODE;Http="$code";Status=$bridge.LastStatus;Fresh=($bridge.Tunnels -gt $before)}
}
function Assert-Relay {
 foreach($pause in 0,2,5){
  if($pause){Start-Sleep -Seconds $pause}
  $clock=[Diagnostics.Stopwatch]::StartNew()
  $probeResult=Invoke-RelayProbe
  $clock.Stop()
  $status=$probeResult.Status
  # HEAD / at api.anthropic.com normally returns 404 without API credentials.
  if($probeResult.Fresh -and $probeResult.ExitCode -eq 0 -and $probeResult.Http -match '^(2\d\d|404|405)$'){
   if($Probe){Write-Output "DurationMs=$($clock.ElapsedMilliseconds)"}
   return
  }
  if($status -eq -10){$why=(Msg 'Некорректный ответ SOCKS5. Проверьте протокол и порт.' 'Invalid SOCKS5 response. Check protocol and port.');break}
  if($status -eq -11){$why=(Msg 'SOCKS5 не принял способ авторизации. Проверьте, нужен ли логин.' 'SOCKS5 rejected the authentication method. Check login requirements.');break}
  if($status -eq -12){$why=(Msg 'SOCKS5 отклонил логин или пароль. Проверьте их в пункте 2.' 'SOCKS5 rejected the username or password. Check option 2.');break}
  if($status -le -101){$why=(Msg "SOCKS5 отказал в подключении к api.anthropic.com (код $(-100-$status))." "SOCKS5 rejected api.anthropic.com (code $(-100-$status)).");break}
  if($status -eq 407){$why=(Msg 'Прокси отклонил логин или пароль (407). Проверьте их в пункте 2.' 'Proxy authentication failed (407). Check option 2.');break}
  if($status -eq -1 -or $probeResult.ExitCode -in 35,51,58,60,77){
   $why=(Msg 'Не удалось установить защищённое соединение TLS. Проверьте сертификат и тип прокси.' 'TLS connection failed. Check certificate and proxy type.');break
  }
  if($status -eq -2 -or $probeResult.ExitCode -eq 28){$why=(Msg 'Истекло время ожидания ответа. Проверьте доступность прокси.' 'Request timed out. Check the proxy.')}
  elseif($status -ge 300){$why=(Msg "Прокси отказал в подключении (HTTP $status). Проверьте доступ к api.anthropic.com." "Proxy refused the connection (HTTP $status). Check access to api.anthropic.com.")}
  elseif($probeResult.ExitCode -eq 0 -and $probeResult.Fresh){
   $why=(Msg "Проверка api.anthropic.com вернула HTTP $($probeResult.Http). Повторите позже." "api.anthropic.com returned HTTP $($probeResult.Http). Try again later.")
   if($probeResult.Http -in '403','429'){break}
  }else{$why=(Msg 'Нет соединения через прокси. Проверьте IP, порт и доступность сервера.' 'Proxy unreachable. Check IP, port and service availability.')}
 }
 Note "Проверка прокси не пройдена. $why"
 if($Probe){throw "CVP: $why"}
 throw ((Msg "Claude не запущен." "Claude did not start.") + [Environment]::NewLine + [Environment]::NewLine + $why)
}
function Start-Protected {
 Assert-Guard
 Assert-Country
 $pkg=if($script:initialPackage){$script:initialPackage}else{Get-ClaudeMsix}
 $script:initialPackage=$null
 if(!$pkg -or $pkg.Aumid -notlike 'Claude_pzs8sxrjxfjjc!*'){throw (Msg 'Неизвестная версия Claude Desktop' 'Unknown Claude Desktop version')}
 Assert-Relay
 if($bridge.Closed -or [datetime]::UtcNow -ge $script:nextLocation){Assert-Country}
 $id=[ViaProxy.Bridge]::Launch($pkg.Aumid,($flags -join ' '))
 Note "Запуск с прокси PID $id"
 # Wait only until the new process is visible, with a bounded startup grace period.
 for($attempt=0;$attempt -lt 12;$attempt++){
  Start-Sleep -Milliseconds 250
  if(@(Get-DesktopProcesses).Count){break}
 }
 if(!@(Get-DesktopProcesses).Count){throw (Msg "Claude завершился сразу после запуска. Проверьте совместимость параметров." "Claude exited immediately. Verify launch options.")}
 try{Start-UpdateCheck $port}catch{Note 'Update check unavailable.'}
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
if(!($cfg.ProxyHost -as [ipaddress])){throw (Msg "Нужен IP-адрес прокси. Локальное разрешение имени прокси запрещено." "Numeric proxy IP required. Local proxy name lookup is disabled.")}
$passwordForRelay=""
if($cfg.ProxyUser){$secret=ConvertTo-SecureString $cfg.ProxyPass
$cred=New-Object System.Management.Automation.PSCredential($cfg.ProxyUser,$secret); $passwordForRelay=$cred.GetNetworkCredential().Password}
if($CheckOnly){Assert-Guard;'Guard OK';return}
$new=$false
if($Probe){
 $port=0
}
$wake=New-Object Threading.EventWaitHandle($false,[Threading.EventResetMode]::AutoReset,$(if($Probe){"Local\CVP2-Probe-$PID"}else{"Local\CVP2-Wake"}),[ref]$new)
if(!$new){$null=$wake.Set();exit 0}
$bridge=[ViaProxy.Bridge]::new($cfg.ProxyHost,$cfg.ProxyPort,$cfg.ProxyUser,$passwordForRelay,$port,(Get-ProxyProtocol $cfg),(!$Probe))
$port=$bridge.Port
$passwordForRelay=$null
try {
 if($Probe){
  Assert-Guard
  if($Inspect){Inspect-Location}
  Assert-Relay
  'Proxy TLS OK'
  return
 }
 if(!@(Get-DesktopProcesses).Count){Start-Protected}else{Assert-Guard;Assert-Country}
 $stopIdle=[Threading.EventWaitHandle]::new($false,[Threading.EventResetMode]::AutoReset,'Local\CVP2-StopIdle')
 $lockSignal=[Threading.EventWaitHandle]::new($false,[Threading.EventResetMode]::AutoReset,'Local\CVP23-Lock')
 $signals=[Threading.WaitHandle[]]@($stopIdle,$wake,$lockSignal)
 $idle=0;$repairs=@();$ticks=0;$seen=0;$tracked=$null
 while($true){
 $signal=[Threading.WaitHandle]::WaitAny($signals,2000)
 if($signal -eq 2){
  $bridge.Dispose()
  throw (Msg 'Страна не подтверждена. Сеть Claude заблокирована.' 'Country not verified. Claude network locked.')
 }
 $manual=$signal -eq 1
 if($bridge.Closed -or [datetime]::UtcNow -ge $script:nextLocation){Assert-Country}
 $ticks++
 # Keep the verified process handle until exit. Audit all processes once per minute.
 if($tracked -and !$tracked.HasExited -and $ticks%30 -ne 0){continue}
 if($tracked){$tracked.Dispose();$tracked=$null}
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
 $tracked=$apps | Where-Object Id -eq $seen | Select-Object -First 1
 continue
 }
 $repairs=@($repairs|Where-Object {$_ -gt (Get-Date).AddMinutes(-5)})
 if($repairs.Count -ge 2){throw (Msg 'Повторные запуски без прокси. Автозапуск приостановлен.' 'Repeated launches without proxy. Automatic restart paused.')}
 $repairs+=Get-Date
 Note 'Обнаружен перезапуск без параметров прокси'
 $p=Get-Process -Id $m.ProcessId -ErrorAction SilentlyContinue
 if(!$p -or $p.Path -ne $m.ExecutablePath){continue}
 if($p.StartTime -lt (Get-Date).AddSeconds(-30) -and !(Ask (Msg 'Для работы через прокси нужно перезапустить Claude. Закрыть окно?' 'Claude needs to restart with proxy settings. Close its window?'))){return}
 $null=$p.CloseMainWindow()
 if(!$p.WaitForExit(5000)){
 Alert (Msg 'Выберите Quit в меню Claude у часов. После выхода Claude откроется через прокси.' 'Select Quit in the Claude tray menu. Claude will reopen through the proxy.') 'Information'
 if(!$p.WaitForExit(120000)){return}
 }
 Start-Sleep 2
 Start-Protected
 }
} finally {
 $bridge.Dispose()
 if($tracked){$tracked.Dispose()}
 if($stopIdle){$stopIdle.Dispose()}
 if($lockSignal){$lockSignal.Dispose()}
 $wake.Dispose()
}

'@
$files['firewall.ps1']=@'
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
# Only signed MSIX files are moved out of staging. This never starts an installer.
function Get-DesktopArchitecture {
 $cpu=if($env:PROCESSOR_ARCHITEW6432){$env:PROCESSOR_ARCHITEW6432}else{$env:PROCESSOR_ARCHITECTURE}
 # x64 PowerShell running under emulation on ARM reports AMD64.
 $native=Get-ItemPropertyValue 'HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager\Environment' PROCESSOR_ARCHITECTURE -ErrorAction SilentlyContinue
 if($native){$cpu=$native}
 switch($cpu){
  'AMD64'{return 'x64'}
  'ARM64'{return 'arm64'}
  default{throw (Msg 'Нужна Windows x64 или ARM64.' 'Requires Windows x64 or ARM64.')}
 }
}
function Assert-DesktopPackage([string]$path,[string]$arch){
 $signature=Get-AuthenticodeSignature -LiteralPath $path
 if($signature.Status -ne 'Valid' -or $signature.SignerCertificate.GetNameInfo('SimpleName',$false) -ne 'Anthropic, PBC'){
  throw (Msg 'Подпись Anthropic не подтверждена.' 'Anthropic signature verification failed.')
 }
 Add-Type -AssemblyName System.IO.Compression.FileSystem
 $zip=[IO.Compression.ZipFile]::OpenRead($path)
 try{
  $entry=$zip.GetEntry('AppxManifest.xml')
  if(!$entry -or $entry.Length -gt 2097152){throw 'MSIX manifest missing'}
  $reader=[IO.StreamReader]::new($entry.Open())
  try{$id=([xml]$reader.ReadToEnd()).Package.Identity}finally{$reader.Dispose()}
  if($id.Name -ne 'Claude' -or $id.ProcessorArchitecture -ne $arch -or $id.Publisher -notlike '*Anthropic, PBC*'){throw 'Unexpected Claude MSIX identity'}
  return ([version]$id.Version).ToString()
 }finally{$zip.Dispose()}
}
function Receive-DesktopPackage($arch,$path){
 $uri=[uri]"https://claude.ai/api/desktop/win32/$arch/msix/latest/redirect"
 for($hop=0;$hop -lt 5;$hop++){
  if($uri.Scheme -ne 'https' -or $uri.Host -notin 'claude.ai','downloads.claude.ai' -or !$uri.IsDefaultPort -or $uri.UserInfo){throw 'Unexpected download origin'}
  $req=[Net.HttpWebRequest]::Create($uri)
  $req.AllowAutoRedirect=$false
  $req.Timeout=30000
  $req.ReadWriteTimeout=60000
  $res=$req.GetResponse()
  try{
   if([int]$res.StatusCode -in 301,302,303,307,308){
    $uri=[uri]::new($uri,$res.Headers['Location'])
    continue
   }
   if([int]$res.StatusCode -ne 200 -or $res.ContentLength -gt 1GB){throw 'Unexpected MSIX response'}
   $inputStream=$res.GetResponseStream()
   $out=[IO.File]::Open($path,'CreateNew','Write','None')
   try{
    $buffer=New-Object byte[] 131072
    $refresh=[Diagnostics.Stopwatch]::StartNew()
    while(($count=$inputStream.Read($buffer,0,$buffer.Length)) -gt 0){
     if($out.Length+$count -gt 1GB){throw 'MSIX too large'}
     $out.Write($buffer,0,$count)
     if($refresh.ElapsedMilliseconds -ge 500){
      Write-Progress -Activity 'Claude Desktop' -Status "$([int]($out.Length/1MB)) MB"
      $refresh.Restart()
     }
    }
    if($res.ContentLength -ge 0 -and $res.ContentLength -ne $out.Length){throw 'Incomplete download'}
   }finally{$out.Dispose();Write-Progress -Activity 'Claude Desktop' -Completed}
   return
  }finally{$res.Dispose()}
 }
 throw 'Too many redirects'
}
function Save-Desktop {
 $arch=Get-DesktopArchitecture
 Section "Claude Desktop · Windows $arch · Anthropic"
 Say (Msg 'Загрузка последнего MSIX с claude.ai…' 'Downloading the latest MSIX from claude.ai…')
 $downloads=Join-Path ([Environment]::GetFolderPath('UserProfile')) Downloads
 $null=[IO.Directory]::CreateDirectory($downloads)
 $tmp=Join-Path $downloads ("cvp-"+[guid]::NewGuid().ToString('N')+'.msix')
 try{
  Receive-DesktopPackage $arch $tmp
  $ver=Assert-DesktopPackage $tmp $arch
  $dest=Join-Path $downloads "Claude-$ver-$arch.msix"
  if(Test-Path -LiteralPath $dest){
   if((Get-FileHash -LiteralPath $dest).Hash -ne (Get-FileHash -LiteralPath $tmp).Hash){throw 'Another file with this name exists'}
  }else{[IO.File]::Move($tmp,$dest)}
  Say (Msg 'Подпись Anthropic проверена.' 'Anthropic signature verified.') Green
  Say $dest
  Say (Msg 'Откройте MSIX для установки. Отключите запуск после установки.' 'Open the MSIX to install. Uncheck Launch when ready.')
 }catch{
  Say (Msg 'Загрузка не завершена. Официальный сайт: https://claude.com/download' 'Download failed. Official website: https://claude.com/download') Yellow
  throw
 }finally{if(Test-Path -LiteralPath $tmp){Remove-Item -LiteralPath $tmp -Force}}
}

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
  $link.Description='Claude via Proxy 3.0.0'
  $link.Save()
 }
}
function Setup([switch]$Check,[switch]$Configure,$RestoreConfig,[switch]$ReviewCountry){
 $pkg=Get-AppxPackage Claude | Where-Object PackageFamilyName -eq $family | Select-Object -First 1
 if(!$pkg){
  if(!$Check -and (Confirm-Change (Msg 'Claude Desktop не найден. Скачать с сайта Anthropic?' 'Claude Desktop is missing. Download from Anthropic?'))){Save-Desktop;return}
  throw (Msg 'Сначала установите Claude Desktop. Загрузка — [5].' 'Install Claude Desktop first. Download with [5].')
 }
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
  [IO.File]::WriteAllText("$stage\version.txt",'3.0.0')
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

$icon64=@'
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
'@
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
 Say '✳  Claude via Proxy                         3.0.0' Cyan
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

