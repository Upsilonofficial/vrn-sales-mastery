import { useState, type FormEvent } from 'react'
import { Link } from 'react-router-dom'
import { api } from '../../lib/api'
import { useI18n } from '../../lib/i18n'
import AuthLayout from './AuthLayout'

const DEMO = [
  ['u-s1', 'Ravi Solanki', 'Salesman'], ['u-mg', 'Mehul Shah', 'Manager'],
  ['u-ad', 'Asha Patel', 'Admin'], ['u-sa', 'Super Admin', 'Super Admin'],
]

export default function Login() {
  const { t } = useI18n()
  const [email, setEmail] = useState(''), [pw, setPw] = useState('')
  const [err, setErr] = useState(''), [busy, setBusy] = useState(false)
  async function submit(e: FormEvent) {
    e.preventDefault(); setErr(''); setBusy(true)
    try { await api.login(email, pw) } catch (x) { setErr((x as Error).message) } finally { setBusy(false) }
  }
  return (
    <AuthLayout title={t('appName')} sub="Training for the Evair and Upsilon field team">
      <form className="auth-form" onSubmit={submit}>
        {err && <div className="error" role="alert">{err}</div>}
        <div className="field"><label htmlFor="em">{t('email')}</label>
          <input id="em" className="input" type="email" autoComplete="email" required value={email} onChange={e => setEmail(e.target.value)} /></div>
        <div className="field"><label htmlFor="pw">{t('password')}</label>
          <input id="pw" className="input" type="password" autoComplete="current-password" required={api.mode === 'live'} value={pw} onChange={e => setPw(e.target.value)} /></div>
        <button className="btn btn-primary btn-block" disabled={busy}>{t('login')}</button>
        <div style={{ display: 'flex', justifyContent: 'space-between' }}>
          <Link to="/forgot" className="link small">{t('forgot')}</Link>
          <Link to="/register" className="link small">{t('register')}</Link>
        </div>
        {api.mode === 'demo' && (
          <div className="demo-users">
            <p className="small muted">Demo: open the app as</p>
            {DEMO.map(([id, name, role]) => (
              <button type="button" key={id} onClick={() => (api as any).loginAs(id)}>
                <span><b>{name}</b></span><span className="small muted">{role}</span>
              </button>
            ))}
          </div>
        )}
      </form>
    </AuthLayout>
  )
}
