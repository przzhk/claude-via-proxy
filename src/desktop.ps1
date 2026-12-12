# Only signed MSIX files are moved out of staging. This never starts an installer.
function Get-DesktopArchitecture {
 $cpu=if($env:PROCESSOR_ARCHITEW6432){$env:PROCESSOR_ARCHITEW6432}else{$env:PROCESSOR_ARCHITECTURE}
 # x64 PowerShell running under emulation on ARM reports AMD64.
 $native=Get-ItemPropertyValue 'HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager\Environment' PROCESSOR_ARCHITECTURE -ErrorAction SilentlyContinue
 if($native){$cpu=$native}
 switch($cpu){
  'AMD64'{return 'x64'}
  'ARM64'{return 'arm64'}
  default{throw (Msg 'Нужна Windows x64 или ARM64.' 'Requires Windows x64 or ARM64.')}
 }
}
function Assert-DesktopPackage([string]$path,[string]$arch){
 $signature=Get-AuthenticodeSignature -LiteralPath $path
 if($signature.Status -ne 'Valid' -or $signature.SignerCertificate.GetNameInfo('SimpleName',$false) -ne 'Anthropic, PBC'){
  throw (Msg 'Подпись Anthropic не подтверждена.' 'Anthropic signature verification failed.')
 }
 Add-Type -AssemblyName System.IO.Compression.FileSystem
 $zip=[IO.Compression.ZipFile]::OpenRead($path)
 try{
  $entry=$zip.GetEntry('AppxManifest.xml')
  if(!$entry -or $entry.Length -gt 2097152){throw 'MSIX manifest missing'}
  $reader=[IO.StreamReader]::new($entry.Open())
  try{$id=([xml]$reader.ReadToEnd()).Package.Identity}finally{$reader.Dispose()}
  if($id.Name -ne 'Claude' -or $id.ProcessorArchitecture -ne $arch -or $id.Publisher -notlike '*Anthropic, PBC*'){throw 'Unexpected Claude MSIX identity'}
  return ([version]$id.Version).ToString()
 }finally{$zip.Dispose()}
}
function Receive-DesktopPackage($arch,$path){
 $uri=[uri]"https://claude.ai/api/desktop/win32/$arch/msix/latest/redirect"
 for($hop=0;$hop -lt 5;$hop++){
  if($uri.Scheme -ne 'https' -or $uri.Host -notin 'claude.ai','downloads.claude.ai' -or !$uri.IsDefaultPort -or $uri.UserInfo){throw 'Unexpected download origin'}
  $req=[Net.HttpWebRequest]::Create($uri)
  $req.AllowAutoRedirect=$false
  $req.Timeout=30000
  $req.ReadWriteTimeout=60000
  $res=$req.GetResponse()
  try{
   if([int]$res.StatusCode -in 301,302,303,307,308){
    $uri=[uri]::new($uri,$res.Headers['Location'])
    continue
   }
   if([int]$res.StatusCode -ne 200 -or $res.ContentLength -gt 1GB){throw 'Unexpected MSIX response'}
   $inputStream=$res.GetResponseStream()
   $out=[IO.File]::Open($path,'CreateNew','Write','None')
   try{
    $buffer=New-Object byte[] 131072
    $refresh=[Diagnostics.Stopwatch]::StartNew()
    while(($count=$inputStream.Read($buffer,0,$buffer.Length)) -gt 0){
     if($out.Length+$count -gt 1GB){throw 'MSIX too large'}
     $out.Write($buffer,0,$count)
     if($refresh.ElapsedMilliseconds -ge 500){
      Write-Progress -Activity 'Claude Desktop' -Status "$([int]($out.Length/1MB)) MB"
      $refresh.Restart()
     }
    }
    if($res.ContentLength -ge 0 -and $res.ContentLength -ne $out.Length){throw 'Incomplete download'}
   }finally{$out.Dispose();Write-Progress -Activity 'Claude Desktop' -Completed}
   return
  }finally{$res.Dispose()}
 }
 throw 'Too many redirects'
}
function Save-Desktop {
 $arch=Get-DesktopArchitecture
 Section "Claude Desktop · Windows $arch · Anthropic"
 Say (Msg 'Загрузка последнего MSIX с claude.ai…' 'Downloading the latest MSIX from claude.ai…')
 $downloads=Join-Path ([Environment]::GetFolderPath('UserProfile')) Downloads
 $null=[IO.Directory]::CreateDirectory($downloads)
 $tmp=Join-Path $downloads ("cvp-"+[guid]::NewGuid().ToString('N')+'.msix')
 try{
  Receive-DesktopPackage $arch $tmp
  $ver=Assert-DesktopPackage $tmp $arch
  $dest=Join-Path $downloads "Claude-$ver-$arch.msix"
  if(Test-Path -LiteralPath $dest){
   if((Get-FileHash -LiteralPath $dest).Hash -ne (Get-FileHash -LiteralPath $tmp).Hash){throw 'Another file with this name exists'}
  }else{[IO.File]::Move($tmp,$dest)}
  Say (Msg 'Подпись Anthropic проверена.' 'Anthropic signature verified.') Green
  Say $dest
  Say (Msg 'Откройте MSIX для установки. Отключите запуск после установки.' 'Open the MSIX to install. Uncheck Launch when ready.')
 }catch{
  Say (Msg 'Загрузка не завершена. Официальный сайт: https://claude.com/download' 'Download failed. Official website: https://claude.com/download') Yellow
  throw
 }finally{if(Test-Path -LiteralPath $tmp){Remove-Item -LiteralPath $tmp -Force}}
}
