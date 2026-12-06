import { useState, type FormEvent } from 'react'
import { Link } from 'react-router-dom'
import { api } from '../../lib/api'
import { useI18n } from '../../lib/i18n'
import AuthLayout from './AuthLayout'

export default function Forgot() {
  const { t } = useI18n()
  const [email, setEmail] = useState(''), [sent, setSent] = useState(false)
  async function send(e: FormEvent) { e.preventDefault(); await api.sendPasswordReset(email).catch(() => {}); setSent(true) } // same message either way: no account enumeration
  return (
    <AuthLayout title={t('forgot')}>
      <form className="auth-form" onSubmit={send}>
        {sent ? <div className="notice" role="status">{t('resetSent')}</div> : <>
          <div className="field"><label htmlFor="e">{t('email')}</label><input id="e" className="input" type="email" required value={email} onChange={e => setEmail(e.target.value)} /></div>
          <button className="btn btn-primary btn-block">{t('sendReset')}</button></>}
        <Link to="/" className="link small">{t('login')}</Link>
      </form>
    </AuthLayout>
  )
}
