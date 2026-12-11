# Claude via Proxy 2.0.1 | Windows PowerShell 5.1
& {
    $ErrorActionPreference = 'Stop'
    $url = 'https://raw.githubusercontent.com/przzhk/claude-via-proxy/v2.0.1/install.ps1'
    $client = New-Object Net.WebClient
    $sha = [Security.Cryptography.SHA256]::Create()
    try {
        $bytes = $client.DownloadData($url)
        $actual = [BitConverter]::ToString($sha.ComputeHash($bytes)).Replace('-', '')
        if ($actual -ne '231551908FE07F3724B7C38ADC5D69904171EC9B8A1375084B0846704A68347F') { throw 'Installer SHA-256 mismatch.' }
        $source = [Text.Encoding]::UTF8.GetString($bytes).TrimStart([char]65279)
        & ([scriptblock]::Create($source))
    } finally {
        $sha.Dispose()
        $client.Dispose()
    }
}
