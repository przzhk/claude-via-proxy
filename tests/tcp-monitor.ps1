# Local-only checks. Simulate a detection without opening an external connection or pausing a real process.
$ErrorActionPreference='Stop'
$root=Join-Path (Split-Path $PSScriptRoot) src
$code=[IO.File]::ReadAllText("$root\TcpMonitor.cs")
$code=$code.Replace('!DirectConnection()','false').Replace('Suspended=protection.Hold()','Suspended=1')
if($code.Contains('protection.Hold(')){throw 'Test isolation failed'}
$source=[IO.File]::ReadAllText("$root\Bridge.cs")+[Environment]::NewLine+[IO.File]::ReadAllText("$root\DesktopGuard.cs")+[Environment]::NewLine+$code
Add-Type -TypeDefinition $source -IgnoreWarnings -WarningAction SilentlyContinue
foreach($address in '127.0.0.1','::1','::ffff:127.0.0.1','192.0.2.1','2001:db8::1','::ffff:192.0.2.1'){
 $bytes=[ipaddress]::Parse($address).GetAddressBytes()
 $local=[ViaProxy.TcpMonitor]::Local($bytes,0,($bytes.Length -eq 16))
 if($local -ne ($address -match '127\.0\.0\.1|^::1$')){throw 'Wrong loopback classification'}
}
$bridge=[ViaProxy.Bridge]::new('127.0.0.1',1,'','',0,'http',$true)
$watch=[ViaProxy.TcpMonitor]::new()
try{
 $watch.Start($bridge)
 if(!$watch.Signal.WaitOne(2000)){throw 'No signal'}
 $watch.Dispose()
 if(!$bridge.Closed -or $watch.Suspended -ne 1 -or $watch.Failed){throw 'Containment path failed'}
 'TCP address classification, alarm and tunnel shutdown OK'
}finally{$watch.Dispose();$bridge.Dispose()}
