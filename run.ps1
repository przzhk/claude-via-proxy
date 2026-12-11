# Claude via Proxy 2.0.0 | Windows PowerShell 5.1
& {
    $ErrorActionPreference = 'Stop'
    $url = 'https://raw.githubusercontent.com/przzhk/claude-via-proxy/v2.0.0/install.ps1'
    $client = New-Object Net.WebClient
    $sha = [Security.Cryptography.SHA256]::Create()
    try {
        $bytes = $client.DownloadData($url)
        $actual = [BitConverter]::ToString($sha.ComputeHash($bytes)).Replace('-', '')
        if ($actual -ne 'FFB989A7DADC17D3A2A91D3F0E6134503372A7C37D54DD6C367C4D0DEE534F1B') { throw 'Installer SHA-256 mismatch.' }
        $source = [Text.Encoding]::UTF8.GetString($bytes).TrimStart([char]65279)
        & ([scriptblock]::Create($source))
    } finally {
        $sha.Dispose()
        $client.Dispose()
    }
}
