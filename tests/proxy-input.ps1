$ErrorActionPreference='Stop'
. ([scriptblock]::Create([IO.File]::ReadAllText("$PSScriptRoot\..\src\ui.ps1")))
. ([scriptblock]::Create([IO.File]::ReadAllText("$PSScriptRoot\..\src\protocol.ps1")))
. ([scriptblock]::Create([IO.File]::ReadAllText("$PSScriptRoot\..\src\setup.ps1")))
$ep='203.0.113.18:8080'
foreach($line in "http://abc:def@$ep","abc:def@$ep","$ep@abc:def","$($ep):abc:def","abc:def:$ep","$ep abc def","203.0.113.18, 8080, abc, def","https://abc:def@$ep/","203.0.113.18|8080|abc|def","203.0.113.18;8080;abc;def"){
 $c=Convert-ProxyLine $line
 if($c.ProxyUser -cne 'abc' -or $c.ProxyHost -ne '203.0.113.18' -or $c.ProxyPort -ne 8080 -or $c.ProxyTls -ne $line.StartsWith('https://')){throw 'parse failed'}
 if(([Net.NetworkCredential]::new('x',(ConvertTo-SecureString $c.ProxyPass))).Password -cne 'def'){throw 'pass failed'}
}
foreach($line in $ep,"http://$ep/","[::1]:8080"){
 $c=Convert-ProxyLine $line
 if($c.ProxyUser -or $c.ProxyPass -or $c.ProxyPort -ne 8080){throw 'no-auth failed'}
}
foreach($line in "abc:d@e:f@$ep","$ep@abc:d@e:f"){
 $c=Convert-ProxyLine $line
 if(([Net.NetworkCredential]::new('x',(ConvertTo-SecureString $c.ProxyPass))).Password -cne 'd@e:f'){throw 'special characters failed'}
}
foreach($line in '','socks4://1.2.3.4:1080','example.org:80','1.2.3.4:0','1.2.3.4:77777','1.2.3.4:80:user','300.1.2.3:8888'){
 $rejected=$false
 try{$null=Convert-ProxyLine $line}catch{$rejected=$true}
 if(!$rejected){throw "invalid entry accepted: $line"}
}
'22 parser cases passed'
foreach($prefix in 'socks5','socks5h','SOCKS5'){
 foreach($body in $ep,"abc:def@$ep","$($ep):abc:def"){
  $c=Convert-ProxyLine "$($prefix)://$body"
  if((Get-ProxyProtocol $c) -ne 'socks5' -or $c.ProxyHost -ne '203.0.113.18' -or $c.ProxyPort -ne 8080 -or $c.ProxyTls){throw 'SOCKS parsing failed'}
 }
}
if((Get-ProxyProtocol @{}) -ne 'http' -or (Get-ProxyProtocol @{ProxyTls=$true}) -ne 'https'){throw 'legacy settings failed'}
try{$null=Convert-ProxyLine ("socks5://alice:"+('x'*256)+"@$ep");throw 'oversize'}catch{if($_.Exception.Message -notmatch '255'){throw}}
'12 protocol cases passed'
$inputs=[Collections.Generic.Queue[string]]::new()
foreach($value in 'invalid','abc:def@203.0.113.18:8080','n','203.0.113.18:8080:abc:correct',''){$inputs.Enqueue($value)}
function Read-Host($Prompt,[switch]$AsSecureString){
 $v=$inputs.Dequeue()
 if($AsSecureString){throw 'The one-line prompt must be visible'}
 return $v
}
function Section($caption){}
function Say($msg,$color){
 if($msg -match 'correct|abc:def'){throw 'secret echoed'}
}
$p=Read-ProxyLine
if($inputs.Count -or !$p.ProxyUser -or ([Net.NetworkCredential]::new('x',(ConvertTo-SecureString $p.ProxyPass))).Password -cne 'correct'){throw 'confirmation failed'}
'Retry and confirmation passed'
