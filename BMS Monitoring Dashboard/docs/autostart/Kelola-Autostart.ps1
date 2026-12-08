<#
Mengelola autostart broker (task \ELIN BMS\Mosquitto 8884) dan Node-RED
(task \ELIN BMS\Node-RED 1881) yang dipasang oleh Pasang-Autostart.ps1.

  -Aksi Status      Status task, port 8884/1881, dan baris terakhir log peluncur.
                    Tidak perlu administrator.
  -Aksi Henti       Menghentikan kedua task beserta proses mosquitto/node-nya.
  -Aksi Mulai       Menyalakan kedua task (port 8884/1881 harus kosong).
  -Aksi MulaiUlang  Henti lalu Mulai, mis. setelah mengganti rahasia/sertifikat.
  -Aksi Copot       Henti, hapus kedua task dan peluncur di C:\ProgramData\ELIN-BMS.
                    Tambah -HapusRahasia untuk menghapus nodered-env.bin juga.
  -Aksi UjiSupabase Membuka nodered-env.bin, mencetak panjang/bentuk tiap nilai (bukan
                    isinya), lalu mengirim satu GET ke Supabase dengan kunci tersimpan.

Selain Status, jalankan dari Windows PowerShell "Run as administrator".
Catatan: Stop-ScheduledTask hanya mematikan peluncur (powershell.exe), sehingga
skrip ini juga mematikan proses anak lewat PID yang dicatat peluncur.
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [ValidateSet('Status', 'Henti', 'Mulai', 'MulaiUlang', 'Copot', 'UjiSupabase')]
    [string]$Aksi,
    [string]$ProjectDir = (Split-Path -Parent (Split-Path -Parent $PSScriptRoot)),
    [int]$MqttPort = 8884,
    [int]$Baris = 5,
    [switch]$HapusRahasia
)

