# Claude via Proxy 2.2.0 | Windows PowerShell 5.1
& {
    $ErrorActionPreference = 'Stop'
    $url = 'https://raw.githubusercontent.com/przzhk/claude-via-proxy/v2.2.0/install.ps1'
    $client = New-Object Net.WebClient
    $sha = [Security.Cryptography.SHA256]::Create()
    try {
        $bytes = $client.DownloadData($url)
        $actual = [BitConverter]::ToString($sha.ComputeHash($bytes)).Replace('-', '')
        if ($actual -ne '7E82A6BE04A2B0C3B1FE5A893951451B5B8ED00A6AC3E3AFF7F495A25FDB592A') { throw 'Installer SHA-256 mismatch.' }
        $source = [Text.Encoding]::UTF8.GetString($bytes).TrimStart([char]65279)
        & ([scriptblock]::Create($source))
    } finally {
        $sha.Dispose()
        $client.Dispose()
    }
}
