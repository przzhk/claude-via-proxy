$ErrorActionPreference='Stop'
$family='Claude_pzs8sxrjxfjjc'
$app=Get-AppxPackage Claude | Where-Object PackageFamilyName -eq $family
if(!$app){throw 'Claude package missing'}
$remote=@('0.0.0.0-127.0.0.0','127.0.0.2-255.255.255.255','::/1','8000::/1')
function Install-Block($id,$filter) {
 $name="CVP2-Guard-$id"
 if(!(Get-NetFirewallRule -Name $name -ErrorAction SilentlyContinue)){
 New-NetFirewallRule -Name $name -DisplayName "Claude via Proxy - $id" -Direction Outbound -Action Block -Enabled True -Profile Any -Protocol Any -RemoteAddress $remote @filter | Out-Null
 }
}
Install-Block Family @{PackageFamilyName=$family}
foreach($f in (Get-ChildItem -LiteralPath $app.InstallLocation -Recurse -Filter *.exe -File)){
 Install-Block "$($app.Version)-$($f.BaseName)" @{Program=$f.FullName}
}