$ErrorActionPreference = 'Stop'
$ProjectDir = [IO.Path]::GetFullPath($ProjectDir).TrimEnd('\')
$DataDir = Join-Path $env:ProgramData 'ELIN-BMS'
$TaskPath = '\ELIN BMS\'
$Layanan = @(
    @{ Task = 'Mosquitto 8884'; Kunci = 'Broker'; Proses = 'mosquitto'; Log = 'mqtt/.local/broker-autostart.launcher.log' },
    @{ Task = 'Node-RED 1881'; Kunci = 'NodeRed'; Proses = 'node'; Log = 'nodered/.local/node-red-autostart.launcher.log' }
)

function Test-Admin {
    $p = New-Object Security.Principal.WindowsPrincipal([Security.Principal.WindowsIdentity]::GetCurrent())
    return $p.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

function Get-PortAktif {
    Get-NetTCPConnection -State Listen -LocalPort $MqttPort, 1881 -ErrorAction SilentlyContinue |
        Sort-Object LocalPort, LocalAddress
}

function Show-Status {
    foreach ($l in $Layanan) {
        $task = Get-ScheduledTask -TaskPath $TaskPath -TaskName $l.Task -ErrorAction SilentlyContinue
        if (-not $task) { Write-Host ("Task {0}{1}: belum terpasang / tidak terlihat oleh akun ini" -f $TaskPath, $l.Task); continue }
        $info = Get-ScheduledTaskInfo -InputObject $task -ErrorAction SilentlyContinue
        Write-Host ("Task {0}{1}: {2}, terakhir jalan {3}, hasil 0x{4:X}" -f $TaskPath, $l.Task, $task.State,
            $info.LastRunTime, [int64]$info.LastTaskResult)
    }
    Write-Host ''
    Write-Host "Port Listen ($MqttPort dan 1881):"
    $port = Get-PortAktif
    if ($port) { $port | Select-Object LocalAddress, LocalPort, OwningProcess | Format-Table -AutoSize | Out-String | Write-Host }
    else { Write-Host '  (kosong)' }
    foreach ($l in $Layanan) {
        $log = Join-Path $ProjectDir $l.Log
        if (Test-Path -LiteralPath $log) {
            Write-Host "Log peluncur $($l.Log) ($Baris baris terakhir):"
            Get-Content -LiteralPath $log -Tail $Baris | ForEach-Object { Write-Host "  $_" }
        }
    }
}

function Stop-Layanan {
    foreach ($l in $Layanan) {
        $task = Get-ScheduledTask -TaskPath $TaskPath -TaskName $l.Task -ErrorAction SilentlyContinue
        if ($task -and $task.State -eq 'Running') {
            Stop-ScheduledTask -TaskPath $TaskPath -TaskName $l.Task
            Write-Host "Task $($l.Task) dihentikan."
        }
    }
    Start-Sleep -Seconds 2
    foreach ($l in $Layanan) {
        $pidFile = Join-Path $DataDir "run\$($l.Kunci).pid"
        if (-not (Test-Path -LiteralPath $pidFile)) { continue }
        $angka = 0
        [void][int]::TryParse((Get-Content -LiteralPath $pidFile -Raw).Trim(), [ref]$angka)
        $p = if ($angka -gt 0) { Get-Process -Id $angka -ErrorAction SilentlyContinue } else { $null }
        if ($p -and $p.ProcessName -eq $l.Proses) {
            Stop-Process -Id $angka -Force
            Write-Host "Proses $($l.Proses) PID $angka dihentikan."
        }
        Remove-Item -LiteralPath $pidFile -Force -ErrorAction SilentlyContinue
    }
}

function Start-Layanan {
    $sibuk = @(Get-PortAktif)
    if ($sibuk.Count -gt 0) {
        $daftarPid = ($sibuk | Select-Object -ExpandProperty OwningProcess -Unique) -join ', '
        throw "Port $MqttPort/1881 masih dipakai PID $daftarPid. Tutup broker/Node-RED manual atau jalankan -Aksi Henti dulu."
    }
    Start-ScheduledTask -TaskPath $TaskPath -TaskName $Layanan[0].Task
    Start-Sleep -Seconds 5
    Start-ScheduledTask -TaskPath $TaskPath -TaskName $Layanan[1].Task
    Write-Host 'Kedua task dinyalakan. Menunggu 30 s...'
    Start-Sleep -Seconds 30
    Show-Status
}

if ($Aksi -ne 'Status' -and -not (Test-Admin)) {
    throw "Aksi $Aksi perlu Windows PowerShell yang dibuka dengan 'Run as administrator'."
}

switch ($Aksi) {
    'Status' { Show-Status }
    'Henti' { Stop-Layanan; Show-Status }
    'Mulai' { Start-Layanan }
    'MulaiUlang' { Stop-Layanan; Start-Sleep -Seconds 3; Start-Layanan }
    'UjiSupabase' {
        $bin = Join-Path $DataDir 'nodered-env.bin'
        if (-not (Test-Path -LiteralPath $bin)) { throw "File rahasia tidak ada: $bin" }
        Write-Host ("File rahasia: {0}, diubah {1}" -f $bin, (Get-Item -LiteralPath $bin).LastWriteTime)
        Add-Type -AssemblyName System.Security
        $terbuka = [Security.Cryptography.ProtectedData]::Unprotect(
            [IO.File]::ReadAllBytes($bin), [Text.Encoding]::UTF8.GetBytes('ELIN-BMS-NodeRED-v1'),
            [Security.Cryptography.DataProtectionScope]::LocalMachine)
        $data = [Text.Encoding]::UTF8.GetString($terbuka) | ConvertFrom-Json
        [Array]::Clear($terbuka, 0, $terbuka.Length)
        $url = [string]$data.SUPABASE_URL
        $kunci = [string]$data.SUPABASE_SECRET_KEY
        Write-Host ("NODE_RED_ADMIN_HASH        : panjang {0}, bcrypt={1}" -f ([string]$data.NODE_RED_ADMIN_HASH).Length, ([string]$data.NODE_RED_ADMIN_HASH -match '^\$2[aby]\$'))
        Write-Host ("NODE_RED_CREDENTIAL_SECRET : panjang {0}" -f ([string]$data.NODE_RED_CREDENTIAL_SECRET).Length)
        Write-Host ("SUPABASE_URL               : {0}" -f $url)
        Write-Host ("SUPABASE_SECRET_KEY        : panjang {0}, awalan sb_secret_={1}, ada spasi/kontrol={2}" -f $kunci.Length, $kunci.StartsWith('sb_secret_'), ($kunci -match '[\s\x00-\x1f]'))
        $data = $null
        [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
        try {
            $r = Invoke-WebRequest -UseBasicParsing -UserAgent 'elin-bms-uji' -Headers @{ apikey = $kunci } `
                -Uri "$url/rest/v1/battery_readings?select=sample_id&limit=1"
            Write-Host "Uji GET battery_readings: HTTP $($r.StatusCode)"
        } catch {
            $resp = $_.Exception.Response
            if ($resp) { Write-Host "Uji GET battery_readings: HTTP $([int]$resp.StatusCode) $($_.ErrorDetails.Message)" }
            else { Write-Host "Uji GET gagal: $($_.Exception.Message)" }
        }
        $kunci = $null
    }
    'Copot' {
        Stop-Layanan
        foreach ($l in $Layanan) {
            if (Get-ScheduledTask -TaskPath $TaskPath -TaskName $l.Task -ErrorAction SilentlyContinue) {
                Unregister-ScheduledTask -TaskPath $TaskPath -TaskName $l.Task -Confirm:$false
                Write-Host "Task $TaskPath$($l.Task) dihapus."
            }
        }
        try {
            $svc = New-Object -ComObject Schedule.Service
            $svc.Connect()
            $svc.GetFolder('\').DeleteFolder('ELIN BMS', 0)
        } catch { }
        Remove-Item -LiteralPath (Join-Path $DataDir 'Start-LayananBms.ps1') -Force -ErrorAction SilentlyContinue
        Remove-Item -LiteralPath (Join-Path $DataDir 'run') -Recurse -Force -ErrorAction SilentlyContinue
        if ($HapusRahasia) {
            Remove-Item -LiteralPath $DataDir -Recurse -Force -ErrorAction SilentlyContinue
            Write-Host "Folder $DataDir beserta file rahasia dihapus."
        } else {
            Write-Host "File rahasia tetap di $DataDir\nodered-env.bin (hapus dengan -HapusRahasia)."
        }
        Write-Host 'Broker dan Node-RED kembali dijalankan manual (docs/TAHAP2_MQTT_NODE_RED.md).'
    }
}
