import { useEffect, useMemo, useState } from 'react'
import { useTelemetry } from '../hooks/useTelemetry'
import {
  HISTORY_WINDOW_MS,
  currentDirection,
  dataStatus,
  mergeHistory,
  toChartPoints,
} from '../lib/status'
import { formatDateTime, formatNumber, formatSigned } from '../lib/format'
import { HistoryChart } from './HistoryChart'
import { MetricCard } from './MetricCard'
import { StatusBar } from './StatusBar'

/** Jam 1 detik untuk teks umur data & status kedaluwarsa. */
function useNow(intervalMs = 1000): number {
  const [now, setNow] = useState(() => Date.now())
  useEffect(() => {
    const t = window.setInterval(() => setNow(Date.now()), intervalMs)
    return () => window.clearInterval(t)
  }, [intervalMs])
  return now
}

export function TelemetryPanel({ deviceId }: { deviceId: string }) {
  const t = useTelemetry(deviceId)
  const now = useNow()
  const status = dataStatus(t.latest, t.latestLoaded, now)
  const latest = t.latest

  // Grafik dihitung ulang hanya saat data berubah (tiap polling), bukan tiap detik.
  // Ujung kanan sumbu waktu = saat query terakhir berhasil.
  const chart = useMemo(() => {
    const end = t.lastSuccessAt ?? 0
    const rows = mergeHistory(t.history, t.latest, end)
    return {
      rows,
      xMin: end - HISTORY_WINDOW_MS,
      xMax: end,
      soc: toChartPoints(rows, (r) => r.soc_pct),
      voltage: toChartPoints(rows, (r) => r.pack_voltage_v),
    }
  }, [t.history, t.latest, t.lastSuccessAt])

  return (
    <>
      <StatusBar status={status} latest={latest} error={t.error} nowMs={now} />

      <section className="metrics" aria-label="Nilai terbaru" data-testid="metrics">
        <MetricCard label="SOC" value={latest ? formatNumber(latest.soc_pct, 0) : null} unit="%" />
        <MetricCard
          label="Tegangan pack"
          value={latest ? formatNumber(latest.pack_voltage_v, 2) : null}
          unit="V"
        />
        <MetricCard
          label="Arus"
          value={latest ? formatSigned(latest.pack_current_a, 2) : null}
          unit="A"
          note={latest ? currentDirection(latest.pack_current_a) : undefined}
        />
        <MetricCard
          label="Suhu MOS"
          value={latest ? formatNumber(latest.mos_temperature_c, 1) : null}
          unit="°C"
        />
      </section>

      <section className="charts">
        <HistoryChart
          title="SOC"
          unit="%"
          decimals={0}
          points={chart.soc}
          xMin={chart.xMin}
          xMax={chart.xMax}
          clampMin={0}
          clampMax={100}
        />
        <HistoryChart
          title="Tegangan pack"
          unit="V"
          decimals={2}
          points={chart.voltage}
          xMin={chart.xMin}
          xMax={chart.xMax}
          clampMin={0}
        />
      </section>

      {chart.rows.length > 0 && (
        <details className="table-view">
          <summary>Tabel data 1 jam terakhir ({chart.rows.length} sampel)</summary>
          <div className="table-scroll">
            <table>
              <thead>
                <tr>
                  <th scope="col">Waktu ukur</th>
                  <th scope="col">SOC (%)</th>
                  <th scope="col">Tegangan (V)</th>
                  <th scope="col">Arus (A)</th>
                  <th scope="col">Suhu MOS (°C)</th>
                </tr>
              </thead>
              <tbody>
                {[...chart.rows].reverse().map((r) => (
                  <tr key={r.sample_id}>
                    <td>{formatDateTime(r.measured_at)}</td>
                    <td>{formatNumber(r.soc_pct, 0)}</td>
                    <td>{formatNumber(r.pack_voltage_v, 2)}</td>
                    <td>{formatSigned(r.pack_current_a, 2)}</td>
                    <td>{formatNumber(r.mos_temperature_c, 1)}</td>
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
        </details>
      )}
    </>
  )
}
