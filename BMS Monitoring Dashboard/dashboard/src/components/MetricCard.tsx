interface Props {
  label: string
  value: string | null
  unit: string
  note?: string
}

export function MetricCard({ label, value, unit, note }: Props) {
  return (
    <div className="metric">
      <div className="metric-label">{label}</div>
      <div className="metric-value">
        {value ?? '–'}
        {value !== null && <span className="metric-unit">{unit}</span>}
      </div>
      <div className="metric-note">{note ?? ' '}</div>
    </div>
  )
}
