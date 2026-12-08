<#
Memasang autostart broker Mosquitto proyek (TLS 8884) dan Node-RED BMS (editor 1881)
sebagai dua Scheduled Task Windows: akun SYSTEM, trigger At startup.

Jalankan dari Windows PowerShell yang dibuka dengan "Run as administrator" oleh akun
yang biasa menjalankan Node-RED (USER), supaya skrip bisa membaca
nodered/.local/credential-secret.clixml (terenkripsi DPAPI milik akun itu).

Yang dilakukan:
1. Memeriksa keberadaan file yang dibutuhkan (isinya tidak dicetak).
2. Membuat C:\ProgramData\ELIN-BMS dengan ACL hanya SYSTEM + Administrators.
3. Menyalin Start-LayananBms.ps1 ke folder tersebut.
4. Mengumpulkan rahasia Node-RED, lalu menyimpannya terenkripsi DPAPI LocalMachine
   di C:\ProgramData\ELIN-BMS\nodered-env.bin. Tidak ada rahasia yang ditulis ke folder
   proyek atau dicetak ke layar.
5. Mendaftarkan task \ELIN BMS\Mosquitto 8884 dan \ELIN BMS\Node-RED 1881 (-Force
   menimpa task lama dengan nama sama).
6. Dengan -MulaiSekarang: menyalakan kedua task bila port 8884/1881 sedang kosong.

Contoh:
  .\docs\autostart\Pasang-Autostart.ps1 -MulaiSekarang
  .\docs\autostart\Pasang-Autostart.ps1 -PakaiRahasiaLama   # hanya perbarui task/peluncur
  # Bila menempel ke prompt tidak bisa: tekan Copy pada secret key di Supabase, lalu
  .\docs\autostart\Pasang-Autostart.ps1 -SupabaseUrl https://<ref>.supabase.co -KunciDariClipboard
#>
#Requires -RunAsAdministrator
[CmdletBinding()]
param(
    [string]$ProjectDir = (Split-Path -Parent (Split-Path -Parent $PSScriptRoot)),
    [string]$BrokerConfig = 'mqtt/.local/mosquitto-lan.conf',
    [int]$MqttPort = 8884,
    [string]$MqttHost = '127.0.0.1',
    [string]$CaPath = '',
    [string]$Mosquitto = 'C:\Program Files\mosquitto\mosquitto.exe',
    [string]$NodeExe = '',
    [string]$NodeRedJs = '',
    [string]$SupabaseUrl = '',
    [switch]$KunciDariClipboard,
    [switch]$PakaiRahasiaLama,
    [switch]$MulaiSekarang
)

