import { useEffect, useRef } from 'react'
import {
  Chart,
  LineController,
  LineElement,
  LinearScale,
  PointElement,
  Tooltip,
  type ChartConfiguration,
  type Plugin,
} from 'chart.js'
import type { ChartPoint } from '../lib/status'
import { formatDateTime, formatNumber, formatTime } from '../lib/format'

Chart.register(LineController, LineElement, PointElement, LinearScale, Tooltip)

interface Props {
  title: string
  unit: string
  decimals: number
  points: ChartPoint[]
  xMin: number
  xMax: number
  /** Batas fisik sumbu Y (mis. SOC 0–100); sumbu tetap autoscale di dalamnya. */
  clampMin?: number
  clampMax?: number
}

function cssVar(name: string): string {
  return getComputedStyle(document.documentElement).getPropertyValue(name).trim()
}

/** Garis vertikal tipis di posisi tooltip aktif (crosshair). */
const crosshair: Plugin<'line'> = {
  id: 'crosshair',
  afterDatasetsDraw(chart) {
    const active = chart.tooltip?.getActiveElements()
    if (!active?.length) return
    const { ctx, chartArea } = chart
    const x = active[0].element.x
    ctx.save()
    ctx.strokeStyle = cssVar('--axis')
    ctx.lineWidth = 1
    ctx.beginPath()
    ctx.moveTo(x, chartArea.top)
    ctx.lineTo(x, chartArea.bottom)
    ctx.stroke()
    ctx.restore()
  },
}

function applyTheme(chart: Chart<'line', ChartPoint[]>) {
  const ink2 = cssVar('--text-secondary')
  const grid = cssVar('--grid')
  const axis = cssVar('--axis')
  const series = cssVar('--series-1')
  const surface = cssVar('--surface')
  const ds = chart.data.datasets[0]
  ds.borderColor = series
  ds.pointHoverBackgroundColor = series
  ds.pointHoverBorderColor = surface
  for (const id of ['x', 'y'] as const) {
    const scale = chart.options.scales![id]!
    scale.ticks!.color = ink2
    scale.grid!.color = id === 'y' ? grid : 'transparent'
    scale.border!.color = axis
  }
}

export function HistoryChart({ title, unit, decimals, points, xMin, xMax, clampMin, clampMax }: Props) {
  const canvasRef = useRef<HTMLCanvasElement>(null)
  const chartRef = useRef<Chart<'line', ChartPoint[]> | null>(null)

  // Buat chart sekali
  useEffect(() => {
    const canvas = canvasRef.current
    if (!canvas) return
    const config: ChartConfiguration<'line', ChartPoint[]> = {
      type: 'line',
      data: {
        datasets: [
          {
            label: title,
            data: [],
            borderWidth: 2,
            // Titik hanya digambar bila terisolasi (tetangganya celah), supaya
            // sampel jarang tetap terlihat; deret rapat tampil sebagai garis.
            pointRadius: (ctx) => {
              const data = ctx.dataset.data as ChartPoint[]
              const i = ctx.dataIndex
              const isolated = (data[i - 1]?.y ?? null) === null && (data[i + 1]?.y ?? null) === null
              return data[i]?.y !== null && isolated ? 3 : 0
            },
            pointBackgroundColor: () => cssVar('--series-1'),
            pointBorderWidth: 0,
            pointHoverRadius: 5,
            pointHoverBorderWidth: 2,
            pointHitRadius: 12,
            tension: 0,
            spanGaps: false,
          },
        ],
      },
      options: {
        responsive: true,
        maintainAspectRatio: false,
        animation: false,
        parsing: false,
        normalized: true,
        interaction: { mode: 'nearest', axis: 'x', intersect: false },
        layout: { padding: { top: 4, right: 8 } },
        scales: {
          x: {
            type: 'linear',
            ticks: { callback: (v) => formatTime(Number(v)), font: { size: 11 } },
            // Label tiap 15 menit, rata ke jam (mis. 19.30, 19.45, 20.00).
            afterBuildTicks: (axis) => {
              const step = 15 * 60 * 1000
              const ticks = []
              for (let v = Math.ceil(axis.min / step) * step; v <= axis.max; v += step) ticks.push({ value: v })
              axis.ticks = ticks
            },
            grid: { display: true },
            border: { display: true },
          },
          y: {
            type: 'linear',
            grace: '10%',
            ticks: {
              maxTicksLimit: 5,
              font: { size: 11 },
              callback: (v) => formatNumber(Number(v), decimals),
            },
            grid: {},
            border: { display: false },
            afterDataLimits: (scale) => {
              if (clampMin !== undefined) scale.min = Math.max(scale.min, clampMin)
              if (clampMax !== undefined) scale.max = Math.min(scale.max, clampMax)
            },
          },
        },
        plugins: {
          legend: { display: false },
          tooltip: {
            displayColors: false,
            callbacks: {
              title: (items) => (items[0] ? formatDateTime(items[0].parsed.x as number) : ''),
              label: (item) => `${title}: ${formatNumber(item.parsed.y as number, decimals)} ${unit}`,
            },
          },
        },
      },
      plugins: [crosshair],
    }
    const chart = new Chart(canvas, config)
    chartRef.current = chart
    applyTheme(chart)
    chart.update('none')

    const media = window.matchMedia('(prefers-color-scheme: dark)')
    const onTheme = () => {
      applyTheme(chart)
      chart.update('none')
    }
    media.addEventListener('change', onTheme)
    return () => {
      media.removeEventListener('change', onTheme)
      chart.destroy()
      chartRef.current = null
    }
    // Opsi statis per instance; data diperbarui oleh efek di bawah.
    // oxlint-disable-next-line react-hooks/exhaustive-deps
  }, [])

  // Perbarui data tanpa membuat ulang chart
  useEffect(() => {
    const chart = chartRef.current
    if (!chart) return
    chart.data.datasets[0].data = points
    chart.options.scales!.x!.min = xMin
    chart.options.scales!.x!.max = xMax
    chart.update('none')
  }, [points, xMin, xMax])

  const values = points.filter((p) => p.y !== null)
  const summary = values.length
    ? `${title}, ${values.length} sampel dalam 1 jam terakhir, terakhir ${formatNumber(values[values.length - 1].y!, decimals)} ${unit}.`
    : `${title}: belum ada sampel dalam 1 jam terakhir.`

  return (
    <figure className="chart-card">
      <figcaption className="chart-title">
        {title} <span className="chart-unit">({unit}, 1 jam terakhir)</span>
      </figcaption>
      <div className="chart-box">
        <canvas ref={canvasRef} role="img" aria-label={summary} />
        {values.length === 0 && <p className="chart-empty">Belum ada data</p>}
      </div>
    </figure>
  )
}
