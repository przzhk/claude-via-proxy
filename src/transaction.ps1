function Set-AtomicBytes([string]$Path,[byte[]]$Bytes){
 $temp=$Path+'.'+[guid]::NewGuid().ToString('N')+'.new'
 $backup=$temp+'.prev'
 try{
  [IO.File]::WriteAllBytes($temp,$Bytes)
  if([IO.File]::Exists($Path)){
   if(([IO.File]::GetAttributes($Path) -band [IO.FileAttributes]::ReparsePoint)){throw 'Refusing a linked target'}
   [IO.File]::Replace($temp,$Path,$backup)
  }else{[IO.File]::Move($temp,$Path)}
 }finally{
  [IO.File]::Delete($temp)
  [IO.File]::Delete($backup)
 }
}
function Assert-NotOlder($Root,[version]$Candidate){
 $file=Join-Path $Root version.txt
 if([IO.File]::Exists($file)){
  $old=[IO.File]::ReadAllText($file).Trim() -as [version]
  if($old -and $old -gt $Candidate){throw 'A newer launcher is installed. Download the latest menu.'}
 }
}
function Invoke-VerifiedCommit($Root,$Changes,[scriptblock]$Validate){
 $lock=[IO.File]::Open((Join-Path $Root 'commit.lock'),'OpenOrCreate','ReadWrite','None')
 $undo=@{}
 $done=[Collections.Generic.Stack[string]]::new()
 try{
  if($Changes.Contains('version.txt')){
   Assert-NotOlder $Root ([Text.Encoding]::UTF8.GetString($Changes['version.txt']).Trim([char]65279))
  }
  foreach($name in $Changes.Keys){
   if($name -notin 'config.json','country.txt','proxy.ico','firewall.ps1','launch.ps1','version.txt','launch.previous.ps1','manifest.json'){throw 'Invalid payload'}
   $path=Join-Path $Root $name
   if([IO.File]::Exists($path)){$undo[$name]=[IO.File]::ReadAllBytes($path)}else{$undo[$name]=$null}
   Set-AtomicBytes $path $Changes[$name]
   $done.Push($name)
   if(![Collections.StructuralComparisons]::StructuralEqualityComparer.Equals([IO.File]::ReadAllBytes($path),[byte[]]$Changes[$name])){throw 'Write verification failed'}
  }
  & $Validate
 }catch{
  $reason=$_
  foreach($name in $done){
   $path=Join-Path $Root $name
   if($null -eq $undo[$name]){[IO.File]::Delete($path)}else{Set-AtomicBytes $path $undo[$name]}
  }
  throw $reason
 }finally{$lock.Dispose()}
}
function Get-ComponentManifest($Changes){
 $hash=[Security.Cryptography.SHA256]::Create()
 try{
  $list=[ordered]@{}
  foreach($name in 'launch.ps1','firewall.ps1','proxy.ico','version.txt'){
   $list[$name]=[BitConverter]::ToString($hash.ComputeHash([byte[]]$Changes[$name])).Replace('-','')
  }
  return ,([Text.Encoding]::UTF8.GetBytes(($list|ConvertTo-Json -Compress)))
 }finally{$hash.Dispose()}
}
function Test-Components($Root){
 try{
  $manifest=[IO.File]::ReadAllText("$Root\manifest.json")|ConvertFrom-Json
  foreach($name in 'launch.ps1','firewall.ps1','proxy.ico','version.txt'){
   if((Get-FileHash -LiteralPath "$Root\$name" -Algorithm SHA256 -ErrorAction Stop).Hash -ne $manifest.$name){return $false}
  }
  return $true
 }catch{return $false}
}
