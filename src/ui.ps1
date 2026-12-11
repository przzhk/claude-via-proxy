function Msg([string]$ru,[string]$en){
 if($uiLanguage -eq 'en'){return $en}
 return $ru
}
function Read-Language($folder){
 $path=Join-Path $folder 'language.txt'
 if((Test-Path $path) -and [IO.File]::ReadAllText($path).Trim() -eq 'en'){return 'en'}
 return 'ru'
}
function Get-Quality([int]$milliseconds){
 if($milliseconds -le 1000){return @((Msg 'быстро' 'fast'),'Green')}
 if($milliseconds -le 2500){return @((Msg 'нормально' 'normal'),'Cyan')}
 return @((Msg 'медленно' 'slow'),'Yellow')
}
