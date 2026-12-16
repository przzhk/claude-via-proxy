function Get-DesktopCodeFiles {
 $root=Join-Path ([Environment]::GetFolderPath('LocalApplicationData')) 'Claude-Data\claude_pzs8sxrjxfjjc\claude-code'
 if(![IO.Directory]::Exists($root)){return}
 foreach($version in [IO.Directory]::EnumerateDirectories($root)){
  if([IO.Path]::GetFileName($version) -notmatch '^\d+(\.\d+){2,3}$' -or ([IO.File]::GetAttributes($version) -band [IO.FileAttributes]::ReparsePoint)){continue}
  foreach($build in [IO.Directory]::EnumerateDirectories($version)){
   if([IO.Path]::GetFileName($build) -notmatch '^[a-f0-9]{8,64}$' -or ([IO.File]::GetAttributes($build) -band [IO.FileAttributes]::ReparsePoint)){continue}
   $path=[IO.Path]::Combine($build,'claude.exe')
   if([IO.File]::Exists($path) -and !([IO.File]::GetAttributes($path) -band [IO.FileAttributes]::ReparsePoint)){
    $path
   }
  }
 }
}
function Get-CvpTargets($Package){
 $files=@(Get-ChildItem -LiteralPath $Package.InstallLocation -Recurse -Filter *.exe -File -ErrorAction Stop)
 if(!($files | Where-Object Name -eq 'claude.exe')){throw 'No Claude Desktop executable in the registered package.'}
 $targets=@{}
 foreach($group in ($files | Group-Object BaseName)){
  foreach($exe in $group.Group){
   $key="$($Package.Version)-$($exe.BaseName)"
   if($group.Count -gt 1){
    $algo=[Security.Cryptography.SHA256]::Create()
    try{
     $relative=$exe.FullName.Substring($Package.InstallLocation.Length).ToLowerInvariant()
     $suffix=[BitConverter]::ToString($algo.ComputeHash([Text.Encoding]::UTF8.GetBytes($relative))).Replace('-','').Substring(0,16)
    }finally{$algo.Dispose()}
    $key+="-$suffix"
   }
   if($targets.ContainsKey($key)){throw 'Ambiguous package file'}
   $targets[$key]=$exe.FullName
  }
 }
 if($Package.PackageFullName){
  foreach($path in Get-DesktopCodeFiles){
   $sha=[Security.Cryptography.SHA256]::Create()
   try{$suffix=[BitConverter]::ToString($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes($path.ToLowerInvariant()))).Replace('-','').Substring(0,24)}
   finally{$sha.Dispose()}
   $targets["DesktopCode-$suffix"]=$path
  }
 }
 return $targets
}
