# Exercise the menu with synthetic paths and no network, launcher or firewall actions.
$ErrorActionPreference='Stop'
$root=Split-Path $PSScriptRoot
$menu=[IO.File]::ReadAllText("$root\src\menu.ps1")
. ([scriptblock]::Create([IO.File]::ReadAllText("$root\src\ui.ps1")))
. ([scriptblock]::Create([IO.File]::ReadAllText("$root\src\protocol.ps1")))
$dir=Join-Path ([IO.Path]::GetTempPath()) ([guid]::NewGuid().ToString('N'))
$null=[IO.Directory]::CreateDirectory($dir)
$cfgPath="$dir\config.json"
$pinFile="$dir\country.txt"
$offFile="$dir\updates.off"
$health=@{Color='DarkGray'}
$uiLanguage='en'
$env:NO_COLOR='1'
$start=$menu.IndexOf('function Say(')
$end=$menu.IndexOf('function Confirm-Change')
. ([scriptblock]::Create($menu.Substring($start,$end-$start)))
$loop=[scriptblock]::Create($menu.Substring($menu.IndexOf('$settingsPage=$false')))
function Guard-State {return $true}
function Set-AtomicBytes($path,$bytes){[IO.File]::WriteAllBytes($path,$bytes)}
function Manage-Profiles {$calls.Add('change')}
function Show-Diagnostics {$calls.Add('check')}
function Start-FromMenu {$calls.Add('launch')}
function Setup([switch]$Check,[switch]$Configure,[switch]$ReviewCountry){
 if($Check -and $ReviewCountry){$calls.Add('check')}
 elseif($Configure){$calls.Add('change')}
 else{$calls.Add('install')}
}
function Read-Host($Prompt){return $queue.Dequeue()}
$calls=[Collections.Generic.List[string]]::new()
$queue=[Collections.Generic.Queue[string]]::new()
try{
 foreach($x in '1','0'){$queue.Enqueue($x)}
 $fresh=(& $loop 6>&1 | Out-String)
 if($fresh -notmatch 'Install Claude' -or $fresh -match 'Launch Claude|Uninstall'){throw 'fresh setup'}
 [IO.File]::WriteAllText("$dir\launch.ps1",'')
 [IO.File]::WriteAllText($cfgPath,'{}')
 [IO.File]::WriteAllText($pinFile,'DE')
 foreach($x in '','1','2','3','4','1','0','8','8','0'){$queue.Enqueue($x)}
 $output=(& $loop 6>&1 | Out-String)
 if(($calls -join ',') -ne 'install,launch,launch,change,check,install'){throw "routing: $calls"}
 if($output -notmatch 'Uninstall' -or $output -notmatch 'Switch to English' -or $output -match '\[9\]'){throw 'navigation'}
 function Require-Idle {}
 $menu=[IO.File]::ReadAllText("$root\src\installation.ps1")
 $a=$menu.IndexOf('  $mismatch=$pinned')
 $b=$menu.IndexOf('  if($Check){',$a)
 $review=[scriptblock]::Create($menu.Substring($a,$b-$a))
 $ReviewCountry=$true;$Check=$true;$pinned='DE';$cc='DE'
 & $review 6>$null
 $cc='FR';$queue.Enqueue('')
 & $review 6>$null
 if([IO.File]::ReadAllText($pinFile) -ne 'DE'){throw 'Unexpected country change'}
 $queue.Enqueue('FR')
 & $review 6>$null
 if([IO.File]::ReadAllText($pinFile) -ne 'FR'){throw 'Country confirmation failed'}
 'Menu routing, languages, confirmation and cancellation OK'
}finally{
 foreach($file in 'country.txt','language.txt','config.json','launch.ps1'){
  if(Test-Path "$dir\$file"){Remove-Item -LiteralPath "$dir\$file"}
 }
 [IO.Directory]::Delete($dir)
}
