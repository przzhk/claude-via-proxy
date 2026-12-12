# No live downloads by default. An optional signed package can be supplied in CVP_TEST_MSIX.
$ErrorActionPreference='Stop'
$src=Join-Path (Split-Path $PSScriptRoot) src
foreach($leaf in 'desktop.ps1','ui.ps1'){
 . ([scriptblock]::Create([IO.File]::ReadAllText("$src\$leaf")))
}
$arch=Get-DesktopArchitecture
if($arch -notin 'x64','arm64'){throw 'Unsupported Windows architecture'}
if($env:CVP_TEST_MSIX){
 $version=Assert-DesktopPackage $env:CVP_TEST_MSIX $arch
 "Verified MSIX: $arch $version"
}
function Get-ItemPropertyValue {return $fake}
foreach($fake in 'AMD64','ARM64'){
 $want=if($fake -eq 'AMD64'){'x64'}else{'arm64'}
 if((Get-DesktopArchitecture) -ne $want){throw 'Architecture mismatch'}
}
$fake='x86'
$rejected=$false
try{$null=Get-DesktopArchitecture}catch{$rejected=$true}
if(!$rejected){throw 'x86 accepted'}
foreach($identity in 'invalid','wrong signer'){
 function Get-AuthenticodeSignature {
  if($identity -eq 'invalid'){return @{Status='NotSigned'}}
  $cert=New-Object psobject
  $cert|Add-Member -MemberType ScriptMethod -Name GetNameInfo -Value {'Untrusted vendor'}
  return @{Status='Valid';SignerCertificate=$cert}
 }
 $rejected=$false
 try{$null=Assert-DesktopPackage 'fake.msix' 'x64'}catch{if($_.Exception.Message -like '*Anthropic*'){$rejected=$true}}
 if(!$rejected){throw 'Invalid signature accepted'}
}
'Architecture and signature policy OK'
