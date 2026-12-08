import { useEffect, useState } from 'react'
import type { Session } from '@supabase/supabase-js'
import { configError, supabase } from './lib/supabase'
import { Dashboard } from './components/Dashboard'
import { LoginForm } from './components/LoginForm'

type AuthState = { kind: 'checking' } | { kind: 'signed-out' } | { kind: 'signed-in'; session: Session }

export default function App() {
  const [auth, setAuth] = useState<AuthState>({ kind: 'checking' })
  const [loggingOut, setLoggingOut] = useState(false)

  useEffect(() => {
    if (!supabase) return
    const { data } = supabase.auth.onAuthStateChange((_event, session) => {
      // Dipanggil saat awal (INITIAL_SESSION), login, logout, dan refresh token.
      setAuth(session ? { kind: 'signed-in', session } : { kind: 'signed-out' })
    })
    return () => data.subscription.unsubscribe()
  }, [])

  async function logout() {
    if (!supabase) return
    setLoggingOut(true)
    // Lepas dashboard dulu: polling berhenti, request dibatalkan, data di
    // memori dibuang. Lalu hapus sesi tersimpan (localStorage) di browser ini.
    setAuth({ kind: 'signed-out' })
    await supabase.auth.signOut({ scope: 'local' })
    setLoggingOut(false)
  }

  if (configError) {
    return (
      <div className="login-page">
        <div className="login-card">
          <h1>Konfigurasi belum lengkap</h1>
          <p className="form-error">{configError}</p>
        </div>
      </div>
    )
  }

  if (auth.kind === 'checking') {
    return <div className="login-page muted">Memeriksa sesi…</div>
  }
  if (auth.kind === 'signed-out') return <LoginForm />
  return (
    <Dashboard
      key={auth.session.user.id}
      session={auth.session}
      onLogout={logout}
      loggingOut={loggingOut}
    />
  )
}
