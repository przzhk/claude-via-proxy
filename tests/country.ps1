# Offline tests with a loopback upstream. Never launch Claude or change the firewall.
$ErrorActionPreference='Stop'
$src=Join-Path (Split-Path $PSScriptRoot) src
foreach($name in 'ui','country'){. ([scriptblock]::Create([IO.File]::ReadAllText("$src\$name.ps1")))}
Add-Type -Path "$src\Bridge.cs"
function Note($message){}
function Get-ExitLocation($port){if($code){return "Country=$code"};throw 'offline'}
$AppDir=Join-Path ([IO.Path]::GetTempPath()) ('cvp-geo-'+[guid]::NewGuid().ToString('N'))
$null=[IO.Directory]::CreateDirectory($AppDir)
$pin=Join-Path $AppDir country.txt
$up=[Net.Sockets.TcpListener]::new([ipaddress]::Loopback,0)
$up.Start()
function Connect-Local {
 $client=[Net.Sockets.TcpClient]::new('127.0.0.1',$port)
 $client.ReceiveTimeout=2000
 $writer=[IO.StreamWriter]::new($client.GetStream(),[Text.Encoding]::ASCII)
 $writer.WriteLine("CONNECT demo.invalid:443 HTTP/1.1`r`n")
 $writer.Flush()
 return $client
}
try{
 [IO.File]::WriteAllText($pin,'GB')
 foreach($scenario in 'changed','missing','timeout'){
  $bridge=[ViaProxy.Bridge]::new('127.0.0.1',$up.LocalEndpoint.Port,'','',0,'http',$true)
  $port=$bridge.Port
  $client=Connect-Local
  Start-Sleep -Milliseconds 75
  if($up.Pending()){throw 'Traffic before country check'}
  $client.Close()
  $code='GB'
  Assert-Country
  $client=Connect-Local
  $accept=$up.AcceptTcpClientAsync()
  if(!$accept.Wait(2000)){throw 'No upstream connection'}
  $peer=$accept.Result
  $peer.ReceiveTimeout=2000
  $stream=$peer.GetStream()
  $header=[IO.StreamReader]::new($stream)
  while($header.ReadLine()){}
  $bytes=[Text.Encoding]::ASCII.GetBytes("HTTP/1.1 200 OK`r`n`r`n")
  $stream.Write($bytes,0,$bytes.Length)
  $reader=[IO.StreamReader]::new($client.GetStream())
  if($reader.ReadLine() -notmatch '200'){throw 'No tunnel'}
  $null=$reader.ReadLine()
  if($scenario -eq 'timeout'){
   $bridge.Renew(1)
   Start-Sleep -Milliseconds 1200
  }else{
   $code=if($scenario -eq 'changed'){'FR'}else{''}
   try{Assert-Country}catch{if(!$bridge.Closed){throw}}
  }
  if(!$bridge.Closed){throw 'Not locked'}
  if(!$client.Client.Poll(1000000,[Net.Sockets.SelectMode]::SelectRead) -or $client.Available){throw 'Client remained open'}
  if(!$peer.Client.Poll(1000000,[Net.Sockets.SelectMode]::SelectRead) -or $peer.Available){throw 'Upstream remained open'}
  $connected=$false
  try{$extra=Connect-Local;$extra.Close();$connected=$true}catch{}
  if($connected){throw 'New connection after lock'}
  $peer.Close();$client.Close()
  "Tunnel closed and reconnection rejected: $scenario"
 }
}finally{
 $up.Stop()
 if($bridge){$bridge.Dispose()}
 Remove-Item -LiteralPath $pin
 [IO.Directory]::Delete($AppDir)
}
foreach($uiLanguage in 'ru','en'){
 $labels=@(1000,1001,2500,2501|ForEach-Object {(Get-Quality $_)[0]})
 if(($labels|Select-Object -Unique).Count -ne 3){throw 'Quality boundaries'}
 "$uiLanguage $labels"
}
