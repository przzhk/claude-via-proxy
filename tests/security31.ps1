$ErrorActionPreference='Stop'
$root=Split-Path $PSScriptRoot
foreach($name in 'ui','transaction','protocol','setup','profiles','diagnostics'){
 . ([scriptblock]::Create([IO.File]::ReadAllText("$root\src\$name.ps1")))
}
Add-Type -AssemblyName System.Security
function Expect-Error($action){
 $rejected=$false
 try{& $action|Out-Null}catch{$rejected=$true}
 if(!$rejected){throw 'Expected failure'}
}
$dir=Join-Path ([IO.Path]::GetTempPath()) ('cvp31-'+[guid]::NewGuid().ToString('N'))
$null=New-Item $dir -ItemType Directory
try{
 $cfgPath="$dir\config.json"
 $a=Convert-ProxyLine 'alpha:fake@192.0.2.1:8080'
 $b=Convert-ProxyLine 'socks5://other:example@203.0.113.12:1000'
 $original=[Text.Encoding]::UTF8.GetBytes(($a|ConvertTo-Json))
 Set-AtomicBytes $cfgPath $original
 Import-ActiveProfile
 Import-ActiveProfile
 $all=@(Read-Vault)
 if($all.Count -ne 1 -or (Get-ProfileIndex $all $a) -ne 0){throw 'bad migration'}
 $new=New-ProfileRecord $b 'Beta-test'
 Write-Vault ($all+@($new))
 $all=@(Read-Vault)
 if($all.Count -ne 2 -or (Get-ProfileIndex $all $new.Config) -ne 1){throw 'profile activation failed'}
 if([Text.Encoding]::UTF8.GetString([IO.File]::ReadAllBytes("$dir\profiles.dpapi")) -match 'alpha|Beta-test|example|203\.0'){throw 'unencrypted data'}
 if(([Net.NetworkCredential]::new('a',(ConvertTo-SecureString $all[1].Config.ProxyPass))).Password -ne 'example'){throw 'wrong password'}
 Write-Vault @($new)
 if(@(Read-Vault).Count -ne 1){throw 'vault removal'}
 [IO.File]::WriteAllText("$dir\version.txt",'3.1.1')
 Expect-Error {Assert-NotOlder $dir '3.1.0'}
 $changes=[ordered]@{'config.json'=[byte[]](9,8);'country.txt'=[byte[]](69,69)}
 Expect-Error {Invoke-VerifiedCommit $dir $changes {throw 'simulated failure'}}
 if((Test-Path "$dir\country.txt") -or [IO.File]::ReadAllText($cfgPath) -ne [Text.Encoding]::UTF8.GetString($original)){throw 'rollback failed'}
 'Encrypted vault, migration, downgrade and rollback OK'
}finally{
 foreach($leaf in 'config.json','version.txt','country.txt','profiles.dpapi','commit.lock'){
  [IO.File]::Delete("$dir\$leaf")
 }
 [IO.Directory]::Delete($dir)
}

$code=@('Bridge.cs','DesktopGuard.cs','TcpMonitor.cs','WindowsSignals.cs')|ForEach-Object {[IO.File]::ReadAllText("$root\src\$_")}
Add-Type -TypeDefinition ($code -join [Environment]::NewLine)
$up=[Net.Sockets.TcpListener]::new([ipaddress]::Loopback,0)
$up.Start()
$tcp=[ViaProxy.TcpMonitor]::new()
$bridge=$tcp.CreateRelay('127.0.0.1',$up.LocalEndpoint.Port,'','',0,'http',$false,[guid]::NewGuid().ToString('N'))
try{
 $client=[Net.Sockets.TcpClient]::new('127.0.0.1',$bridge.Port)
 $client.ReceiveTimeout=3000
 $stream=$client.GetStream()
 $bytes=[Text.Encoding]::ASCII.GetBytes("CONNECT api.anthropic.com:443 HTTP/1.1`r`nHost: api.anthropic.com:443`r`n`r`n")
 $stream.Write($bytes,0,$bytes.Length)
 $response=[IO.StreamReader]::new($stream).ReadLine()
 if($response -notlike 'HTTP/1.1 403*' -or $up.Pending()){throw 'unrelated local client accepted'}
 'Unrelated local caller rejected before upstream connection'
}finally{$client.Close();$bridge.Dispose();$tcp.Dispose();$up.Stop()}
