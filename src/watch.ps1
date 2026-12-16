# Interactive MSIX activation, update events and network alerts have separate signals.
function Repair-DesktopRestart($main) {
    $proc=Get-Process -Id $main.ProcessId -ErrorAction SilentlyContinue
    if(!$proc -or $proc.Path -ne $main.ExecutablePath){return $false}
    $wasRunning=$proc.StartTime -lt (Get-Date).AddSeconds(-30)
    try {
        # A missing switch alone does not establish a leak. Keep the UI responsive for Quit.
        Confirm-RunningGuard
        if($wasRunning -and !(Ask (Msg 'Перезапустить Claude через прокси?' 'Restart Claude through the proxy?'))){return $false}
        $null=$proc.CloseMainWindow()
        if(!$proc.WaitForExit(5000)){
            Alert (Msg 'Выберите Quit в меню Claude у часов. После выхода Claude откроется через прокси.' 'Select Quit in the Claude tray menu to finish the protected restart.') 'Information'
            if(!$proc.WaitForExit(120000)){return $false}
        }
        return $true
    } finally {
        $proc.Dispose()
    }
}

$stopIdle=[Threading.EventWaitHandle]::new($false,'AutoReset','Local\CVP2-StopIdle')
$lockSignal=[Threading.EventWaitHandle]::new($false,'AutoReset','Local\CVP23-Lock')
$basicSignals=[Threading.WaitHandle[]]@($tcp.Signal,$lockSignal,$stopIdle,$wake,$updated)
$signals=$basicSignals
if(@(Get-DesktopProcesses).Count){
    Confirm-RunningGuard
    Assert-Country
}elseif(!$AfterUpdate){
    Start-Protected
}else{return}

try {
    $localRules=[ViaProxy.RuleSignal]::new($false)
    $policyRules=[ViaProxy.RuleSignal]::new($true)
    $signals=[Threading.WaitHandle[]]($basicSignals+@($localRules.Signal,$policyRules.Signal))
}catch{
    Note 'Registry events unavailable; using periodic firewall checks.'
}
$auditSeconds=if($signals.Length -eq 7){60}else{15}
$codeIndex=-1
try{
    $codeRoot=Join-Path ([Environment]::GetFolderPath('LocalApplicationData')) 'Claude-Data\claude_pzs8sxrjxfjjc'
    $codeWatcher=[ViaProxy.CodeSignal]::new($codeRoot)
    $codeIndex=$signals.Length
    $signals=[Threading.WaitHandle[]]($signals+@($codeWatcher.Signal))
}catch{Note 'Code events unavailable; using periodic checks.'}
$exitSignal=$null
$repairs=@()
$lastCode=0
$lastDenied=0
$tracked=$null
$seen=0
$auditAt=[datetime]::MinValue
$idleUntil=$null
while($true){
    $wait=$signals
    $timeout=1000
    if($exitSignal){
        $wait=[Threading.WaitHandle[]]($signals+@($exitSignal))
        $until=[math]::Min(($script:nextLocation-[datetime]::UtcNow).TotalMilliseconds,($auditAt-[datetime]::UtcNow).TotalMilliseconds)
        $timeout=[int][math]::Max(1,[math]::Min(15000,$until))
    }
    $signal=[Threading.WaitHandle]::WaitAny($wait,$timeout)
    if($tcp.CodeConnections -gt $lastCode){Note 'code-admitted';$lastCode=$tcp.CodeConnections}
    if($bridge.Rejected -gt $lastDenied){Note 'client-denied';$lastDenied=$bridge.Rejected}
    if($signal -eq 0){
        if($tcp.Failed){throw (Msg 'Сбой проверки TCP. Релей закрыт.' 'TCP monitoring failed. Relay closed.')}
        Stop-DirectTraffic
        return
    }
    if($signal -eq 1){
        $bridge.Dispose()
        throw (Msg 'Страна не подтверждена. Сеть Claude заблокирована.' 'Country not verified. Claude network locked.')
    }
    if($signal -eq $codeIndex){
        $auditAt=[datetime]::MinValue
    }elseif($signal -eq 4 -or ($localRules -and $policyRules -and $signal -in 5,6)){
        if($signal -eq 4){Note 'MSIX deployment completed. Rechecking package and firewall.'}
        if($signal -eq 5){$localRules.Arm()}
        if($signal -eq 6){$policyRules.Arm()}
        $tcp.Idle=$false
        $script:initialPackage=$null
        $auditAt=[datetime]::MinValue
        $idleUntil=$null
        $seen=0
    }

    $now=[datetime]::UtcNow
    if($bridge.Closed -or $now -ge $script:nextLocation){Assert-Country}
    if($tracked -and !$tracked.HasExited -and $now -lt $auditAt){continue}
    if($exitSignal){$exitSignal.Dispose();$exitSignal=$null}
    if($tracked){$tracked.Dispose();$tracked=$null}

    $apps=@(Get-DesktopProcesses)
    if(!$apps.Count){
        $tcp.Idle=$true
        if($signal -eq 2){break}
        if(!$idleUntil){$idleUntil=$now.AddMinutes(3)}
        if($signal -eq 3){
            $tcp.Idle=$false
            Start-Protected
            $idleUntil=$null
        }elseif($now -ge $idleUntil){break}
        continue
    }
    $tcp.Idle=$false
    $idleUntil=$null
    $main=@(Get-Main)
    if(!$main.Count){continue}
    $m=$main[0]
    if(Test-Flags $m.CommandLine){
        if($now -ge $auditAt -or $seen -ne $m.ProcessId){
            Confirm-RunningGuard
            $auditAt=[datetime]::UtcNow.AddSeconds($auditSeconds)
        }
        if($seen -ne $m.ProcessId){
            Note "Параметры прокси подтверждены PID $($m.ProcessId)"
            $seen=$m.ProcessId
        }
        $tracked=$apps | Where-Object Id -eq $seen | Select-Object -First 1
        if($tracked){try{$exitSignal=[ViaProxy.ExitSignal]::new($tracked)}catch{$exitSignal=$null}}
        continue
    }

    $repairs=@($repairs|Where-Object {$_ -gt $now.AddMinutes(-5)})
    if($repairs.Count -ge 2){throw (Msg 'Повторные запуски без прокси. Автозапуск приостановлен.' 'Repeated launches without proxy. Automatic restart paused.')}
    $repairs+=$now
    Note 'Обнаружен перезапуск без параметров прокси'
    if(!(Repair-DesktopRestart $m)){return}
    Start-Sleep -Milliseconds 500
    # Another updater instance may already have launched a replacement.
    if(!@(Get-Main).Count){Start-Protected}
}
