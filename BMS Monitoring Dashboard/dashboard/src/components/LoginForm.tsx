import { useState, type FormEvent } from 'react'
import { supabase } from '../lib/supabase'

function translateAuthError(message: string): string {
  if (/invalid login credentials/i.test(message)) return 'Email atau kata sandi salah.'
  if (/email not confirmed/i.test(message)) return 'Email akun belum dikonfirmasi oleh admin.'
  if (/fetch|network/i.test(message)) return 'Tidak bisa terhubung ke server. Periksa koneksi internet.'
  if (/rate limit|too many/i.test(message)) return 'Terlalu banyak percobaan. Tunggu sebentar lalu coba lagi.'
  return message
}

export function LoginForm() {
  const [email, setEmail] = useState('')
  const [password, setPassword] = useState('')
  const [busy, setBusy] = useState(false)
  const [error, setError] = useState<string | null>(null)

  async function submit(e: FormEvent) {
    e.preventDefault()
    if (!supabase) return
    setBusy(true)
    setError(null)
    const { error } = await supabase.auth.signInWithPassword({ email: email.trim(), password })
    setBusy(false)
    if (error) setError(translateAuthError(error.message))
    // Sukses: App menerima event SIGNED_IN dan menampilkan dashboard.
  }

  return (
    <div className="login-page">
      <form className="login-card" onSubmit={submit}>
        <h1>Pemantauan BMS</h1>
        <p className="muted">Masuk dengan akun yang diberikan admin.</p>
        <label>
          Email
          <input
            type="email"
            autoComplete="username"
            required
            value={email}
            onChange={(e) => setEmail(e.target.value)}
          />
        </label>
        <label>
          Kata sandi
          <input
            type="password"
            autoComplete="current-password"
            required
            value={password}
            onChange={(e) => setPassword(e.target.value)}
          />
        </label>
        {error && (
          <p className="form-error" role="alert">
            {error}
          </p>
        )}
        <button type="submit" className="btn-primary" disabled={busy}>
          {busy ? 'Masuk…' : 'Masuk'}
        </button>
      </form>
    </div>
  )
}
