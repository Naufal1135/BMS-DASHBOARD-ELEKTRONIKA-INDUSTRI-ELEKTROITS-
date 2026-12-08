import { useEffect, useState } from 'react'
import { supabase } from '../lib/supabase'
import { HISTORY_POLL_MS, HISTORY_WINDOW_MS, LATEST_POLL_MS } from '../lib/status'

/** Request yang lebih lama dari ini dibatalkan dan dihitung gagal (< interval polling). */
const REQUEST_TIMEOUT_MS = 8_000
import { READING_COLUMNS, type Reading } from '../lib/types'

export interface FetchError {
  message: string
  at: number
}

export interface TelemetryState {
  latest: Reading | null
  latestLoaded: boolean
  history: Reading[]
  historyLoaded: boolean
  /** Query terakhir gagal (null kalau query berikutnya berhasil lagi). */
  error: FetchError | null
  lastSuccessAt: number | null
}

const INITIAL: TelemetryState = {
  latest: null,
  latestLoaded: false,
  history: [],
  historyLoaded: false,
  error: null,
  lastSuccessAt: null,
}

function describeError(error: { message?: string; code?: string } | null | undefined): string {
  if (!error) return 'Kesalahan tidak dikenal'
  if (error.code === 'PGRST301' || /JWT/i.test(error.message ?? '')) return 'Sesi login kedaluwarsa'
  if (/Failed to fetch|NetworkError|Load failed/i.test(error.message ?? '')) return 'Tidak ada koneksi ke server'
  return error.message || 'Kesalahan tidak dikenal'
}

/**
 * Polling telemetri satu perangkat: nilai terbaru tiap 10 s, riwayat 1 jam
 * tiap 30 s. Polling berhenti & request yang sedang berjalan dibatalkan saat
 * komponen dilepas (logout / ganti perangkat).
 */
export function useTelemetry(deviceId: string | null): TelemetryState {
  // Komponen pemanggil di-remount (key = deviceId) saat perangkat berganti,
  // sehingga state awal selalu bersih.
  const [state, setState] = useState<TelemetryState>(INITIAL)

  useEffect(() => {
    if (!deviceId || !supabase) return
    const client = supabase
    const controller = new AbortController()
    const busy = { latest: false, history: false }
    let active = true

    // Sinyal per request: batal saat komponen dilepas ATAU saat batas waktu lewat.
    const requestSignal = () => {
      const c = new AbortController()
      const onParentAbort = () => c.abort()
      controller.signal.addEventListener('abort', onParentAbort)
      const timer = window.setTimeout(() => c.abort(), REQUEST_TIMEOUT_MS)
      return {
        signal: c.signal,
        timedOut: () => c.signal.aborted && !controller.signal.aborted,
        done: () => {
          window.clearTimeout(timer)
          controller.signal.removeEventListener('abort', onParentAbort)
        },
      }
    }
    const TIMEOUT_MESSAGE = 'Waktu permintaan habis'

    const onError = (message: string) => {
      if (!active) return
      setState((s) => ({ ...s, error: { message, at: Date.now() } }))
    }

    const fetchLatest = async () => {
      if (busy.latest) return
      busy.latest = true
      const req = requestSignal()
      try {
        const { data, error } = await client
          .from('battery_readings')
          .select(READING_COLUMNS)
          .eq('device_id', deviceId)
          .order('measured_at', { ascending: false })
          .limit(1)
          .abortSignal(req.signal)
          // Polling sendiri sudah menjadi retry; galat harus cepat terlihat.
          .retry(false)
        if (!active) return
        if (error) return onError(req.timedOut() ? TIMEOUT_MESSAGE : describeError(error))
        setState((s) => ({
          ...s,
          latest: (data?.[0] as Reading | undefined) ?? null,
          latestLoaded: true,
          error: null,
          lastSuccessAt: Date.now(),
        }))
      } catch (e) {
        if (active) onError(req.timedOut() ? TIMEOUT_MESSAGE : describeError(e as Error))
      } finally {
        req.done()
        busy.latest = false
      }
    }

    const fetchHistory = async () => {
      if (busy.history) return
      busy.history = true
      const req = requestSignal()
      try {
        const since = new Date(Date.now() - HISTORY_WINDOW_MS).toISOString()
        const { data, error } = await client
          .from('battery_readings')
          .select(READING_COLUMNS)
          .eq('device_id', deviceId)
          .gte('measured_at', since)
          .order('measured_at', { ascending: true })
          .limit(1000)
          .abortSignal(req.signal)
          // Polling sendiri sudah menjadi retry; galat harus cepat terlihat.
          .retry(false)
        if (!active) return
        if (error) return onError(req.timedOut() ? TIMEOUT_MESSAGE : describeError(error))
        setState((s) => ({
          ...s,
          history: (data ?? []) as Reading[],
          historyLoaded: true,
          error: null,
          lastSuccessAt: Date.now(),
        }))
      } catch (e) {
        if (active) onError(req.timedOut() ? TIMEOUT_MESSAGE : describeError(e as Error))
      } finally {
        req.done()
        busy.history = false
      }
    }

    void fetchLatest()
    void fetchHistory()
    const latestTimer = window.setInterval(fetchLatest, LATEST_POLL_MS)
    const historyTimer = window.setInterval(fetchHistory, HISTORY_POLL_MS)

    // Tab kembali terlihat (mis. HP dibuka lagi): langsung segarkan.
    const onVisible = () => {
      if (document.visibilityState === 'visible') {
        void fetchLatest()
        void fetchHistory()
      }
    }
    document.addEventListener('visibilitychange', onVisible)

    return () => {
      active = false
      controller.abort()
      window.clearInterval(latestTimer)
      window.clearInterval(historyTimer)
      document.removeEventListener('visibilitychange', onVisible)
    }
  }, [deviceId])

  return state
}
