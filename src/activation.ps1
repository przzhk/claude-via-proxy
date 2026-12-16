function Invoke-RelayProbe {
 $before=$bridge.Tunnels
 $bridge.LastStatus=0
 $code=('proxy-header = "X-CVP-Session: '+$relaySecret+'"') | & "$env:SystemRoot\System32\curl.exe" -q -K - -s -o NUL -w '%{http_code}' --noproxy 'no-bypass.invalid' --proxy "http://127.0.0.1:$port" --max-time 12 -I https://api.anthropic.com/ 2>$null
 return [pscustomobject]@{ExitCode=$LASTEXITCODE;Http="$code";Status=$bridge.LastStatus;Fresh=($bridge.Tunnels -gt $before)}
}
function Assert-Relay {
 foreach($pause in 0,2,5){
  if($pause){Start-Sleep -Seconds $pause}
  $clock=[Diagnostics.Stopwatch]::StartNew()
  $probeResult=Invoke-RelayProbe
  $clock.Stop()
  $status=$probeResult.Status
  # HEAD / at api.anthropic.com normally returns 404 without API credentials.
  if($probeResult.Fresh -and $probeResult.ExitCode -eq 0 -and $probeResult.Http -match '^(2\d\d|404|405)$'){
   if($Probe){Write-Output "DurationMs=$($clock.ElapsedMilliseconds)"}
   return
  }
  if($status -eq -10){$why=(Msg 'Некорректный ответ SOCKS5. Проверьте протокол и порт.' 'Invalid SOCKS5 response. Check protocol and port.');break}
  if($status -eq -11){$why=(Msg 'SOCKS5 не принял способ авторизации. Проверьте, нужен ли логин.' 'SOCKS5 rejected the authentication method. Check login requirements.');break}
  if($status -eq -12){$why=(Msg 'SOCKS5 отклонил логин или пароль. Проверьте их в пункте 2.' 'SOCKS5 rejected the username or password. Check option 2.');break}
  if($status -le -101){$why=(Msg "SOCKS5 отказал в подключении к api.anthropic.com (код $(-100-$status))." "SOCKS5 rejected api.anthropic.com (code $(-100-$status)).");break}
  if($status -eq 407){$why=(Msg 'Прокси отклонил логин или пароль (407). Проверьте их в пункте 2.' 'Proxy authentication failed (407). Check option 2.');break}
  if($status -eq -1 -or $probeResult.ExitCode -in 35,51,58,60,77){
   $why=(Msg 'Не удалось установить защищённое соединение TLS. Проверьте сертификат и тип прокси.' 'TLS connection failed. Check certificate and proxy type.');break
  }
  if($status -eq -2 -or $probeResult.ExitCode -eq 28){$why=(Msg 'Истекло время ожидания ответа. Проверьте доступность прокси.' 'Request timed out. Check the proxy.')}
  elseif($status -ge 300){$why=(Msg "Прокси отказал в подключении (HTTP $status). Проверьте доступ к api.anthropic.com." "Proxy refused the connection (HTTP $status). Check access to api.anthropic.com.")}
  elseif($probeResult.ExitCode -eq 0 -and $probeResult.Fresh){
   $why=(Msg "Проверка api.anthropic.com вернула HTTP $($probeResult.Http). Повторите позже." "api.anthropic.com returned HTTP $($probeResult.Http). Try again later.")
   if($probeResult.Http -in '403','429'){break}
  }else{$why=(Msg 'Нет соединения через прокси. Проверьте IP, порт и доступность сервера.' 'Proxy unreachable. Check IP, port and service availability.')}
 }
 Note "Проверка прокси не пройдена. $why"
 if($Probe){throw "CVP: $why"}
 throw ((Msg "Claude не запущен." "Claude did not start.") + [Environment]::NewLine + [Environment]::NewLine + $why)
}
function Start-Protected {
 Assert-Guard
 Assert-Country
 $pkg=if($script:initialPackage){$script:initialPackage}else{Get-ClaudeMsix}
 $script:initialPackage=$null
 if(!$pkg -or $pkg.Aumid -notlike 'Claude_pzs8sxrjxfjjc!*'){throw (Msg 'Неизвестная версия Claude Desktop' 'Unknown Claude Desktop version')}
 Assert-Relay
 if($bridge.Closed -or [datetime]::UtcNow -ge $script:nextLocation){Assert-Country}
 $id=[ViaProxy.Bridge]::Launch($pkg.Aumid,($flags -join ' '))
 Note "Запуск с прокси PID $id"
 # Wait only until the new process is visible, with a bounded startup grace period.
 for($attempt=0;$attempt -lt 12;$attempt++){
  Start-Sleep -Milliseconds 250
  if(@(Get-DesktopProcesses).Count){break}
 }
 if(!@(Get-DesktopProcesses).Count){throw (Msg "Claude завершился сразу после запуска. Проверьте совместимость параметров." "Claude exited immediately. Verify launch options.")}
 try{Start-UpdateCheck $port}catch{Note 'Update check unavailable.'}
}
