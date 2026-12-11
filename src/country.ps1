function Stop-ActiveRelay {
 $signal=$null
 if([Threading.EventWaitHandle]::TryOpenExisting('Local\CVP23-Lock',[ref]$signal)){
  try{$null=$signal.Set()}finally{$signal.Dispose()}
 }
}
function Inspect-Location {
 $pin=Join-Path $AppDir country.txt
 try{
  $result=@(Get-ExitLocation $port)
  if(Test-Path $pin){
   $expected=[IO.File]::ReadAllText($pin).Trim()
   if($result -cnotcontains "Country=$expected"){Stop-ActiveRelay}
  }
  $result
 }catch{
  if(Test-Path $pin){Stop-ActiveRelay}
  'LocationUnavailable'
 }
}
function Assert-Country {
 if($bridge.Closed){throw (Msg 'Сеть Claude заблокирована. Проверка просрочена.' 'Claude network locked. Country check expired.')}
 $pin=Join-Path $AppDir country.txt
 $expected=''
 $actual=''
 try{
  if(Test-Path $pin){$expected=[IO.File]::ReadAllText($pin).Trim()}
  $result=@(Get-ExitLocation $port)
  $actual=($result -cmatch '^Country=[A-Z]{2}$' | Select-Object -First 1) -replace '^Country=',''
 }catch{$actual=''}
 if(!$actual -or $expected -cne $actual){
  $bridge.Dispose()
  $reason=if(!$actual){Msg 'Не удалось определить страну.' 'Country lookup failed.'}
   elseif(!$expected){Msg 'Страна ещё не закреплена.' 'No country is pinned yet.'}
   else{Msg "Смена страны: $expected → $actual." "Country changed: $expected → $actual."}
  Note 'Network locked by country policy'
  throw ($reason+[Environment]::NewLine+(Msg 'Сеть Claude заблокирована. Верните прежний прокси или проверьте страну в пункте 3, затем откройте ярлык.' 'Claude network locked. Restore the previous proxy or check the country with option 3, then open the shortcut.'))
 }
 $bridge.Renew(50)
 $script:nextLocation=[datetime]::UtcNow.AddSeconds(30)
}
