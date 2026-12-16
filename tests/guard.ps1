# Windows PowerShell. All firewall operations and elevation are simulated.
$ErrorActionPreference='Stop'
$root=Split-Path $PSScriptRoot
$installer=[IO.File]::ReadAllText("$root\install.ps1")
$a=$installer.IndexOf('function Get-CvpTargets')
$z=$installer.IndexOf('function Assert-Guard')
$end=$installer.IndexOf('function Invoke-RelayProbe',$z)
. ([scriptblock]::Create($installer.Substring($a,$installer.IndexOf('$files[''launch.ps1'']',$a)-$a)))
. ([scriptblock]::Create($installer.Substring($z,$end-$z)))
. ([scriptblock]::Create([IO.File]::ReadAllText("$root\src\ui.ps1")))
$base="C:\Program Files\WindowsApps\Claude_1.2.3.4_x64__pzs8sxrjxfjjc"
$exe="$base\app\Claude.exe"
function Get-AppxPackage { [pscustomobject]@{Version='1.2.3.4';InstallLocation=$base;PackageFamilyName='Claude_pzs8sxrjxfjjc'} }
function Get-ChildItem { [pscustomobject]@{Name='Claude.exe';BaseName='Claude';FullName=$exe} }
function Get-NetFirewallProfile { 1..3|ForEach-Object {[pscustomobject]@{Enabled=$profilesOn}} }
function Get-NetFirewallRule {
 foreach($n in 'Family','Policy','1.2.3.4-Claude'){
  if($n -ne $missing){[pscustomobject]@{Name="CVP2-Guard-$n";PolicyStoreSourceType='GroupPolicy';Action='Block';Enabled='True';Direction='Outbound';Profile='Any';EnforcementStatus=@('Enforced')}}
 }
}
function Get-ItemPropertyValue {
 param($LiteralPath,$Name)
 $target=if($Name -like '*-Claude'){"App=$appPath"}else{'PFN=Claude_pzs8sxrjxfjjc'}
 "v2.33|Action=Block|Active=TRUE|Dir=Out|RA4=0.0.0.0-127.0.0.0|RA4=127.0.0.2-255.255.255.255|RA6=::/1|RA6=8000::/1|$target|"
}
function Note {}
function Start-Process {
 $script:requested++
 if($denied){throw 'cancelled'}
 if($apply){$script:missing=''}
 [pscustomobject]@{ExitCode=0}
}
$profilesOn=$true;$appPath=$exe;$requested=0
Assert-Guard
if($requested){throw 'Unexpected prompt'}
foreach($missing in 'Family','Policy','1.2.3.4-Claude'){
 if(Test-CvpGuard){throw 'Incomplete policy accepted'}
}
$missing='Family';$apply=$true
Assert-Guard
if($requested -ne 1 -or $missing){throw 'No automatic repair'}
Assert-Guard
if($requested -ne 1){throw 'Repeated elevation after repair'}
$missing='Family';$apply=$false
foreach($denied in $true,$false){
 $blocked=$false
 try{Assert-Guard}catch{$blocked=$true}
 if(!$blocked){throw 'Bypass after failed repair'}
}
$missing='';$appPath='C:\old\Claude.exe'
if(Test-CvpGuard){throw 'Accepted stale path'}
$appPath=$exe;$profilesOn=$false
if(Test-CvpGuard){throw 'Accepted disabled firewall'}
$src=[IO.File]::ReadAllText("$root\src\containment.ps1")
$a=$src.IndexOf('function Test-Flags')
. ([scriptblock]::Create($src.Substring($a,$src.IndexOf('function Stop-DirectTraffic')-$a)))
$flags=@('--proxy-server=http://127.0.0.1:8899','--proxy-bypass-list=<-loopback>','--disable-quic')
$valid=$flags -join ' '
if(!(Test-Flags $valid)){throw 'Valid proxy flags rejected'}
foreach($bad in 'claude.exe',"$valid --no-proxy-server","$valid --proxy-server=direct://",$valid.Replace('8899','88990'),$valid.Replace('<-loopback>','*')){
 if(Test-Flags $bad){throw 'Unsafe flags accepted'}
}
'Guard validation, automatic repair, cancellation and restart flags passed'
