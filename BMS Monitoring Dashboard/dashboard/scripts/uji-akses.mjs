// Uji akses melalui Data API Supabase yang sebenarnya, memakai publishable key
// (seperti browser). Jalankan dari folder dashboard/:
//
//   npm run uji-akses
//
// Membaca .env.local (URL + publishable key) dan uji-akses.local.env (email &
// password dua akun uji). Tidak mencetak password atau token.
import { existsSync } from 'node:fs'
import { createClient } from '@supabase/supabase-js'

for (const file of ['.env.local', 'uji-akses.local.env']) {
  if (existsSync(file)) process.loadEnvFile(file)
}

const url = process.env.VITE_SUPABASE_URL
const key = process.env.VITE_SUPABASE_PUBLISHABLE_KEY
const deviceId = process.env.UJI_DEVICE_ID || 'bms-test'
const akun1 = { email: process.env.UJI_AKUN1_EMAIL, password: process.env.UJI_AKUN1_PASSWORD }
const akun2 = { email: process.env.UJI_AKUN2_EMAIL, password: process.env.UJI_AKUN2_PASSWORD }

for (const [name, value] of Object.entries({
  VITE_SUPABASE_URL: url,
  VITE_SUPABASE_PUBLISHABLE_KEY: key,
  UJI_AKUN1_EMAIL: akun1.email,
  UJI_AKUN1_PASSWORD: akun1.password,
  UJI_AKUN2_EMAIL: akun2.email,
  UJI_AKUN2_PASSWORD: akun2.password,
})) {
  if (!value || value.includes('GANTI')) {
    console.error(`Variabel ${name} belum diisi (lihat .env.example dan uji-akses.example.env).`)
    process.exit(2)
  }
}

const results = []
function check(skenario, lulus, detail) {
  results.push({ skenario, lulus: lulus ? 'LULUS' : 'GAGAL', detail })
}
const newClient = () =>
  createClient(url, key, { auth: { persistSession: false, autoRefreshToken: false } })

const dummyRow = () => ({
  device_id: deviceId,
  sample_id: `test-uji-akses-${Date.now()}`,
  schema_version: 1,
  measured_at: new Date().toISOString(),
  soc_pct: 50,
  pack_voltage_v: 51,
  pack_current_a: -1,
  mos_temperature_c: 30,
})
const rows = (r) => (r.error ? `error ${r.error.code ?? ''} ${r.error.message}` : `${r.data?.length ?? 0} baris`)
const deniedOrEmpty = (r) => !!r.error || (r.data?.length ?? 0) === 0
const writeBlocked = (r) => !!r.error || (r.data?.length ?? 0) === 0

// ---------- 1. Tanpa login ----------
{
  const c = newClient()
  const read = await c.from('battery_readings').select('sample_id').limit(5)
  check('Tanpa login: baca battery_readings', deniedOrEmpty(read), rows(read))
  const dev = await c.from('devices').select('device_id')
  check('Tanpa login: baca devices', deniedOrEmpty(dev), rows(dev))
  const ins = await c.from('battery_readings').insert(dummyRow())
  check('Tanpa login: INSERT telemetri ditolak', !!ins.error, ins.error ? `error ${ins.error.code}` : 'BERHASIL MENULIS!')
}

// ---------- 2. Akun pertama ----------
{
  const c = newClient()
  const login = await c.auth.signInWithPassword(akun1)
  check('Akun 1: login', !login.error, login.error?.message ?? 'ok')
  if (!login.error) {
    const dev = await c.from('devices').select('device_id').eq('device_id', deviceId)
    check(`Akun 1: melihat perangkat ${deviceId}`, !dev.error && dev.data.length === 1, rows(dev))
    const read = await c
      .from('battery_readings')
      .select('sample_id,measured_at')
      .eq('device_id', deviceId)
      .order('measured_at', { ascending: false })
      .limit(1)
    check('Akun 1: membaca sampel terbaru', !read.error && read.data.length === 1,
      read.error ? rows(read) : `terbaru ${read.data[0]?.sample_id ?? '-'} @ ${read.data[0]?.measured_at ?? '-'}`)
    const ins = await c.from('battery_readings').insert(dummyRow())
    check('Akun 1 (sesi dashboard): INSERT ditolak', !!ins.error, ins.error ? `error ${ins.error.code}` : 'BERHASIL MENULIS!')
    const upd = await c.from('battery_readings').update({ soc_pct: 1 }).eq('device_id', deviceId).select()
    check('Akun 1 (sesi dashboard): UPDATE ditolak', writeBlocked(upd), rows(upd))
    const del = await c.from('battery_readings').delete().eq('device_id', deviceId).select()
    check('Akun 1 (sesi dashboard): DELETE ditolak', writeBlocked(del), rows(del))
    await c.auth.signOut({ scope: 'local' })
  }
}

// ---------- 3. Akun kedua ----------
{
  const c = newClient()
  const login = await c.auth.signInWithPassword(akun2)
  check('Akun 2: login', !login.error, login.error?.message ?? 'ok')
  if (!login.error) {
    const dev = await c.from('devices').select('device_id')
    check('Akun 2: tidak melihat perangkat', !dev.error && dev.data.length === 0, rows(dev))
    const read = await c.from('battery_readings').select('sample_id').limit(5)
    check('Akun 2: tidak melihat telemetri', !read.error && read.data.length === 0, rows(read))
    const acc = await c.from('device_access').select('device_id')
    check('Akun 2: tidak punya baris device_access', !acc.error && acc.data.length === 0, rows(acc))
    const ins = await c.from('battery_readings').insert(dummyRow())
    check('Akun 2: INSERT ditolak', !!ins.error, ins.error ? `error ${ins.error.code}` : 'BERHASIL MENULIS!')
    await c.auth.signOut({ scope: 'local' })
  }
}

console.table(results)
const failed = results.filter((r) => r.lulus === 'GAGAL').length
console.log(failed ? `${failed} skenario GAGAL.` : `Semua ${results.length} skenario LULUS.`)
process.exit(failed ? 1 : 0)
