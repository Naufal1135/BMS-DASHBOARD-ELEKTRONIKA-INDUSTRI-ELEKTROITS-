import { describe, expect, it } from 'vitest'
import {
  STALE_AFTER_MS,
  currentDirection,
  dataStatus,
  formatAge,
  mergeHistory,
  toChartPoints,
} from './status'
import type { Reading } from './types'

const NOW = Date.parse('2026-12-07T08:30:00Z')

function reading(sample_id: string, secondsAgo: number, soc = 50): Reading {
  const t = new Date(NOW - secondsAgo * 1000).toISOString()
  return {
    device_id: 'bms-test',
    sample_id,
    schema_version: 1,
    measured_at: t,
    received_at: t,
    soc_pct: soc,
    pack_voltage_v: 51.8,
    pack_current_a: -4.25,
    mos_temperature_c: 33.4,
  }
}

describe('dataStatus', () => {
  it('loading sebelum query pertama selesai', () => {
    expect(dataStatus(null, false, NOW)).toBe('loading')
  })
  it('"Belum ada data" saat hasil kosong', () => {
    expect(dataStatus(null, true, NOW)).toBe('empty')
  })
  it('segar sampai tepat 30 detik', () => {
    expect(dataStatus(reading('a', 5), true, NOW)).toBe('fresh')
    expect(dataStatus(reading('a', STALE_AFTER_MS / 1000), true, NOW)).toBe('fresh')
  })
  it('"Data belum diperbarui" setelah lebih dari 30 detik', () => {
    expect(dataStatus(reading('a', 31), true, NOW)).toBe('stale')
  })
  it('memakai measured_at, bukan received_at', () => {
    const r = { ...reading('a', 120), received_at: new Date(NOW).toISOString() }
    expect(dataStatus(r, true, NOW)).toBe('stale')
  })
})

describe('mergeHistory', () => {
  it('menggabungkan sampel terbaru, unik per sample_id, kronologis, jendela 1 jam', () => {
    const history = [reading('b', 60), reading('a', 120), reading('old', 3700)]
    const merged = mergeHistory(history, reading('c', 0), NOW)
    expect(merged.map((r) => r.sample_id)).toEqual(['a', 'b', 'c'])
    expect(mergeHistory(history, reading('b', 60), NOW)).toHaveLength(2)
  })
})

describe('toChartPoints', () => {
  it('menyisipkan celah bila jarak antar-sampel > 35 detik', () => {
    const rows = [reading('a', 100), reading('b', 90), reading('c', 10)]
    const pts = toChartPoints(rows, (r) => r.soc_pct)
    expect(pts.map((p) => p.y)).toEqual([50, 50, null, 50])
  })
})

describe('teks bantu', () => {
  it('arah arus: positif = pengisian, negatif = pelepasan', () => {
    expect(currentDirection(2.1)).toBe('Pengisian')
    expect(currentDirection(-4.25)).toBe('Pelepasan')
    expect(currentDirection(0.01)).toBe('Diam')
  })
  it('umur data', () => {
    expect(formatAge(2_000)).toBe('baru saja')
    expect(formatAge(42_000)).toBe('42 detik lalu')
    expect(formatAge(3 * 60_000)).toBe('3 menit lalu')
  })
})
