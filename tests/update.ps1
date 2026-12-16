# Offline tests. Substitute only the network transport and use a disposable app directory.
$ErrorActionPreference='Stop'
$root=Split-Path $PSScriptRoot
. ([scriptblock]::Create([IO.File]::ReadAllText("$root\src\update.ps1")))
. ([scriptblock]::Create([IO.File]::ReadAllText("$root\src\transaction.ps1")))
$fixture="$root\install.ps1"
$hash=(Get-FileHash $fixture).Hash
$version=[regex]::Match([IO.File]::ReadAllText($fixture),"LauncherVersion='([0-9.]+)'").Groups[1].Value
$meta=[pscustomobject]@{draft=$false;prerelease=$false;immutable=$true;tag_name="v$version";assets=@(
 [pscustomobject]@{name='install.ps1';state='uploaded';digest="sha256:$hash"}
)}
function Check-Failure($action){
 $caught=$false
 try{& $action|Out-Null}catch{$caught=$true}
 if(!$caught){throw 'Expected rejection'}
}
foreach($flag in 'draft','prerelease'){
 $meta.$flag=$true
 Check-Failure {Get-StableRelease $meta '2.1.0'}
 $meta.$flag=$false
}
foreach($installed in $version,'999.0.0'){
 if(Get-StableRelease $meta $installed){throw 'Version regression'}
}
$meta.immutable=$false
Check-Failure {Get-StableRelease $meta '2.1.0'}
$meta.immutable=$true
$release=Get-StableRelease $meta '2.1.0'
$payload=Read-VerifiedLauncher $fixture $release
$release.Hash='0'*64
Check-Failure {Read-VerifiedLauncher $fixture $release}
function Request-ThroughRelay($RelayPort,$Url,$OutputFile){
 if($RelayPort -ne 8899){throw 'Wrong relay'}
 if($OutputFile){Copy-Item -LiteralPath $fixture -Destination $OutputFile}
 elseif($Url -like 'https://www.cloudflare.com/*'){"ip=203.0.113.1`nloc=GB"}
 else{$meta|ConvertTo-Json -Depth 5}
}
function Note($msg){}
if((Get-ExitLocation 8899) -notcontains 'Country=GB'){throw 'Location parsing'}
$AppDir=Join-Path ([IO.Path]::GetTempPath()) ('cvp-test-'+[guid]::NewGuid().ToString('N'))
$null=New-Item -Type Directory $AppDir
$LauncherVersion='2.1.0'
try{
 [IO.File]::WriteAllText("$AppDir\version.txt",$LauncherVersion)
 [IO.File]::WriteAllText("$AppDir\launch.ps1",'old')
 [IO.File]::WriteAllText("$AppDir\updates.off",'off')
 if(Test-UpdateDue){throw 'Opt-out ignored'}
 Remove-Item -LiteralPath "$AppDir\updates.off"
 $principal=[Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()
 if(!$principal.IsInRole('Administrator')){
  Invoke-LauncherUpdate 8899
  if([IO.File]::ReadAllText("$AppDir\launch.ps1") -cne $payload){throw 'Incomplete update'}
  if([IO.File]::ReadAllText("$AppDir\launch.previous.ps1") -ne 'old'){throw 'Backup missing'}
  if(Test-UpdateDue){throw 'Cooldown ignored'}
  'Atomic swap + backup + cooldown OK'
 }
 'Version, checksum, opt-out and country checks OK'
}finally{
 foreach($leaf in 'manifest.json','commit.lock','proxy.ico','firewall.ps1','version.txt','launch.ps1','launch.previous.ps1','updates.off','update-check.txt'){
  if(Test-Path "$AppDir\$leaf"){Remove-Item -LiteralPath "$AppDir\$leaf"}
 }
 [IO.Directory]::Delete($AppDir)
}
