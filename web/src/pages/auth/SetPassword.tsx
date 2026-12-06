import { useState, type FormEvent } from 'react'
import { useNavigate } from 'react-router-dom'
import { api } from '../../lib/api'
import { useI18n } from '../../lib/i18n'
import AuthLayout from './AuthLayout'

export default function SetPassword() {
  const { t } = useI18n(); const nav = useNavigate()
  const [pw, setPw] = useState(''), [pw2, setPw2] = useState(''), [err, setErr] = useState(''), [busy, setBusy] = useState(false)
  const strong = pw.length >= 8 && /[0-9]/.test(pw) && /[A-Za-z]/.test(pw)
  async function save(e: FormEvent) {
    e.preventDefault(); setErr('')
    if (!strong) return setErr('Use at least 8 characters with letters and numbers.')
    if (pw !== pw2) return setErr('The two passwords do not match.')
    setBusy(true)
    try { await api.setPassword(pw); nav('/') } catch (x) { setErr((x as Error).message) } finally { setBusy(false) }
  }
  return (
    <AuthLayout title={t('createPassword')} step={3}>
      <form className="auth-form" onSubmit={save}>
        {err && <div className="error" role="alert">{err}</div>}
        <div className="field"><label htmlFor="p1">{t('password')}</label><input id="p1" className="input" type="password" autoComplete="new-password" value={pw} onChange={e => setPw(e.target.value)} /></div>
        <div className="field"><label htmlFor="p2">{t('password')} ✓</label><input id="p2" className="input" type="password" autoComplete="new-password" value={pw2} onChange={e => setPw2(e.target.value)} /></div>
        <p className="small muted">8+ characters, letters and numbers.</p>
        <button className="btn btn-primary btn-block" disabled={busy}>{t('savePassword')}</button>
      </form>
    </AuthLayout>
  )
}
