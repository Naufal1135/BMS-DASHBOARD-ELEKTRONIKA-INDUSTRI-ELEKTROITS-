import { useEffect, useState } from 'react'
import type { Session } from '@supabase/supabase-js'
import { supabase } from '../lib/supabase'
import type { Device } from '../lib/types'
import { TelemetryPanel } from './TelemetryPanel'

type DevicesState =
  | { kind: 'loading' }
  | { kind: 'error'; message: string }
  | { kind: 'ready'; devices: Device[]; initial: string | null }

interface Props {
  session: Session
  onLogout: () => void
  loggingOut: boolean
}

export function Dashboard({ session, onLogout, loggingOut }: Props) {
  const [devices, setDevices] = useState<DevicesState>({ kind: 'loading' })
  const [selected, setSelected] = useState<string | null>(null)
  const [reloadKey, setReloadKey] = useState(0)

  // Daftar perangkat = hanya yang diizinkan RLS untuk akun ini.
  useEffect(() => {
    if (!supabase) return
    const client = supabase
    const controller = new AbortController()
    let active = true
    ;(async () => {
      const { data, error } = await client
        .from('devices')
        .select('device_id,display_name')
        .order('device_id')
        .abortSignal(controller.signal)
      if (!active) return
      if (error) {
        setDevices({ kind: 'error', message: error.message })
        return
      }
      const list = (data ?? []) as Device[]
      // Pilih default: perangkat dengan sampel paling baru (juga difilter RLS).
      let initial = list[0]?.device_id ?? null
      if (list.length > 1) {
        const { data: newest } = await client
          .from('battery_readings')
          .select('device_id')
          .order('measured_at', { ascending: false })
          .limit(1)
          .abortSignal(controller.signal)
        if (!active) return
        const id = newest?.[0]?.device_id as string | undefined
        if (id && list.some((d) => d.device_id === id)) initial = id
      }
      setDevices({ kind: 'ready', devices: list, initial })
    })().catch((e: Error) => {
      if (active) setDevices({ kind: 'error', message: e.message })
    })
    return () => {
      active = false
      controller.abort()
    }
  }, [reloadKey])

  const deviceId =
    devices.kind === 'ready' ? (selected ?? devices.initial) : null
  const current =
    devices.kind === 'ready' ? devices.devices.find((d) => d.device_id === deviceId) : undefined

  return (
    <div className="page">
      <header className="topbar">
        <div className="topbar-title">
          <h1>Pemantauan BMS</h1>
          <p className="muted">{current ? current.display_name : '\u00a0'}</p>
        </div>
        <div className="topbar-actions">
          {devices.kind === 'ready' && devices.devices.length > 1 && (
            <label className="device-select">
              <span className="visually-hidden">Perangkat</span>
              <select value={deviceId ?? ''} onChange={(e) => setSelected(e.target.value)}>
                {devices.devices.map((d) => (
                  <option key={d.device_id} value={d.device_id}>
                    {d.device_id}
                  </option>
                ))}
              </select>
            </label>
          )}
          <span className="muted user-email" title={session.user.email}>
            {session.user.email}
          </span>
          <button type="button" className="btn-secondary" onClick={onLogout} disabled={loggingOut}>
            {loggingOut ? 'Keluar…' : 'Logout'}
          </button>
        </div>
      </header>

      <main>
        {devices.kind === 'loading' && <p className="muted">Memuat daftar perangkat…</p>}
        {devices.kind === 'error' && (
          <div className="alert" role="alert">
            <span aria-hidden="true">✕</span> <strong>Gagal memuat pembaruan</strong> (daftar perangkat:{' '}
            {devices.message}).{' '}
            <button type="button" className="link" onClick={() => setReloadKey((k) => k + 1)}>
              Coba lagi
            </button>
          </div>
        )}
        {devices.kind === 'ready' && devices.devices.length === 0 && (
          <div className="empty-state" data-testid="no-device">
            <h2>Belum ada data</h2>
            <p className="muted">
              Akun ini belum diberi akses ke perangkat mana pun. Hubungi admin untuk menambahkan akses.
            </p>
          </div>
        )}
        {deviceId && <TelemetryPanel key={deviceId} deviceId={deviceId} />}
      </main>

      <footer className="footer muted">
        Hanya pemantauan · nilai terbaru tiap 10 detik, riwayat tiap 30 detik
        {deviceId ? ` · perangkat ${deviceId}` : ''}
      </footer>
    </div>
  )
}
