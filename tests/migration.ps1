# Run the real installer in a disposable directory. No task, firewall, real profile or desktop changes.
$ErrorActionPreference='Stop'
$root=Split-Path $PSScriptRoot
$all=[IO.File]::ReadAllText("$root\install.ps1")
$body=$all.Substring(0,$all.IndexOf('if($DownloadDesktop)'))
$body=$body.Replace('$env:LOCALAPPDATA ClaudeViaProxy','$sandbox ClaudeViaProxy')
$body=$body.Replace("Join-Path ([Environment]::GetFolderPath("+'$folder)) ''Claude via Proxy.lnk''','Join-Path $sandbox "$folder.lnk"')
$body=$body.Replace('$result=& "$PSHOME\powershell.exe" -NoProfile -ExecutionPolicy Bypass -File "$stage\launch.ps1" @probeArgs', '$LASTEXITCODE=0;$result=@("DurationMs=100","Country=GB","ExitIP=192.0.2.1","Proxy TLS OK")')
if(!$body.Contains('$sandbox ClaudeViaProxy') -or $body.Contains('$env:LOCALAPPDATA ClaudeViaProxy') -or !$body.Contains('DurationMs=100')){throw 'Test isolation failed'}
$sandbox=Join-Path ([IO.Path]::GetTempPath()) ('cvp-migrate-'+[guid]::NewGuid().ToString('N'))
$null=New-Item $sandbox -ItemType Directory
. ([scriptblock]::Create($body))
function Get-AppxPackage {[pscustomobject]@{PackageFamilyName=$family}}
function Get-Command {[pscustomobject]@{Parameters=@{PackageFamilyName=1}}}
function Require-Idle {}
function Register-UpdateEvent {$events.Add('registered')}
function Set-LauncherFirewall {}
function Write-Links {}
function Say {}
function Section {}
function Read-Host {throw 'Unexpected prompt'}
$events=[Collections.Generic.List[string]]::new()
try{
 $null=New-Item $dir -ItemType Directory
 $sample=Convert-ProxyLine 'alpha:fake@192.0.2.1:8080'
 $other=Convert-ProxyLine 'socks5://other:example@203.0.113.12:1000'
 foreach($v in '3.0.0','3.0.2'){
  [IO.File]::WriteAllText("$dir\version.txt",$v)
  [IO.File]::WriteAllText($cfgPath,($sample|ConvertTo-Json))
  Setup
  if(!(Test-Components $dir) -or [IO.File]::ReadAllText($pinFile) -ne 'GB'){throw 'Migration failed'}
 }
 $time=(Get-Item "$dir\launch.ps1").LastWriteTimeUtc
 Setup -RestoreConfig $other
 if((Get-Item "$dir\launch.ps1").LastWriteTimeUtc -ne $time -or $events.Count -ne 2){throw 'Settings rewrote program'}
 if(([IO.File]::ReadAllText($cfgPath)|ConvertFrom-Json).ProxyHost -ne $other.ProxyHost){throw 'Profile not switched'}
 [IO.File]::WriteAllText("$dir\firewall.ps1",'broken')
 if(Test-Components $dir){throw 'Corruption missed'}
 Setup
 if(!(Test-Components $dir)){throw 'Failed repair'}
 '3.0.0 and 3.0.2 settings migration, switching without reinstall, component repair OK'
}finally{
 $path=(Resolve-Path -LiteralPath $sandbox).Path
 if($path -eq $sandbox -and (Split-Path $path -Leaf) -match '^cvp-migrate-[0-9a-f]{32}$'){
  Remove-Item -LiteralPath $path -Recurse -Force
 }
}
