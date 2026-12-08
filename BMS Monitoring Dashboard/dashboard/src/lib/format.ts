// Semua timestamp disimpan & diterima dalam UTC; tampilan memakai zona waktu browser.
const LOCALE = 'id-ID'

const dateTimeFormat = new Intl.DateTimeFormat(LOCALE, {
  day: 'numeric',
  month: 'short',
  year: 'numeric',
  hour: '2-digit',
  minute: '2-digit',
  second: '2-digit',
})
const timeFormat = new Intl.DateTimeFormat(LOCALE, { hour: '2-digit', minute: '2-digit' })
const timeSecondsFormat = new Intl.DateTimeFormat(LOCALE, {
  hour: '2-digit',
  minute: '2-digit',
  second: '2-digit',
})

export const browserTimeZone = Intl.DateTimeFormat().resolvedOptions().timeZone

export function formatDateTime(iso: string | number): string {
  return dateTimeFormat.format(new Date(iso))
}
export function formatTime(ms: number): string {
  return timeFormat.format(new Date(ms))
}
export function formatTimeSeconds(ms: number): string {
  return timeSecondsFormat.format(new Date(ms))
}

export function formatNumber(value: number, decimals: number): string {
  return value.toLocaleString(LOCALE, {
    minimumFractionDigits: decimals,
    maximumFractionDigits: decimals,
  })
}

export function formatSigned(value: number, decimals: number): string {
  const text = formatNumber(Math.abs(value), decimals)
  if (value > 0) return `+${text}`
  if (value < 0) return `−${text}`
  return text
}
