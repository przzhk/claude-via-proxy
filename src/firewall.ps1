$ErrorActionPreference='Stop'
$family='Claude_pzs8sxrjxfjjc'
$app=Get-AppxPackage Claude | Where-Object PackageFamilyName -eq $family | Sort-Object Version -Descending | Select-Object -First 1
if(!$app){throw 'Claude package missing'}
$remote=@('0.0.0.0-127.0.0.0','127.0.0.2-255.255.255.255','::/1','8000::/1')
$policy='CVP2-Guard-Policy'
if(!(Get-NetFirewallRule -Name $policy -PolicyStore localhost -ErrorAction SilentlyContinue)){
 New-NetFirewallRule -Name $policy -DisplayName 'Claude via Proxy - Package policy' -Direction Outbound -Action Block -Profile Any -Protocol Any -PackageFamilyName $family -RemoteAddress $remote -Enabled True -PolicyStore localhost|Out-Null
}
if(!(Get-NetFirewallRule -Name $policy -PolicyStore ActiveStore -ErrorAction SilentlyContinue)){
 & "$env:SystemRoot\System32\gpupdate.exe" /target:computer /wait:20 | Out-Null
}
function Install-Block($id,$filter) {
 $name="CVP2-Guard-$id"
 $rule=Get-NetFirewallRule -Name $name -PolicyStore PersistentStore -ErrorAction SilentlyContinue
 if(!$rule){
 New-NetFirewallRule -Name $name -DisplayName "Claude via Proxy - $id" -Direction Outbound -Action Block -Enabled True -Profile Any -Protocol Any -RemoteAddress $remote @filter | Out-Null
 }elseif($rule.DisplayName -eq "Claude via Proxy - $id"){
  Set-NetFirewallRule -Name $name -PolicyStore PersistentStore -Direction Outbound -Action Block -Enabled True -Profile Any -Protocol Any -RemoteAddress $remote |Out-Null
 }
}
Install-Block Family @{PackageFamilyName=$family}
$targets=Get-CvpTargets $app
foreach($entry in $targets.GetEnumerator()){
 Install-Block $entry.Key @{Program=$entry.Value}
}
