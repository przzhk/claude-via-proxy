# Local test only. Ensure the private launcher header is not sent to an upstream server.
$ErrorActionPreference='Stop'
$root=Split-Path $PSScriptRoot
$cs=foreach($leaf in 'Bridge.cs','DesktopGuard.cs','TcpMonitor.cs','WindowsSignals.cs'){
 [IO.File]::ReadAllText("$root\src\$leaf")
}
Add-Type -TypeDefinition ($cs -join [Environment]::NewLine)
$proxy=[Net.Sockets.TcpListener]::new([ipaddress]::Loopback,0)
$proxy.Start()
$secret=[guid]::NewGuid().ToString('N')
$tcp=[ViaProxy.TcpMonitor]::new()
$relay=$tcp.CreateRelay('127.0.0.1',$proxy.LocalEndpoint.Port,'','',0,'http',$false,$secret)
try{
 foreach($hostName in 'untrusted.invalid','api.anthropic.com'){
  $client=[Net.Sockets.TcpClient]::new('127.0.0.1',$relay.Port)
  $client.ReceiveTimeout=3000
  $bytes=[Text.Encoding]::ASCII.GetBytes("CONNECT $($hostName):443 HTTP/1.1`r`nX-CVP-Session: $secret`r`n`r`n")
  $client.GetStream().Write($bytes,0,$bytes.Length)
  if($hostName -eq 'untrusted.invalid'){
   if($client.GetStream().ReadByte() -ne -1 -or $proxy.Pending()){throw 'Service allowlist failed'}
   $client.Close()
   continue
  }
  $accept=$proxy.AcceptTcpClientAsync()
  if(!$accept.Wait(3000)){throw 'Allowed service rejected'}
  $up=$accept.Result
  $up.ReceiveTimeout=3000
  $rd=[IO.StreamReader]::new($up.GetStream())
  while($line=$rd.ReadLine()){
   if($line.Contains($secret) -or $line -match 'X-CVP-Session'){throw 'Forwarded service secret'}
  }
  $up.Close()
  $client.Close()
 }
 'Internal-only header and service allowlist OK'
}finally{$relay.Dispose();$tcp.Dispose();$proxy.Stop()}