$ErrorActionPreference = 'Stop'
$ProjectDir = [IO.Path]::GetFullPath($ProjectDir).TrimEnd('\')
$DataDir = Join-Path $env:ProgramData 'ELIN-BMS'
$TaskPath = '\ELIN BMS\'
$TaskBroker = 'Mosquitto 8884'
$TaskNodeRed = 'Node-RED 1881'
$EditorPort = 1881

function Resolve-ProyekPath([string]$Path) {
    if ([IO.Path]::IsPathRooted($Path)) { return [IO.Path]::GetFullPath($Path) }
    return [IO.Path]::GetFullPath((Join-Path $ProjectDir $Path))
}

function Assert-Ada([string]$Path, [string]$Keterangan) {
    if (-not (Test-Path -LiteralPath $Path)) { throw "$Keterangan tidak ditemukan: $Path" }
    Write-Host ("  [ok] {0}: {1}" -f $Keterangan, $Path)
}

function ConvertTo-TeksBiasa($Nilai) {
    if ($null -eq $Nilai) { return $null }
    if ($Nilai -is [securestring]) {
        $bstr = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($Nilai)
        try { return [Runtime.InteropServices.Marshal]::PtrToStringBSTR($bstr) }
        finally { [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($bstr) }
    }
    if ($Nilai -is [pscredential]) { return $Nilai.GetNetworkCredential().Password }
    if ($Nilai -is [string]) { return $Nilai }
    return $null
}

function Read-Rahasia([string]$Prompt) {
    return ConvertTo-TeksBiasa (Read-Host -Prompt $Prompt -AsSecureString)
}

function Get-NilaiKonfigurasi([string]$ConfPath, [string]$Kunci) {
    foreach ($baris in Get-Content -LiteralPath $ConfPath) {
        if ($baris -match "^\s*$Kunci\s+(.+?)\s*$") { return $Matches[1] }
    }
    return $null
}

Write-Host "Folder proyek: $ProjectDir"
Write-Host '1) Memeriksa file'
$conf = Resolve-ProyekPath $BrokerConfig
Assert-Ada $conf 'Konfigurasi broker'
Assert-Ada $Mosquitto 'mosquitto.exe'
if (-not $NodeExe) {
    $cmd = Get-Command node.exe -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($cmd) { $NodeExe = $cmd.Source } else { $NodeExe = 'C:\Program Files\nodejs\node.exe' }
}
Assert-Ada $NodeExe 'node.exe'
if (-not $NodeRedJs) { $NodeRedJs = Join-Path $env:APPDATA 'npm\node_modules\node-red\red.js' }
Assert-Ada $NodeRedJs 'red.js Node-RED (isi -NodeRedJs bila terpasang di lokasi lain)'
Assert-Ada (Resolve-ProyekPath 'nodered/settings.cjs') 'Settings Node-RED'
Assert-Ada (Resolve-ProyekPath 'nodered/.local') 'User directory Node-RED'
$sumberPeluncur = Join-Path $PSScriptRoot 'Start-LayananBms.ps1'
Assert-Ada $sumberPeluncur 'Peluncur'

if ($CaPath) {
    $caTampil = Resolve-ProyekPath $CaPath
} else {
    $caRel = Get-NilaiKonfigurasi $conf 'cafile'
    if (-not $caRel) { $caRel = Get-NilaiKonfigurasi $conf 'certfile' }
    if (-not $caRel) { throw 'cafile/certfile tidak ada di konfigurasi broker. Isi -CaPath.' }
    $caTampil = Resolve-ProyekPath $caRel
}
Assert-Ada $caTampil 'Sertifikat yang dipakai Node-RED untuk verifikasi TLS (BMS_MQTT_CA_PATH)'

Write-Host "2) Menyiapkan $DataDir (akses hanya SYSTEM dan Administrators)"
New-Item -ItemType Directory -Force -Path $DataDir | Out-Null
$acl = New-Object System.Security.AccessControl.DirectorySecurity
$acl.SetAccessRuleProtection($true, $false)
foreach ($sid in 'S-1-5-18', 'S-1-5-32-544') {
    $identitas = New-Object System.Security.Principal.SecurityIdentifier $sid
    $aturan = New-Object System.Security.AccessControl.FileSystemAccessRule(
        $identitas, 'FullControl', 'ContainerInherit,ObjectInherit', 'None', 'Allow')
    $acl.AddAccessRule($aturan)
}
Set-Acl -LiteralPath $DataDir -AclObject $acl
New-Item -ItemType Directory -Force -Path (Join-Path $DataDir 'run') | Out-Null

Write-Host '3) Menyalin peluncur'
$peluncur = Join-Path $DataDir 'Start-LayananBms.ps1'
Copy-Item -LiteralPath $sumberPeluncur -Destination $peluncur -Force

$fileRahasia = Join-Path $DataDir 'nodered-env.bin'
if ($PakaiRahasiaLama -and (Test-Path -LiteralPath $fileRahasia)) {
    Write-Host '4) Memakai file rahasia yang sudah ada'
} else {
    Write-Host '4) Mengumpulkan rahasia Node-RED (nilai tidak ditampilkan)'
    $adminHash = $null
    $fileHash = Resolve-ProyekPath 'nodered/.local/admin.hash'
    if (Test-Path -LiteralPath $fileHash) {
        $kandidat = (Get-Content -LiteralPath $fileHash -Raw).Trim()
        if ($kandidat -match '^\$2[aby]\$\d{2}\$[./A-Za-z0-9]{53}$') {
            $adminHash = $kandidat
            Write-Host '  NODE_RED_ADMIN_HASH        : dari nodered/.local/admin.hash'
        }
        $kandidat = $null
    }
    if (-not $adminHash) {
        $adminHash = Read-Rahasia 'Hash admin-bms (hasil node-red admin hash-pw)'
        if ($adminHash -notmatch '^\$2[aby]\$\d{2}\$') { throw 'Hash admin tidak berformat bcrypt ($2b$...).' }
        Write-Host '  NODE_RED_ADMIN_HASH        : diketik'
    }

    $credSecret = $null
    $fileCred = Resolve-ProyekPath 'nodered/.local/credential-secret.clixml'
    if (Test-Path -LiteralPath $fileCred) {
        try {
            $credSecret = ConvertTo-TeksBiasa (Import-Clixml -LiteralPath $fileCred)
        } catch {
            Write-Warning "credential-secret.clixml tidak bisa dibuka oleh akun ini ($($_.Exception.GetType().Name))."
        }
        if ($credSecret) { Write-Host '  NODE_RED_CREDENTIAL_SECRET : dari nodered/.local/credential-secret.clixml' }
    }
    if (-not $credSecret) {
        Write-Host '  Isi frasa enkripsi kredensial yang SAMA dengan yang dipakai Node-RED sekarang.'
        $credSecret = Read-Rahasia 'Frasa enkripsi kredensial Node-RED'
        if (-not $credSecret) { throw 'Frasa enkripsi kredensial kosong.' }
        Write-Host '  NODE_RED_CREDENTIAL_SECRET : diketik'
    }

    if ($SupabaseUrl) { $supabaseUrl = $SupabaseUrl } else { $supabaseUrl = Read-Host -Prompt 'Project URL HTTPS Supabase' }
    $supabaseUrl = $supabaseUrl.Trim().TrimEnd('/')
    if ($supabaseUrl -notmatch '^https://[a-z0-9.-]+(:\d+)?$') { throw 'SUPABASE_URL harus berbentuk https://<ref>.supabase.co' }
    Write-Host "  SUPABASE_URL               : $supabaseUrl"
    if ($KunciDariClipboard) {
        # Kunci diambil dari clipboard (salin dengan tombol Copy di Supabase sebelum menjalankan
        # skrip), lalu clipboard dikosongkan. Isinya tidak dicetak.
        $supabaseKey = [string](Get-Clipboard -Raw)
        try {
            Add-Type -AssemblyName System.Windows.Forms
            [Windows.Forms.Clipboard]::Clear()
            Write-Host '  Clipboard sudah dikosongkan.'
        } catch {
            Write-Warning 'Clipboard tidak bisa dikosongkan otomatis. Salin teks lain untuk menimpanya.'
        }
    } else {
        $supabaseKey = Read-Rahasia 'Secret key Supabase sb_secret_...'
    }
    if ($supabaseKey) { $supabaseKey = $supabaseKey.Trim() }
    if (-not $supabaseKey -or -not $supabaseKey.StartsWith('sb_secret_')) {
        throw 'SUPABASE_SECRET_KEY harus diawali sb_secret_ (dengan -KunciDariClipboard: salin kunci dengan tombol Copy dulu).'
    }
    Write-Host "  Panjang secret key: $($supabaseKey.Length) karakter (kunci utuh biasanya sekitar 40)."
    if ($supabaseKey.Length -lt 30) {
        throw ('Kunci hanya {0} karakter, kemungkinan versi tersamar dari dashboard (sb_secret_ + 8 karakter). ' -f $supabaseKey.Length) +
            'Di Supabase: Project Settings > API Keys > Secret keys, tekan tombol Copy pada kunci, lalu jalankan skrip lagi. Tidak ada yang disimpan.'
    }

    Add-Type -AssemblyName System.Security
    $json = [ordered]@{
        NODE_RED_ADMIN_HASH        = $adminHash
        NODE_RED_CREDENTIAL_SECRET = $credSecret
        SUPABASE_URL               = $supabaseUrl
        SUPABASE_SECRET_KEY        = $supabaseKey
    } | ConvertTo-Json -Compress
    $byte = [Text.Encoding]::UTF8.GetBytes($json)
    $entropi = [Text.Encoding]::UTF8.GetBytes('ELIN-BMS-NodeRED-v1')
    $sandi = [Security.Cryptography.ProtectedData]::Protect(
        $byte, $entropi, [Security.Cryptography.DataProtectionScope]::LocalMachine)
    [IO.File]::WriteAllBytes($fileRahasia, $sandi)
    [Array]::Clear($byte, 0, $byte.Length)
    $json = $null; $adminHash = $null; $credSecret = $null; $supabaseKey = $null
    Write-Host "  Tersimpan terenkripsi: $fileRahasia"
}

Write-Host '5) Mendaftarkan Scheduled Task'
$powershell = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
$dasar = "-NoProfile -NonInteractive -ExecutionPolicy Bypass -File `"$peluncur`" -ProjectDir `"$ProjectDir`" -BrokerConfig `"$BrokerConfig`""
$argBroker = "$dasar -Layanan Broker -Mosquitto `"$Mosquitto`""
$argNodeRed = "$dasar -Layanan NodeRed -NodeExe `"$NodeExe`" -NodeRedJs `"$NodeRedJs`" -MqttPort $MqttPort -MqttHost `"$MqttHost`""
if ($CaPath) { $argNodeRed += " -CaPath `"$CaPath`"" }

$principal = New-ScheduledTaskPrincipal -UserId 'NT AUTHORITY\SYSTEM' -LogonType ServiceAccount -RunLevel Highest
$trigger = New-ScheduledTaskTrigger -AtStartup
$settings = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries `
    -ExecutionTimeLimit ([TimeSpan]::Zero) -MultipleInstances IgnoreNew `
    -RestartCount 3 -RestartInterval (New-TimeSpan -Minutes 1) -Priority 5

$daftar = @(
    @{ Nama = $TaskBroker; Arg = $argBroker; Ket = 'Broker Mosquitto proyek (TLS 8884, loopback + IP LAN). Dipasang oleh docs/autostart/Pasang-Autostart.ps1.' },
    @{ Nama = $TaskNodeRed; Arg = $argNodeRed; Ket = 'Node-RED BMS (editor 127.0.0.1:1881, MQTT 8884 -> Supabase). Dipasang oleh docs/autostart/Pasang-Autostart.ps1.' }
)
foreach ($t in $daftar) {
    $aksi = New-ScheduledTaskAction -Execute $powershell -Argument $t.Arg -WorkingDirectory $ProjectDir
    Register-ScheduledTask -TaskPath $TaskPath -TaskName $t.Nama -Action $aksi -Trigger $trigger `
        -Principal $principal -Settings $settings -Description $t.Ket -Force | Out-Null
    Write-Host "  [ok] $TaskPath$($t.Nama)"
}

if ($MulaiSekarang) {
    Write-Host '6) Menyalakan task'
    $sibuk = @(Get-NetTCPConnection -State Listen -LocalPort $MqttPort, $EditorPort -ErrorAction SilentlyContinue)
    if ($sibuk.Count -gt 0) {
        $daftarPid = ($sibuk | Select-Object -ExpandProperty OwningProcess -Unique) -join ', '
        Write-Warning (("Port {0}/{1} masih dipakai proses PID {2} (broker/Node-RED manual?). " -f $MqttPort, $EditorPort, $daftarPid) +
            'Tutup terminal manual itu, lalu jalankan: .\docs\autostart\Kelola-Autostart.ps1 -Aksi Mulai')
    } else {
        Start-ScheduledTask -TaskPath $TaskPath -TaskName $TaskBroker
        Start-Sleep -Seconds 5
        Start-ScheduledTask -TaskPath $TaskPath -TaskName $TaskNodeRed
        Write-Host '  Menunggu 30 s agar Node-RED selesai start...'
        Start-Sleep -Seconds 30
        Get-NetTCPConnection -State Listen -LocalPort $MqttPort, $EditorPort -ErrorAction SilentlyContinue |
            Select-Object LocalAddress, LocalPort, OwningProcess | Format-Table -AutoSize
    }
}

Write-Host ''
Write-Host 'Selesai. Cek kapan saja dengan: .\docs\autostart\Kelola-Autostart.ps1 -Aksi Status'
Write-Host 'Log: mqtt/.local/broker-autostart.*.log dan nodered/.local/node-red-autostart.*.log'
