[CmdletBinding()]
param(
    [string]$ArduinoCli = 'C:/Users/USER/AppData/Local/Programs/Arduino IDE/resources/app/lib/backend/resources/arduino-cli.exe',
    [string]$ArduinoConfig = (Join-Path $env:USERPROFILE '.arduinoIDE/arduino-cli.yaml')
)

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$local = Join-Path $PSScriptRoot '.local'
$privateConfig = Join-Path $local 'bms_network_config.h'
$nimble = Join-Path $local 'libraries/NimBLE-Arduino-2.6.0'
if (-not (Test-Path -LiteralPath $privateConfig)) {
    throw 'Salin bms_network_config.example.h ke firmware/.local/bms_network_config.h dan isi konfigurasi lokal.'
}
if (-not (Test-Path -LiteralPath (Join-Path $nimble 'library.properties'))) {
    throw 'Ekstrak NimBLE-Arduino versi 2.6.0 ke firmware/.local/libraries sebelum build.'
}
$sketch = Join-Path $local 'BmsGateway'
New-Item -ItemType Directory -Path $sketch -Force | Out-Null
Copy-Item -LiteralPath (Join-Path $root 'main.cpp'),$privateConfig -Destination $sketch -Force
New-Item -ItemType File -Path (Join-Path $sketch 'BmsGateway.ino') -Force | Out-Null
$board = 'esp32:esp32:esp32:PartitionScheme=min_spiffs,FlashMode=dio,FlashSize=4M'
& $ArduinoCli --config-file $ArduinoConfig compile --fqbn $board --library $nimble --jobs 4 --build-path (Join-Path $local 'build') $sketch
if ($LASTEXITCODE -ne 0) { throw "Build firmware gagal (Arduino CLI $LASTEXITCODE)." }
