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
