<#
Peluncur layanan BMS untuk Scheduled Task (akun SYSTEM, trigger At startup).

Dipasang oleh Pasang-Autostart.ps1 ke C:\ProgramData\ELIN-BMS\ dan dijalankan dari sana.
Jangan menjalankan file ini secara manual selagi broker/Node-RED manual masih hidup.

- Broker  : menunggu IP LAN pada baris `listener` muncul, lalu menjalankan
            mosquitto.exe -c <BrokerConfig> dengan folder kerja = folder proyek,
            sehingga path relatif (mqtt/.local/...) di konfigurasi tetap berlaku.
- NodeRed : membaca rahasia terenkripsi (DPAPI LocalMachine) dari DataDir, mengisi
            variabel lingkungan proses, lalu menjalankan Node-RED.

Bila proses anak berhenti, peluncur menyalakannya lagi (jeda 10 s, naik sampai 5 menit
bila berhenti berulang kali). Log ditulis ke mqtt/.local dan nodered/.local.
File ini sengaja hanya berisi karakter ASCII karena Windows PowerShell 5.1 membaca
.ps1 tanpa BOM sebagai ANSI.
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [ValidateSet('Broker', 'NodeRed')]
    [string]$Layanan,

    [Parameter(Mandatory = $true)]
    [string]$ProjectDir,

    [string]$BrokerConfig = 'mqtt/.local/mosquitto-lan.conf',
    [string]$Mosquitto = 'C:\Program Files\mosquitto\mosquitto.exe',
    [string]$NodeExe = 'C:\Program Files\nodejs\node.exe',
    [string]$NodeRedJs = '',
    [string]$NodeRedSettings = 'nodered/settings.cjs',
    [string]$NodeRedUserDir = 'nodered/.local',
    [int]$MqttPort = 8884,
    [string]$MqttHost = '127.0.0.1',
    [string]$CaPath = '',
    [string]$DataDir = (Join-Path $env:ProgramData 'ELIN-BMS'),
    [int]$TungguIpDetik = 300
)

