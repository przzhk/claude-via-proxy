function Get-ProxyProtocol($Settings){
 if(!$Settings.ProxyProtocol){
  if($Settings.ProxyTls){return 'https'}
  return 'http'
 }
 $scheme=([string]$Settings.ProxyProtocol).ToLowerInvariant()
 if($scheme -eq 'socks5h'){return 'socks5'}
 if($scheme -notin 'http','https','socks5'){throw (Msg 'Нужен HTTP, HTTPS или SOCKS5.' 'Use HTTP, HTTPS or SOCKS5.')}
 return $scheme
}
