# Package policy survives a versioned WindowsApps path change. Also verify the actual executable paths.
function Test-CvpGuard {
 $package=Get-AppxPackage Claude -ErrorAction Stop | Where-Object PackageFamilyName -eq 'Claude_pzs8sxrjxfjjc' | Sort-Object Version -Descending | Select-Object -First 1
 if(!$package -or !$package.InstallLocation){return $false}
 $profiles=@(Get-NetFirewallProfile -PolicyStore ActiveStore -ErrorAction Stop)
 if($profiles.Count -lt 3 -or ($profiles | Where-Object Enabled -ne True)){return $false}
 $active=@{}
 foreach($r in (Get-NetFirewallRule -Name 'CVP2-Guard-*' -PolicyStore ActiveStore -ErrorAction SilentlyContinue)){
  if($r.Direction -eq 'Outbound' -and $r.Enabled -eq 'True' -and $r.Action -eq 'Block' -and $r.Profile -eq 'Any' -and $r.EnforcementStatus -contains 'Enforced'){
   $active[$r.Name]=$r
  }
 }
 $local='HKLM:\SYSTEM\CurrentControlSet\Services\SharedAccess\Parameters\FirewallPolicy\FirewallRules'
 $policy='HKLM:\SOFTWARE\Policies\Microsoft\WindowsFirewall\FirewallRules'
 $required=@{'CVP2-Guard-Family'='PFN=Claude_pzs8sxrjxfjjc';'CVP2-Guard-Policy'='PFN=Claude_pzs8sxrjxfjjc'}
 $targets=Get-CvpTargets $package
 foreach($entry in $targets.GetEnumerator()){
  $required["CVP2-Guard-$($entry.Key)"]="App=$($entry.Value)"
 }
 foreach($name in $required.Keys){
  if(!$active.ContainsKey($name)){return $false}
  $path=$local
  if($name -eq 'CVP2-Guard-Policy'){
   if($active[$name].PolicyStoreSourceType -ne 'GroupPolicy'){return $false}
   $path=$policy
  }
  $line=Get-ItemPropertyValue -LiteralPath $path -Name $name -ErrorAction SilentlyContinue
  if(!$line){return $false}
  $parts=$line.Split('|')
  foreach($field in 'Action=Block','Active=TRUE','Dir=Out','RA4=0.0.0.0-127.0.0.0','RA4=127.0.0.2-255.255.255.255','RA6=::/1','RA6=8000::/1',$required[$name]){
   if($parts -notcontains $field){return $false}
  }
  if($parts -match '^(Protocol|LPort|RPort|LA4|LA6|Svc|Profile|IF|IFType)='){return $false}
 }
 if($null -ne $tcp -and $tcp.GetType().FullName -eq 'ViaProxy.TcpMonitor'){
  foreach($entry in $targets.GetEnumerator()){
   if($entry.Key -notlike 'DesktopCode-*'){continue}
   $file=[IO.File]::Open($entry.Value,'Open','Read','Read')
   try{
    if($tcp.Registered($file)){continue}
    $signature=Get-AuthenticodeSignature -LiteralPath $entry.Value
    if($signature.Status -ne 'Valid' -or $signature.SignerCertificate.GetNameInfo('SimpleName',$false) -ne 'Anthropic, PBC'){continue}
    if([Diagnostics.FileVersionInfo]::GetVersionInfo($entry.Value).ProductName -ne 'Claude Code'){continue}
    $tcp.RegisterCode($file)
   }finally{$file.Dispose()}
  }
 }
 return $true
}
function Assert-Guard {
 if(Test-CvpGuard){return}
 if(!$Probe -and !$CheckOnly){
  Note 'Firewall verification failed. Requesting repair.'
  $repair=[Text.Encoding]::UTF8.GetString([Convert]::FromBase64String('REPAIR_BASE64'))
  $cmd="try {"+[Environment]::NewLine+$repair+[Environment]::NewLine+'} catch {exit 42}'
  $bytes=[Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes($cmd))
  try{
   $job=Start-Process "$PSHOME\powershell.exe" -Verb RunAs -WindowStyle Hidden -ArgumentList "-NoProfile -NonInteractive -EncodedCommand $bytes" -Wait -PassThru
   if($job.ExitCode -eq 0 -and (Test-CvpGuard)){Note 'Firewall restored';return}
  }catch{}
 }
 throw (Msg 'Защита Claude не подтверждена. Закройте Claude, выберите [4] → [1] и подтвердите настройку брандмауэра. Запуск отменён.' 'Firewall not verified. Quit Claude, select [4] → [1] and approve firewall setup. Launch cancelled.')
}
