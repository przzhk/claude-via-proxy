# Execute the actual watcher loop with isolated events and synthetic desktop processes.
$ErrorActionPreference='Stop'
$root=Split-Path $PSScriptRoot
$src=[IO.File]::ReadAllText("$root\src\watch.ps1")
$src=$src.Replace('Local\CVP',('Local\Test-'+[guid]::NewGuid().ToString('N')))
$src=$src.Replace('[ViaProxy.DesktopGuard]::new()','(New-TestHold)')
if($src.Contains('[ViaProxy.DesktopGuard')){throw 'Unexpected native call in isolated test'}
$watch=[scriptblock]::Create($src)
function Note($msg){if($msg -like 'MSIX deployment*'){$events.Add('update')}}
function Msg($ru,$en){$en}
function Start-Sleep {}
function Test-Flags($line){return $line -eq 'protected'}
function Assert-Country {}
function Confirm-RunningGuard { $events.Add('guard') }
function Assert-Guard { $events.Add('guard') }
function New-TestHold {
 $h=[pscustomobject]@{}
 $h|Add-Member ScriptMethod Hold {$events.Add('hold');1}
 $h|Add-Member ScriptMethod Dispose {$events.Add('resume')}
 return $h
}
function Get-Process {return $fake}
function Get-DesktopProcesses {if($fake.Active){return $fake}}
function Get-Main {if($fake.Active){return $fake}}
function Start-Protected {
 $events.Add('launch')
 $null=$stopIdle.Set()
}
$events=[Collections.Generic.List[string]]::new()
$fake=[pscustomobject]@{Id=1;ProcessId=1;CommandLine='direct';ExecutablePath='fake';Path='fake';Active=$true;StartTime=Get-Date}
$fake|Add-Member ScriptMethod CloseMainWindow {$this.Active=$false;$events.Add('quit');$true}
$fake|Add-Member ScriptMethod WaitForExit {return !$this.Active}
$fake|Add-Member ScriptMethod Dispose {}
$bridge=[pscustomobject]@{Closed=$false}
$script:nextLocation=[datetime]::UtcNow.AddMinutes(5)
$AfterUpdate=$true
$wake=[Threading.AutoResetEvent]::new($false)
$updated=[Threading.AutoResetEvent]::new($true)
$tcp=[pscustomobject]@{Signal=[Threading.AutoResetEvent]::new($false);Idle=$false}
try{
 . $watch
 if(($events -join ',') -ne 'guard,update,guard,quit,launch'){throw ($events -join ',')}
 $events.Clear()
 $stopIdle.Dispose();$lockSignal.Dispose()
 & $watch
 if($events.Count){throw 'Launch on closed desktop'}
 $fake.Active=$true
 $fake.StartTime=(Get-Date).AddMinutes(-5)
 function Ask { $events.Add('ask');return $false }
 if(Repair-DesktopRestart $fake){throw 'Restart after refusal'}
 if(!$fake.Active -or ($events -join ',') -ne 'guard,ask'){throw 'Existing session interrupted'}
 'Update recovery and no unsolicited launch OK'
}finally{
 foreach($h in $stopIdle,$lockSignal,$wake,$updated,$tcp.Signal){if($h){$h.Dispose()}}
}
