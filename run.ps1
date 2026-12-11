# Claude via Proxy 2.0.8 | Windows PowerShell 5.1
& {
    $ErrorActionPreference = 'Stop'
    $url = 'https://raw.githubusercontent.com/przzhk/claude-via-proxy/v2.0.8/install.ps1'
    $client = New-Object Net.WebClient
    $sha = [Security.Cryptography.SHA256]::Create()
    try {
        $bytes = $client.DownloadData($url)
        $actual = [BitConverter]::ToString($sha.ComputeHash($bytes)).Replace('-', '')
        if ($actual -ne 'D184828F3446FAFCC90EECB533AF9D348A6046B6ADD1B1D01238899C2763DE25') { throw 'Installer SHA-256 mismatch.' }
        $source = [Text.Encoding]::UTF8.GetString($bytes).TrimStart([char]65279)
        & ([scriptblock]::Create($source))
    } finally {
        $sha.Dispose()
        $client.Dispose()
    }
}
