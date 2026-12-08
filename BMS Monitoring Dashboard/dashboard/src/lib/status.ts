import type { Reading } from './types'

/** Interval polling sesuai panduan. */
export const LATEST_POLL_MS = 10_000
export const HISTORY_POLL_MS = 30_000
/** Sampel terakhir lebih tua dari ini -> "Data belum diperbarui". */
export const STALE_AFTER_MS = 30_000
export const HISTORY_WINDOW_MS = 60 * 60 * 1000
/** Jarak antar-sampel lebih dari ini digambar sebagai celah pada grafik. */
export const CHART_GAP_MS = 35_000

export type DataStatus = 'loading' | 'empty' | 'fresh' | 'stale'

export function sampleAgeMs(reading: Pick<Reading, 'measured_at'>, nowMs: number): number {
  return nowMs - Date.parse(reading.measured_at)
}

/**
 * Status umur data, hanya dari hasil query terakhir yang BERHASIL.
 * Kegagalan query ditampilkan terpisah, sehingga nilai lama tetap terlihat.
 */
export function dataStatus(latest: Reading | null, loaded: boolean, nowMs: number): DataStatus {
  if (!loaded) return 'loading'
  if (!latest) return 'empty'
  return sampleAgeMs(latest, nowMs) > STALE_AFTER_MS ? 'stale' : 'fresh'
}

export function formatAge(ms: number): string {
  if (!Number.isFinite(ms)) return '-'
  if (ms < 0) return 'jam perangkat lebih cepat dari browser'
  const s = Math.floor(ms / 1000)
  if (s < 5) return 'baru saja'
  if (s < 60) return `${s} detik lalu`
  const m = Math.floor(s / 60)
  if (m < 60) return `${m} menit lalu`
  const h = Math.floor(m / 60)
  if (h < 48) return `${h} jam lalu`
  return `${Math.floor(h / 24)} hari lalu`
}

export type CurrentDirection = 'Pengisian' | 'Pelepasan' | 'Diam'

export function currentDirection(currentA: number, deadbandA = 0.05): CurrentDirection {
  if (currentA > deadbandA) return 'Pengisian'
  if (currentA < -deadbandA) return 'Pelepasan'
  return 'Diam'
}

/**
 * Gabungkan hasil query riwayat dengan sampel terbaru (polling 10 s) agar
 * grafik ikut bergerak di antara query riwayat 30 s. Hasil: unik per
 * sample_id, urut kronologis menurut measured_at, hanya jendela 1 jam.
 */
export function mergeHistory(history: Reading[], latest: Reading | null, nowMs: number): Reading[] {
  const byId = new Map<string, Reading>()
  for (const r of history) byId.set(r.sample_id, r)
  if (latest) byId.set(latest.sample_id, latest)
  const cutoff = nowMs - HISTORY_WINDOW_MS
  return [...byId.values()]
    .filter((r) => Date.parse(r.measured_at) >= cutoff)
    .sort((a, b) => Date.parse(a.measured_at) - Date.parse(b.measured_at))
}

export interface ChartPoint {
  x: number
  y: number | null
}

/** Ubah ke titik grafik; sisipkan null di celah > maxGapMs agar garis terputus. */
export function toChartPoints(
  readings: Reading[],
  pick: (r: Reading) => number,
  maxGapMs = CHART_GAP_MS,
): ChartPoint[] {
  const points: ChartPoint[] = []
  let prev: number | null = null
  for (const r of readings) {
    const t = Date.parse(r.measured_at)
    if (prev !== null && t - prev > maxGapMs) points.push({ x: prev + 1, y: null })
    points.push({ x: t, y: pick(r) })
    prev = t
  }
  return points
}
