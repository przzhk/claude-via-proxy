# WFP prototype, read-only. Availability of a layer does not prove that a flow was blocked.
function Test-WfpLayers {
 if(!('ViaProxy.WfpProbe' -as [type])){
  Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;
namespace ViaProxy {
 public static class WfpProbe {
  [DllImport("fwpuclnt.dll")] static extern uint FwpmEngineOpen0(IntPtr name,uint auth,IntPtr identity,IntPtr session,out IntPtr engine);
  [DllImport("fwpuclnt.dll")] static extern uint FwpmLayerGetByKey0(IntPtr engine,ref Guid key,out IntPtr layer);
  [DllImport("fwpuclnt.dll")] static extern void FwpmFreeMemory0(ref IntPtr p);
  [DllImport("fwpuclnt.dll")] static extern uint FwpmEngineClose0(IntPtr engine);
  public static bool Available(){
   IntPtr e;
   if(FwpmEngineOpen0(IntPtr.Zero,10,IntPtr.Zero,IntPtr.Zero,out e)!=0)return false;
   try{
    foreach(string id in new[]{"c38d57d1-05a7-4c33-904f-7fbceee60e82","4a72393b-319f-44bc-84c3-ba54dcb3b6b4"}){
     Guid k=new Guid(id); IntPtr layer;
     if(FwpmLayerGetByKey0(e,ref k,out layer)!=0)return false;
     FwpmFreeMemory0(ref layer);
    }
    return true;
   }finally{FwpmEngineClose0(e);}
  }
 }
}
"@
 }
 [ViaProxy.WfpProbe]::Available()
}
function Get-LocalChecks {
 $state=[ordered]@{}
 $pkg=Get-AppxPackage Claude -ErrorAction SilentlyContinue|Where-Object PackageFamilyName -eq $family|Select-Object -First 1
 $state.Package=($null -ne $pkg)
 $codeFiles=@(Get-DesktopCodeFiles)
 $state.DesktopCode=$null
 if($codeFiles.Count){
  $state.DesktopCode=$true
  foreach($path in $codeFiles){
   $sig=Get-AuthenticodeSignature -LiteralPath $path
   if($sig.Status -ne 'Valid' -or $sig.SignerCertificate.GetNameInfo('SimpleName',$false) -ne 'Anthropic, PBC' -or
      [Diagnostics.FileVersionInfo]::GetVersionInfo($path).ProductName -ne 'Claude Code'){$state.DesktopCode=$false}
  }
 }
 $state.Firewall=Guard-State
 $state.Files=Test-Components $dir
 $state.Shortcuts=(@($links|Where-Object {!(Test-Path -LiteralPath $_)}).Count -eq 0)
 try{
  $task=Get-ScheduledTask -TaskName (Get-UpdateTaskName) -ErrorAction Stop
  $state.Updater=($task.State -ne 'Disabled' -and $task.Principal.RunLevel -eq 'Limited' -and
   $task.Actions.Arguments -contains ('-NoProfile -NonInteractive -WindowStyle Hidden -ExecutionPolicy Bypass -File "'+$dir+'\launch.ps1" -AfterUpdate'))
 }catch{$state.Updater=$false}
 try{$state.WFP=Test-WfpLayers}catch{$state.WFP=$null}
 if(!$state.WFP){$state.WFP=$null}
 $state.TCP=$null;$state.UDP=$null;$state.DNS=$null
 if($pkg){
  $ids=@(Get-Process Claude -ErrorAction SilentlyContinue | Where-Object {$_.Path -like "$($pkg.InstallLocation)\*" -or $_.Path -in $codeFiles}|ForEach-Object Id)
  if($ids.Count){
   try{
    $tcp=Get-NetTCPConnection -ErrorAction Stop|Where-Object {$_.OwningProcess -in $ids -and $_.State -in 'SynSent','Established' -and ![Net.IPAddress]::IsLoopback([ipaddress]$_.RemoteAddress)}
    $state.TCP=(@($tcp).Count -eq 0)
    $state.UDP=(@(Get-NetUDPEndpoint -ErrorAction Stop|Where-Object {$_.OwningProcess -in $ids}).Count -eq 0)
   }catch{}
  }
 }
 try{
  $state.DNS=(@(Get-DnsClientCache -ErrorAction Stop|Where-Object Entry -match '(^|\.)(anthropic\.com|claude\.ai|claude\.com)\.?$').Count -eq 0)
 }catch{}
 return $state
}
function Export-Checks($State){
 # Fixed allowlist. No exception messages, logs, process IDs, machine identifiers or proxy data.
 $report=[ordered]@{format=1;menu='__VERSION__'}
 foreach($key in 'Package','DesktopCode','Firewall','Files','Shortcuts','Updater','WFP','TCP','UDP','DNS','HTTPS'){
  $report[$key]=if($State[$key] -is [bool]){$State[$key]}else{$null}
 }
 $path=Join-Path ([Environment]::GetFolderPath('DesktopDirectory')) ("CVP-report-"+(Get-Date -Format yyyyMMdd-HHmmss)+'.json')
 Set-AtomicBytes $path ([Text.Encoding]::UTF8.GetBytes(($report|ConvertTo-Json)))
 Say $path
}
function Show-Diagnostics([switch]$Interactive){
 Section (Msg 'Диагностика' 'Diagnostics')
 $checks=Get-LocalChecks
 $labels=@{
  Package='Claude Desktop MSIX'
  DesktopCode=Msg 'Подпись встроенного Claude Code' 'Bundled Claude Code signature'
  Firewall=Msg 'Правила брандмауэра' 'Firewall rules'
  Files=Msg 'Целостность файлов' 'File integrity'
  Shortcuts=Msg 'Ярлыки' 'Shortcuts'
  Updater=Msg 'События обновления MSIX' 'MSIX update event'
  WFP=Msg 'WFP · ALE IPv4 / IPv6 (администратор)' 'WFP · ALE IPv4 / IPv6 (admin)'
  TCP=Msg 'Нет внешних TCP сейчас' 'No external TCP now'
  UDP=Msg 'Нет UDP-сокетов Claude' 'No Claude UDP sockets'
  DNS=Msg 'Нет доменов Claude в кэше Windows' 'No Claude names in Windows DNS cache'
 }
 foreach($key in $checks.Keys){
  $label=$labels[$key]
  if($null -eq $checks[$key]){Say " [—] $label" Gray}
  elseif($checks[$key]){Say " [✓] $label" Green}
  else{Say " [!] $label" Yellow}
 }
 Say (Msg '[—] Нет данных. UDP и кэш DNS сами по себе не доказывают утечку.' '[—] No data. UDP and shared DNS cache are indicators only.')
 try{
  $health.Result=''
  Setup -Check -ReviewCountry:$Interactive
  $checks.HTTPS=($health.Result -ne '' -and $health.Result -like '*·*')
 }catch{$checks.HTTPS=$false;Say $_.Exception.Message Yellow}
 if(!$Interactive){return}
 if(!$checks.Firewall -or !$checks.Files -or !$checks.Updater -or !$checks.Shortcuts){
  if(Confirm-Change (Msg 'Восстановить компоненты?' 'Repair components?')){Setup}
 }
 if(Confirm-Change (Msg 'Сохранить обезличенный отчёт?' 'Save a redacted report?')){Export-Checks $checks}
}
