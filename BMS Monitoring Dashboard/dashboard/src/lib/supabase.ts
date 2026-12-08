import { createClient, type SupabaseClient } from '@supabase/supabase-js'

const url = import.meta.env.VITE_SUPABASE_URL?.trim()
const publishableKey = import.meta.env.VITE_SUPABASE_PUBLISHABLE_KEY?.trim()

function findConfigError(): string | null {
  if (!url || !publishableKey) {
    return 'VITE_SUPABASE_URL dan VITE_SUPABASE_PUBLISHABLE_KEY belum diisi. Salin .env.example menjadi .env.local lalu isi nilainya.'
  }
  if (url.includes('GANTI') || publishableKey.includes('GANTI')) {
    return 'Nilai di .env.local masih berupa placeholder (GANTI...). Isi dengan Project URL dan publishable key Supabase.'
  }
  if (!/^https?:\/\//.test(url)) return 'VITE_SUPABASE_URL harus diawali https://'
  if (/^sb_secret_/.test(publishableKey) || publishableKey.includes('service_role')) {
    return 'Kunci yang dipakai adalah secret/service_role key. Website hanya boleh memakai publishable key.'
  }
  return null
}

export const configError = findConfigError()

export const supabase: SupabaseClient | null = configError
  ? null
  : createClient(url!, publishableKey!, {
      auth: {
        persistSession: true,
        autoRefreshToken: true,
        detectSessionInUrl: false,
      },
    })