$ErrorActionPreference = 'Stop'
$ProjectDir = $ProjectDir.TrimEnd('\')
Set-Location -LiteralPath $ProjectDir

function Resolve-ProyekPath([string]$Path) {
    if ([IO.Path]::IsPathRooted($Path)) { return [IO.Path]::GetFullPath($Path) }
    return [IO.Path]::GetFullPath((Join-Path $ProjectDir $Path))
}

if ($Layanan -eq 'Broker') {
    $logDir = Resolve-ProyekPath 'mqtt/.local'
    $namaLog = 'broker-autostart'
    $namaProses = 'mosquitto'
} else {
    $logDir = Resolve-ProyekPath $NodeRedUserDir
    $namaLog = 'node-red-autostart'
    $namaProses = 'node'
}
$launcherLog = Join-Path $logDir "$namaLog.launcher.log"
$outLog = Join-Path $logDir "$namaLog.out.log"
$errLog = Join-Path $logDir "$namaLog.err.log"
$runDir = Join-Path $DataDir 'run'
$pidFile = Join-Path $runDir "$Layanan.pid"

function Write-Log([string]$Pesan) {
    $baris = '{0:yyyy-MM-dd HH:mm:ss} [{1}] {2}' -f (Get-Date), $Layanan, $Pesan
    try { Add-Content -LiteralPath $launcherLog -Value $baris -Encoding UTF8 } catch { }
}

function Move-LogLama([string]$Path, [long]$BatasByte = 0) {
    if (-not (Test-Path -LiteralPath $Path)) { return }
    if ($BatasByte -gt 0 -and (Get-Item -LiteralPath $Path).Length -lt $BatasByte) { return }
    Move-Item -LiteralPath $Path -Destination "$Path.prev" -Force
}

function Get-NilaiKonfigurasi([string]$ConfPath, [string]$Kunci) {
    foreach ($baris in Get-Content -LiteralPath $ConfPath) {
        if ($baris -match "^\s*$Kunci\s+(.+?)\s*$") { return $Matches[1] }
    }
    return $null
}

function Get-AlamatListener([string]$ConfPath) {
    $hasil = @()
    foreach ($baris in Get-Content -LiteralPath $ConfPath) {
        if ($baris -match '^\s*listener\s+\d+\s+(\S+)') { $hasil += $Matches[1] }
    }
    return $hasil
}

function Wait-AlamatLan([string[]]$Alamat) {
    $lewati = @('127.0.0.1', '0.0.0.0', '::', '::1', 'localhost')
    $perlu = @($Alamat | Where-Object { $lewati -notcontains $_ -and $_ -match '^\d{1,3}(\.\d{1,3}){3}$' })
    if ($perlu.Count -eq 0) { return }
    $batas = (Get-Date).AddSeconds($TungguIpDetik)
    foreach ($ip in $perlu) {
        $sudahLog = $false
        while ($true) {
            $ada = Get-NetIPAddress -IPAddress $ip -ErrorAction SilentlyContinue |
                Where-Object { $_.AddressState -eq 'Preferred' }
            if ($ada) { break }
            if ((Get-Date) -gt $batas) {
                Write-Log "IP $ip belum ada setelah $TungguIpDetik s. Broker tetap dicoba (listener LAN akan gagal bila IP berubah)."
                break
            }
            if (-not $sudahLog) { Write-Log "Menunggu IP $ip tersedia..."; $sudahLog = $true }
            Start-Sleep -Seconds 5
        }
    }
}

function Test-FileBroker([string]$ConfPath) {
    # Mosquitto hanya menulis "Unable to open ..." bila akun SYSTEM tidak boleh membaca
    # file. mosquitto_passwd membuat file passwords dengan ACL khusus pembuatnya.
    foreach ($kunci in 'password_file', 'acl_file', 'certfile', 'keyfile', 'cafile') {
        $nilai = Get-NilaiKonfigurasi $ConfPath $kunci
        if (-not $nilai) { continue }
        $path = Resolve-ProyekPath $nilai
        try {
            $f = [IO.File]::Open($path, 'Open', 'Read', 'ReadWrite')
            $f.Dispose()
        } catch {
            $galat = $_.Exception
            while ($galat.InnerException) { $galat = $galat.InnerException }
            Write-Log ("{0} tidak terbaca oleh {1}: {2} ({3}). Perbaiki dari PowerShell akun pemilik file: icacls `"{2}`" /inheritance:r /grant *S-1-5-18:(R)" -f
                $kunci, [Security.Principal.WindowsIdentity]::GetCurrent().Name, $path, $galat.GetType().Name)
        }
    }
}

function Stop-ProsesLama {
    if (-not (Test-Path -LiteralPath $pidFile)) { return }
    $pidLama = 0
    [void][int]::TryParse((Get-Content -LiteralPath $pidFile -Raw).Trim(), [ref]$pidLama)
    if ($pidLama -gt 0) {
        $p = Get-Process -Id $pidLama -ErrorAction SilentlyContinue
        if ($p -and $p.ProcessName -eq $namaProses) {
            Write-Log "Menghentikan proses lama PID $pidLama yang tertinggal."
            Stop-Process -Id $pidLama -Force -ErrorAction SilentlyContinue
            Start-Sleep -Seconds 2
        }
    }
    Remove-Item -LiteralPath $pidFile -Force -ErrorAction SilentlyContinue
}

New-Item -ItemType Directory -Force -Path $logDir, $runDir | Out-Null
Move-LogLama $launcherLog 1MB
Write-Log "Peluncur mulai (PID $PID, akun $([Security.Principal.WindowsIdentity]::GetCurrent().Name))."

$conf = Resolve-ProyekPath $BrokerConfig
if (-not (Test-Path -LiteralPath $conf)) {
    Write-Log "Konfigurasi broker tidak ditemukan: $conf"
    exit 2
}

if ($Layanan -eq 'Broker') {
    if (-not (Test-Path -LiteralPath $Mosquitto)) { Write-Log "mosquitto.exe tidak ditemukan: $Mosquitto"; exit 2 }
    # Tanpa -v, mosquitto di Windows tidak menulis log ke mana pun. Peluncur membuat
    # salinan konfigurasi di DataDir\run (ACL SYSTEM+Administrators) dengan tambahan
    # log_dest stderr. Path relatif tetap diselesaikan terhadap folder kerja proyek.
    $confJalan = Join-Path $runDir 'broker.conf'
    $exe = $Mosquitto
    $argumen = @('-c', "`"$confJalan`"")
    $alamatListener = Get-AlamatListener $conf
} else {
    if (-not (Test-Path -LiteralPath $NodeExe)) { Write-Log "node.exe tidak ditemukan: $NodeExe"; exit 2 }
    if (-not $NodeRedJs -or -not (Test-Path -LiteralPath $NodeRedJs)) { Write-Log "red.js Node-RED tidak ditemukan: $NodeRedJs"; exit 2 }

    $fileRahasia = Join-Path $DataDir 'nodered-env.bin'
    if (-not (Test-Path -LiteralPath $fileRahasia)) { Write-Log "File rahasia tidak ada: $fileRahasia. Jalankan ulang Pasang-Autostart.ps1."; exit 3 }
    try {
        Add-Type -AssemblyName System.Security
        $entropi = [Text.Encoding]::UTF8.GetBytes('ELIN-BMS-NodeRED-v1')
        $terbuka = [Security.Cryptography.ProtectedData]::Unprotect(
            [IO.File]::ReadAllBytes($fileRahasia), $entropi,
            [Security.Cryptography.DataProtectionScope]::LocalMachine)
        $data = [Text.Encoding]::UTF8.GetString($terbuka) | ConvertFrom-Json
        [Array]::Clear($terbuka, 0, $terbuka.Length)
    } catch {
        Write-Log "Gagal membuka file rahasia: $($_.Exception.Message)"
        exit 3
    }
    foreach ($nama in 'NODE_RED_ADMIN_HASH', 'NODE_RED_CREDENTIAL_SECRET', 'SUPABASE_URL', 'SUPABASE_SECRET_KEY') {
        $nilai = $data.$nama
        if (-not $nilai) { Write-Log "Nilai $nama kosong di file rahasia."; exit 3 }
        [Environment]::SetEnvironmentVariable($nama, [string]$nilai, 'Process')
    }
    $data = $null

    if (-not $CaPath) {
        $CaPath = Get-NilaiKonfigurasi $conf 'cafile'
        if (-not $CaPath) { $CaPath = Get-NilaiKonfigurasi $conf 'certfile' }
    }
    if (-not $CaPath) { Write-Log 'Tidak menemukan cafile/certfile di konfigurasi broker. Isi -CaPath.'; exit 2 }
    $CaPath = Resolve-ProyekPath $CaPath
    if (-not (Test-Path -LiteralPath $CaPath)) { Write-Log "Sertifikat CA tidak ditemukan: $CaPath"; exit 2 }

    [Environment]::SetEnvironmentVariable('BMS_MQTT_HOST', $MqttHost, 'Process')
    [Environment]::SetEnvironmentVariable('BMS_MQTT_PORT', [string]$MqttPort, 'Process')
    [Environment]::SetEnvironmentVariable('BMS_MQTT_CA_PATH', $CaPath, 'Process')
    Write-Log "MQTT ${MqttHost}:$MqttPort, CA $CaPath"

    $exe = $NodeExe
    $argumen = @(
        "`"$NodeRedJs`"",
        '--userDir', "`"$(Resolve-ProyekPath $NodeRedUserDir)`"",
        '--settings', "`"$(Resolve-ProyekPath $NodeRedSettings)`""
    )
}

$jeda = 10
while ($true) {
    Stop-ProsesLama
    if ($Layanan -eq 'Broker') {
        Wait-AlamatLan $alamatListener
        Test-FileBroker $conf
        $isi = @(
            "# Dibuat otomatis oleh Start-LayananBms.ps1 dari $conf saat start. Jangan diedit.",
            'log_dest stderr',
            'log_type error', 'log_type warning', 'log_type notice', 'log_type information',
            'log_timestamp_format %Y-%m-%dT%H:%M:%S'
        ) + @(Get-Content -LiteralPath $conf)
        [IO.File]::WriteAllLines($confJalan, [string[]]$isi, (New-Object Text.UTF8Encoding $false))
    }
    Move-LogLama $outLog
    Move-LogLama $errLog

    try {
        $proses = Start-Process -FilePath $exe -ArgumentList $argumen -WorkingDirectory $ProjectDir `
            -NoNewWindow -PassThru -RedirectStandardOutput $outLog -RedirectStandardError $errLog
        $null = $proses.Handle
        Set-Content -LiteralPath $pidFile -Value $proses.Id -Encoding ASCII
        Write-Log "Proses $namaProses mulai, PID $($proses.Id)."
        $mulai = Get-Date
        $proses.WaitForExit()
        Write-Log "Proses $namaProses berhenti, kode keluar $($proses.ExitCode). Lihat $errLog"
        if (((Get-Date) - $mulai).TotalMinutes -ge 5) { $jeda = 10 } else { $jeda = [Math]::Min($jeda * 2, 300) }
    } catch {
        Write-Log "Gagal menjalankan ${exe}: $($_.Exception.Message)"
        $jeda = [Math]::Min($jeda * 2, 300)
    }
    Remove-Item -LiteralPath $pidFile -Force -ErrorAction SilentlyContinue
    Write-Log "Mencoba lagi dalam $jeda s."
    Start-Sleep -Seconds $jeda
}
