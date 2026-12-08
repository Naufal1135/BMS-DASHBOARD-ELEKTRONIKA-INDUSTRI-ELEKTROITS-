/** Satu baris public.battery_readings (kontrak payload schema_version 1). */
export interface Reading {
  device_id: string
  sample_id: string
  schema_version: number
  /** UTC ISO 8601 — waktu frame BMS valid dibaca. Dipakai untuk urutan & umur data. */
  measured_at: string
  /** UTC ISO 8601 — waktu baris pertama kali tersimpan di Supabase. */
  received_at: string
  soc_pct: number
  pack_voltage_v: number
  /** Positif = pengisian, negatif = pelepasan. */
  pack_current_a: number
  mos_temperature_c: number
}

export interface Device {
  device_id: string
  display_name: string
}

export const READING_COLUMNS =
  'device_id,sample_id,schema_version,measured_at,received_at,soc_pct,pack_voltage_v,pack_current_a,mos_temperature_c'
