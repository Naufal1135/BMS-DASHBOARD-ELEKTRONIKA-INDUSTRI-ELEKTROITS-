param(
    # Folder yang diperiksa: dist/ hasil build, atau salinan yang diunduh dari URL publik.
    [string] $Target = 'dist',
    # Folder tempat .env.local dan uji-akses.local.env berada.
    [string] $EnvDir = (Join-Path $PSScriptRoot '..')
)
# Memeriksa hasil build sebelum/sesudah deploy tanpa mencetak nilai rahasia apa pun.
# Keluar dengan kode 1 bila ada pemeriksaan yang gagal.
$ErrorActionPreference = 'Stop'
$script:fail = $false
function Write-Result([string] $label, [bool] $ok, [string] $detail) {
    if (-not $ok) { $script:fail = $true }
    '{0,-34} {1,-6} {2}' -f $label, ($(if ($ok) { 'OK' } else { 'GAGAL' })), $detail
}

$files = @(Get-ChildItem -LiteralPath $Target -Recurse -File)
"Folder: $((Resolve-Path -LiteralPath $Target).Path) ($($files.Count) file)"
$texts = @($files | ForEach-Object { [IO.File]::ReadAllText($_.FullName) })

function Get-Count([string] $pattern) {
    $n = 0
    foreach ($t in $texts) { $n += [regex]::Matches($t, $pattern).Count }
    $n
}

function Read-EnvFile([string] $path) {
    $map = [ordered]@{}
    foreach ($line in Get-Content -LiteralPath $path) {
        if ($line -match '^\s*#' -or $line -notmatch '=') { continue }
        $k, $v = $line -split '=', 2
        $map[$k.Trim()] = $v.Trim().Trim('"').Trim("'")
    }
    $map
}

$pub = Read-EnvFile (Join-Path $EnvDir '.env.local')
$url = $pub['VITE_SUPABASE_URL']
$key = $pub['VITE_SUPABASE_PUBLISHABLE_KEY']
$extra = @($pub.Keys | Where-Object { $_ -notin 'VITE_SUPABASE_URL', 'VITE_SUPABASE_PUBLISHABLE_KEY' })
Write-Result '.env.local hanya 2 variabel publik' ($extra.Count -eq 0 -and $url -and $key) "variabel lain: $($extra.Count)"

# Teks 'sb_secret' / 'service_role' boleh muncul sebagai kode pengaman (supabase-js dan
# src/lib/supabase.ts menolak kunci semacam itu). Yang tidak boleh ada adalah nilai kuncinya.
foreach ($p in 'sb_secret', 'service_role') {
    $hit = @($files | Select-String -Pattern $p -SimpleMatch -List | Where-Object { $_ })
    '{0,-34} {1,-6} {2}' -f "Select-String '$p'", 'info', "$($hit.Count) file, $(Get-Count ([regex]::Escape($p))) teks literal di kode"
}
$n = Get-Count 'sb_secret_[A-Za-z0-9_\-]{8,}'
Write-Result 'nilai kunci sb_secret_...' ($n -eq 0) "$n kemunculan"
$n = Get-Count 'eyJ[A-Za-z0-9_\-]{10,}\.[A-Za-z0-9_\-]{10,}'
Write-Result 'JWT eyJ... (anon/service_role lama)' ($n -eq 0) "$n kemunculan"

$all = foreach ($t in $texts) { [regex]::Matches($t, 'sb_publishable_[A-Za-z0-9_\-]+') | ForEach-Object Value }
$uniq = @($all | Where-Object { $_ } | Sort-Object -Unique)
$same = ($uniq.Count -eq 1) -and ($uniq[0] -ceq $key)
Write-Result 'tepat 1 key sb_publishable_' $same "unik: $($uniq.Count), sama dengan .env.local: $same"

$urlN = Get-Count ([regex]::Escape($url))
$sbUrls = @(@(foreach ($t in $texts) { [regex]::Matches($t, 'https://[a-z0-9]+\.supabase\.co') | ForEach-Object Value }) | Where-Object { $_ } | Sort-Object -Unique)
Write-Result 'URL proyek Supabase' ($urlN -ge 1 -and $sbUrls.Count -eq 1) "$urlN kemunculan, URL *.supabase.co unik: $($sbUrls.Count)"

# Nilai dari file *.local lain (email/password akun uji) tidak boleh ikut terbawa.
$others = Get-ChildItem -LiteralPath $EnvDir -File -Force | Where-Object { $_.Name -like '*.local*' -and $_.Name -ne '.env.local' }
foreach ($f in $others) {
    $vals = Read-EnvFile $f.FullName
    foreach ($k in $vals.Keys) {
        $v = $vals[$k]
        if ($v.Length -lt 4) { continue }
        $n = Get-Count ([regex]::Escape($v))
        Write-Result "$($f.Name):$k" ($n -eq 0) "$n kemunculan"
    }
}

if ($script:fail) { 'HASIL: GAGAL, jangan deploy.'; exit 1 }
'HASIL: semua pemeriksaan rahasia lulus.'
