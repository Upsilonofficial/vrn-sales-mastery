import { useState, type FormEvent } from 'react'
import { Link, useNavigate } from 'react-router-dom'
import { api } from '../../lib/api'
import { useI18n } from '../../lib/i18n'
import AuthLayout from './AuthLayout'

const STATES = ['Gujarat', 'Maharashtra', 'Rajasthan', 'Madhya Pradesh', 'Delhi', 'Uttar Pradesh', 'Karnataka', 'Tamil Nadu', 'Telangana', 'West Bengal', 'Punjab', 'Haryana', 'Other']

export default function Register() {
  const { t, lang } = useI18n(); const nav = useNavigate()
  const [f, setF] = useState({ full_name: '', mobile: '', email: '', city: '', state: 'Gujarat' })
  const [step, setStep] = useState<1 | 2>(1), [code, setCode] = useState('')
  const [err, setErr] = useState(''), [busy, setBusy] = useState(false)
  const set = (k: keyof typeof f) => (e: { target: { value: string } }) => setF({ ...f, [k]: e.target.value })

  async function send(e: FormEvent) {
    e.preventDefault(); setErr('')
    if (!/^[0-9]{10}$/.test(f.mobile.replace(/\D/g, '').slice(-10))) return setErr('Enter a 10-digit mobile number.')
    setBusy(true)
    try { await api.register({ ...f, email: f.email.trim().toLowerCase(), lang }); setStep(2) } catch (x) { setErr((x as Error).message) } finally { setBusy(false) }
  }
  async function verify(e: FormEvent) {
    e.preventDefault(); setErr(''); setBusy(true)
    try { await api.verifyEmailOtp(f.email.trim().toLowerCase(), code); nav('/set-password') } catch (x) { setErr((x as Error).message) } finally { setBusy(false) }
  }
  return (
    <AuthLayout title={step === 1 ? t('register').split('?').pop()!.trim() : t('verify')} step={step}>
      {step === 1 ? (
        <form className="auth-form" onSubmit={send}>
          {err && <div className="error" role="alert">{err}</div>}
          <div className="field"><label htmlFor="n">{t('fullName')}</label><input id="n" className="input" required minLength={2} autoComplete="name" value={f.full_name} onChange={set('full_name')} /></div>
          <div className="field"><label htmlFor="m">{t('mobile')}</label><input id="m" className="input" required inputMode="tel" autoComplete="tel" value={f.mobile} onChange={set('mobile')} /></div>
          <div className="field"><label htmlFor="e">{t('email')}</label><input id="e" className="input" required type="email" autoComplete="email" value={f.email} onChange={set('email')} /></div>
          <div style={{ display: 'grid', gridTemplateColumns: '1fr 1fr', gap: 12 }}>
            <div className="field"><label htmlFor="c">{t('city')}</label><input id="c" className="input" required value={f.city} onChange={set('city')} /></div>
            <div className="field"><label htmlFor="s">{t('state')}</label>
              <select id="s" className="input" value={f.state} onChange={set('state')}>{STATES.map(s => <option key={s}>{s}</option>)}</select></div>
          </div>
          <button className="btn btn-primary btn-block" disabled={busy}>{t('sendCode')}</button>
          <Link to="/" className="link small">{t('login')}</Link>
        </form>
      ) : (
        <form className="auth-form" onSubmit={verify}>
          {err && <div className="error" role="alert">{err}</div>}
          <p>{t('enterCode')} <b>{f.email}</b></p>
          <input className="input otp" inputMode="numeric" autoComplete="one-time-code" maxLength={6} required pattern="[0-9]{6}"
            value={code} onChange={e => setCode(e.target.value.replace(/\D/g, ''))} aria-label="Verification code" />
          <button className="btn btn-primary btn-block" disabled={busy || code.length !== 6}>{t('verify')}</button>
          <button type="button" className="link small" onClick={() => setStep(1)}>{t('back')}</button>
        </form>
      )}
    </AuthLayout>
  )
}
