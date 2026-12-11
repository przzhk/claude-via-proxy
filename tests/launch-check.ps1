# Run with Windows PowerShell 5.1. No network, desktop or firewall changes.
$ErrorActionPreference='Stop'
. ([scriptblock]::Create([IO.File]::ReadAllText("$PSScriptRoot\..\src\ui.ps1")))
$text=[IO.File]::ReadAllText("$PSScriptRoot\..\src\launch.ps1")
$start=$text.IndexOf('function Assert-Relay')
$block=$text.Substring($start,$text.IndexOf('function Get-Main')-$start)
$call="[ViaProxy.Bridge]::Launch("+ '$pkg.Aumid,($flags -join '' '')' + ")"
if(!$block.Contains($call) -or ([regex]::Matches($text,[regex]::Escape($call))).Count -ne 1){throw 'Expected one activation point'}
. ([scriptblock]::Create($block.Replace($call,'(Invoke-FakeLaunch)')))
function Assert-Guard {}
function Start-UpdateCheck {}
function Assert-Country {}
function Get-ClaudeMsix { [pscustomobject]@{Aumid='Claude_pzs8sxrjxfjjc!test'} }
function Start-Sleep {}
function Note {}
function Get-DesktopProcesses {1}
function Invoke-FakeLaunch {$script:launches++;return 123}
function Invoke-RelayProbe {$script:checks++;return $script:sample}
$script:launches=0
foreach($row in @(
 '404 200 0 1 1 1','404 200 0 0 0 3','000 407 56 0 0 1',
 '000 -2 28 0 0 3','000 -1 60 0 0 1','403 200 0 1 0 1',
 '429 200 0 1 0 1','503 200 0 1 0 3','200 200 0 1 1 1',
 '000 -10 56 0 0 1','000 -11 56 0 0 1','000 -12 56 0 0 1','000 -102 56 0 0 1'
)){
 $http,$status,$exitCode,$fresh,$allowed,$attempts=$row.Split(' ')
 $script:sample=[pscustomobject]@{Http=$http;Status=[int]$status;ExitCode=[int]$exitCode;Fresh=($fresh -eq '1')}
 $script:checks=0
 $before=$script:launches
 $failed=$false
 try{Start-Protected}catch{$failed=$true;if($_.Exception.Message -notlike '*Claude*'){throw}}
 if(($failed -eq ($allowed -eq '1')) -or $script:launches-$before -ne [int]$allowed -or $script:checks -ne [int]$attempts){throw "Failed: $row"}
}
'13 launch cases passed'
