import type { DataStatus } from '../lib/status'
import { formatAge } from '../lib/status'
import type { FetchError } from '../hooks/useTelemetry'
import { browserTimeZone, formatDateTime, formatNumber, formatTimeSeconds } from '../lib/format'
import type { Reading } from '../lib/types'

const LABEL: Record<DataStatus, { text: string; icon: string; tone: string }> = {
  loading: { text: 'Memuat data…', icon: '…', tone: 'neutral' },
  empty: { text: 'Belum ada data', icon: '○', tone: 'neutral' },
  fresh: { text: 'Data terbaru', icon: '●', tone: 'good' },
  stale: { text: 'Data belum diperbarui', icon: '▲', tone: 'warning' },
}

interface Props {
  status: DataStatus
  latest: Reading | null
  error: FetchError | null
  nowMs: number
}

export function StatusBar({ status, latest, error, nowMs }: Props) {
  const s = LABEL[status]
  const delayS = latest
    ? (Date.parse(latest.received_at) - Date.parse(latest.measured_at)) / 1000
    : null

  return (
    <section className="status" aria-live="polite">
      <div className="status-row">
        <span className={`badge badge-${s.tone}`} data-testid="data-status">
          <span aria-hidden="true">{s.icon}</span> {s.text}
        </span>
        {latest && (
          <span className="status-time">
            Sampel terakhir <strong>{formatDateTime(latest.measured_at)}</strong>{' '}
            · {formatAge(nowMs - Date.parse(latest.measured_at))}
          </span>
        )}
      </div>
      {latest && (
        <div className="status-sub">
          Zona waktu {browserTimeZone} · ID sampel {latest.sample_id}
          {delayS !== null && Number.isFinite(delayS) && (
            <> · diterima server {delayS >= 0 ? '+' : ''}{formatNumber(delayS, 1)} s setelah diukur</>
          )}
        </div>
      )}
      {error && (
        <div className="alert" role="alert" data-testid="fetch-error">
          <span aria-hidden="true">✕</span> <strong>Gagal memuat pembaruan</strong> ({error.message},{' '}
          {formatTimeSeconds(error.at)}).{' '}
          {latest
            ? `Menampilkan nilai terakhir yang berhasil dimuat, diukur ${formatDateTime(latest.measured_at)}. Dicoba lagi otomatis.`
            : 'Dicoba lagi otomatis.'}
        </div>
      )}
    </section>
  )
}
