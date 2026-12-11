# Claude via Proxy 2.1.0 | Windows PowerShell 5.1
& {
    $ErrorActionPreference = 'Stop'
    $url = 'https://raw.githubusercontent.com/przzhk/claude-via-proxy/v2.1.0/install.ps1'
    $client = New-Object Net.WebClient
    $sha = [Security.Cryptography.SHA256]::Create()
    try {
        $bytes = $client.DownloadData($url)
        $actual = [BitConverter]::ToString($sha.ComputeHash($bytes)).Replace('-', '')
        if ($actual -ne '24A50B1AED31FF2D57A419ECDD51BB967B9DFB7A514F2C04F36DF67A116656EA') { throw 'Installer SHA-256 mismatch.' }
        $source = [Text.Encoding]::UTF8.GetString($bytes).TrimStart([char]65279)
        & ([scriptblock]::Create($source))
    } finally {
        $sha.Dispose()
        $client.Dispose()
    }
}
