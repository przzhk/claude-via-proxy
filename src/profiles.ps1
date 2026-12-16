# Saved profiles are encrypted as one versioned document, separately from the active connection.
function Read-Vault {
 $file=Join-Path $dir profiles.dpapi
 if(!(Test-Path -LiteralPath $file)){return}
 $plain=[Security.Cryptography.ProtectedData]::Unprotect([IO.File]::ReadAllBytes($file),$null,'CurrentUser')
 try{
  $book=[Text.Encoding]::UTF8.GetString($plain)|ConvertFrom-Json
  if($book.Schema -ne 1){throw 'Unknown profile schema'}
  foreach($entry in $book.Items){
   if($entry.Id -notmatch '^[0-9a-f]{32}$' -or $entry.Name -notmatch '^[^\p{C}]{1,36}$'){throw 'Invalid profile data'}
   $entry
  }
 }finally{[Array]::Clear($plain,0,$plain.Length)}
}
function Write-Vault([array]$Items){
 $json=@{Schema=1;Items=@($Items)}|ConvertTo-Json -Depth 8 -Compress
 $plain=[Text.Encoding]::UTF8.GetBytes($json)
 try{
  $bytes=[Security.Cryptography.ProtectedData]::Protect($plain,$null,'CurrentUser')
  Set-AtomicBytes (Join-Path $dir profiles.dpapi) $bytes
 }finally{[Array]::Clear($plain,0,$plain.Length)}
}
function New-ProfileRecord($config,[string]$name){
 if($name -notmatch '^[^\p{C}]{1,36}$'){throw (Msg 'Название от 1 до 36 символов.' 'Use 1 to 36 characters.')}
 $id=[guid]::NewGuid().ToString('N')
 $copy=$config|ConvertTo-Json -Depth 6|ConvertFrom-Json
 $copy|Add-Member -NotePropertyName ProfileId -NotePropertyValue $id -Force
 [pscustomobject]@{Id=$id;Name=$name;Config=$copy}
}
function Import-ActiveProfile {
 if(Test-Path "$dir\profiles.dpapi"){return}
 $active=[IO.File]::ReadAllText($cfgPath)|ConvertFrom-Json
 $entry=New-ProfileRecord $active (Msg 'Основной' 'Default')
 Write-Vault @($entry)
}
function Get-ProfileIndex($items,$active){
 for($i=0;$i -lt $items.Count;$i++){
  if($active.ProfileId -eq $items[$i].Id){return $i}
  if(!$active.ProfileId){
   $p=$items[$i].Config
   if($active.ProxyHost -eq $p.ProxyHost -and $active.ProxyPort -eq $p.ProxyPort -and $active.ProxyPass -ceq $p.ProxyPass -and $active.ProxyUser -ceq $p.ProxyUser -and (Get-ProxyProtocol $active) -eq (Get-ProxyProtocol $p)){return $i}
  }
 }
 return -1
}
function Manage-Profiles {
 Assert-NotOlder $dir '__VERSION__'
 Import-ActiveProfile
 while($true){
  $items=@(Read-Vault)
  $active=[IO.File]::ReadAllText($cfgPath)|ConvertFrom-Json
  $index=Get-ProfileIndex $items $active
  Section (Msg 'Мои прокси' 'My proxies')
  for($i=0;$i -lt $items.Count;$i++){
   $label=$items[$i].Name
   $type=(Get-ProxyProtocol $items[$i].Config).ToUpperInvariant()
   if($index -eq $i){Say "● $($i+1)   $label · $type" Green}else{Say "  $($i+1)   $label · $type"}
  }
  Bar
  Action-Line 1 (Msg 'Переключить' 'Switch')
  Action-Line 2 (Msg 'Добавить' 'Add')
  Action-Line 3 (Msg 'Проверить все' 'Test all')
  Action-Line 4 (Msg 'Удалить' 'Delete') Yellow
  Action-Line 0 (Msg 'Назад' 'Back')
  $key=Read-Host (Msg '  Выбор' '  Choice')
  if(!$key -or $key -eq '0'){return}
  if($key -eq '2'){
   $name=(Read-Host (Msg '  Название' '  Name')).Trim()
   if(!$name){continue}
   if($items.Name -contains $name){Say (Msg 'Название занято.' 'Name in use.') Yellow;continue}
   $c=Read-ProxyLine
   if(!$c){continue}
   $record=New-ProfileRecord $c $name
   Setup -Check -RestoreConfig $record.Config -ProfileTest
   Write-Vault ($items+@($record))
   if(Confirm-Change (Msg 'Использовать сейчас?' 'Activate now?')){Setup -RestoreConfig $record.Config}
  }elseif($key -eq '3'){
   foreach($entry in $items){
    Say $entry.Name Cyan
    try{Setup -Check -RestoreConfig $entry.Config -ProfileTest}catch{Say (Msg 'Проверка не пройдена' 'Check failed') Yellow}
   }
  }elseif($key -in '1','4'){
   $n=[int](Read-Host (Msg '  Номер профиля' '  Profile number'))-1
   if($n -lt 0 -or $n -ge $items.Count -or $n -eq $index){Say (Msg 'Выберите другой профиль.' 'Select a different profile.') Yellow;continue}
   if($key -eq '1'){Setup -RestoreConfig $items[$n].Config}
   elseif(Confirm-Change (Msg 'Удалить этот профиль?' 'Remove this profile?')){
    $id=$items[$n].Id
    Write-Vault @($items|Where-Object Id -ne $id)
   }
  }
 }
}
