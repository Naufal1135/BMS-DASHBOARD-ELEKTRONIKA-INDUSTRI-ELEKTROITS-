param(
    [string]$BrokerIPv4 = '127.0.0.1',
    [string]$OpenSsl = 'C:/Program Files/Git/usr/bin/openssl.exe',
    [ValidateSet('broker', 'broker-lan')]
    [string]$CertificateName = 'broker'
)

$ErrorActionPreference = 'Stop'
if ($BrokerIPv4 -notmatch '^\d{1,3}(\.\d{1,3}){3}$') {
    throw 'Gunakan alamat IPv4 broker.'
}
$address = [System.Net.IPAddress]::Parse($BrokerIPv4).ToString()
if (-not (Test-Path -LiteralPath $OpenSsl)) { throw 'Isi -OpenSsl dengan lokasi openssl.exe.' }

$local = Join-Path $PSScriptRoot '.local'
$cert = Join-Path $local "$CertificateName.pem"
$key = Join-Path $local "$CertificateName.key"
if ((Test-Path -LiteralPath $cert) -or (Test-Path -LiteralPath $key)) {
    throw 'Sertifikat atau kunci sudah ada di mqtt/.local. Pindahkan secara sengaja sebelum membuat pengganti.'
}

New-Item -ItemType Directory -Path $local -Force | Out-Null
$san = 'DNS:localhost,IP:127.0.0.1'
if ($address -ne '127.0.0.1') { $san += ",IP:$address" }
& $OpenSsl req -x509 -newkey rsa:2048 -nodes -days 365 -subj '/CN=BMS-MQTT' `
    -addext "subjectAltName=$san" -keyout $key -out $cert
if ($LASTEXITCODE -ne 0) { throw 'OpenSSL gagal membuat sertifikat broker.' }
Write-Output $cert
