# Simulate multiple generations of the MSIX manifest without changing installed packages.
$ErrorActionPreference='Stop'
$root=Split-Path $PSScriptRoot
foreach($file in 'ui','targets','package'){
 . ([scriptblock]::Create([IO.File]::ReadAllText("$root\src\$file.ps1")))
}
function Start-Sleep {}
function Get-DesktopCodeFiles { 'C:\Apps\Claude-Data\claude_pzs8sxrjxfjjc\claude-code\3.4.5\012345abcdef\claude.exe' }
function Get-AppxPackage {
 $script:queries++
 if($queries -le $delayCount){return}
 [pscustomobject]@{Version=[version]$v;PackageFullName="Claude_$v";InstallLocation='C:\Applications\Claude_'+$v;PackageFamilyName='Claude_pzs8sxrjxfjjc'}
}
function Get-AppxPackageManifest {
 @{Package=@{Applications=@{Application=@(
  @{Executable='helper.exe';Id='helper'},
  @{Executable=$bin;Id='newId'}
 )}}}
}
function Test-Path {return $true}
function Get-ChildItem {
 foreach($file in $bin,'helpers\arm64\OpenConsole.exe','helpers\x64\OpenConsole.exe','newService.exe'){
  [pscustomobject]@{Name=[IO.Path]::GetFileName($file);BaseName=[IO.Path]::GetFileNameWithoutExtension($file);FullName="C:\Applications\Claude_$v\$file"}
 }
}
foreach($v in '19.9903.1.0','19.28495.1.0','77.1234.99.0'){
 foreach($bin in 'app\Claude.exe','new location\tools\claude.exe'){
  $delayCount=2;$queries=0
  $pkg=Get-ClaudeMsix
  if($queries -ne 3 -or $pkg.Aumid -ne 'Claude_pzs8sxrjxfjjc!newId'){throw 'Manifest lookup failed'}
  $rules=Get-CvpTargets (Get-AppxPackage)
  if($rules.Count -ne 5 -or !$rules.ContainsKey("$v-Claude") -or !($rules.Keys -like 'DesktopCode-*')){throw 'Wrong executable coverage'}
 }
}
$delayCount=99;$queries=0
try{$null=Get-ClaudeMsix;throw 'accepted missing package'}catch{if($_.Exception.Message -eq 'accepted missing package'){throw}}
'6 MSIX layouts, transient registration, duplicate names and package absence OK'
