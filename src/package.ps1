function Get-ClaudeMsix {
 # A registration change can briefly leave the package without a readable manifest.
 foreach($delay in 0,250,750,1500,3000){
  if($delay){Start-Sleep -Milliseconds $delay}
  $package=Get-AppxPackage Claude -ErrorAction SilentlyContinue |
    Where-Object PackageFamilyName -eq 'Claude_pzs8sxrjxfjjc' |
    Sort-Object Version -Descending | Select-Object -First 1
  if(!$package){continue}
  $manifest=Get-AppxPackageManifest $package.PackageFullName -ErrorAction SilentlyContinue
  $app=$manifest.Package.Applications.Application | Where-Object Executable -like '*Claude.exe' | Select-Object -First 1
  if($app.Id -and (Test-Path -LiteralPath (Join-Path $package.InstallLocation $app.Executable))){
   return [pscustomobject]@{Aumid=$package.PackageFamilyName+'!'+$app.Id;Root=$package.InstallLocation}
  }
 }
 throw (Msg 'Пакет Claude ещё не готов. Дождитесь завершения обновления.' 'Claude package not ready. Allow the update to finish.')
}
$desktopSession=[Diagnostics.Process]::GetCurrentProcess().SessionId
function Get-DesktopProcesses {
 Get-Process -Name Claude -ErrorAction SilentlyContinue | Where-Object {
  $_.SessionId -eq $desktopSession -and $_.Path -like "$DesktopRoot*__pzs8sxrjxfjjc\*claude.exe"
 }
}
