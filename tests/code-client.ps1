# Never send a prompt. Check sockets and signed identities only if available.
$ErrorActionPreference='Stop'
$src=Join-Path (Split-Path $PSScriptRoot) src
$cs=foreach($file in 'Bridge.cs','DesktopGuard.cs','TcpMonitor.cs','WindowsSignals.cs'){[IO.File]::ReadAllText("$src\$file")}
Add-Type -TypeDefinition ($cs -join [Environment]::NewLine)
foreach($name in 'targets','guard'){. ([scriptblock]::Create([IO.File]::ReadAllText("$src\$name.ps1")))}
$temp=New-Item -ItemType Directory -Path (Join-Path $env:TEMP ([guid]::NewGuid()))
$watcher=[ViaProxy.CodeSignal]::new($temp.FullName)
try{
 $dir=New-Item -ItemType Directory -Path "$temp\claude-code\9.8.7\abcdef12" -Force
 if(!$watcher.Signal.WaitOne(3000)){throw 'New build not detected'}
 $null=New-Item -ItemType File -Path "$dir\pending"
 Rename-Item -LiteralPath "$dir\pending" -NewName claude.exe
 if(!$watcher.Signal.WaitOne(3000)){throw 'Helper rename not detected'}
}finally{
 $watcher.Dispose()
 foreach($leaf in 'claude-code\9.8.7\abcdef12\claude.exe','claude-code\9.8.7\abcdef12\pending','claude-code\9.8.7\abcdef12','claude-code\9.8.7','claude-code',''){
  $item=Join-Path $temp.FullName $leaf
  if(Test-Path -LiteralPath $item){Remove-Item -LiteralPath $item}
 }
}

$tcp=[ViaProxy.TcpMonitor]::new()
try{
 $method=$tcp.GetType().GetMethod('InPackage',[Reflection.BindingFlags]'NonPublic,Instance')
 $buf=$tcp.GetType().GetField('clientName',[Reflection.BindingFlags]'NonPublic,Instance').GetValue($tcp)
 if($method.Invoke($tcp,@([int]$PID,$buf))){throw 'PowerShell must be rejected'}
 if(!(Get-DesktopCodeFiles)){Write-Output 'No Desktop Code: live identity test skipped';return}
 if(!(Test-CvpGuard)){Write-Output 'Live test skipped: package rules missing';return}
 $count=0
 foreach($path in Get-DesktopCodeFiles){
  $file=[IO.File]::OpenRead($path)
  try{
   if(!$tcp.Registered($file)){throw 'Valid helper not registered'}
   if((Get-AuthenticodeSignature $path).Status -ne 'Valid'){throw 'Unsigned helper'}
  }finally{$file.Dispose()}
  foreach($p in Get-Process claude -ErrorAction SilentlyContinue|Where-Object Path -eq $path){
   if(!$method.Invoke($tcp,@([int]$p.Id,$buf))){throw 'Live helper rejected'}
   $count++
  }
 }
 "Verified signed helper(s), live processes: $count"
}finally{$tcp.Dispose()}
