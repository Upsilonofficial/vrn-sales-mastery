import { Clock, ShieldOff } from 'lucide-react'
import { api } from '../../lib/api'
import { useAuth } from '../../lib/auth'
import { useI18n } from '../../lib/i18n'
import AuthLayout from './AuthLayout'

export default function Gate() {
  const { me } = useAuth(); const { t } = useI18n()
  const pending = me?.status === 'PENDING_APPROVAL' || me?.status === 'EMAIL_UNVERIFIED' || me?.status === 'CORRECTION_REQUESTED'
  return (
    <AuthLayout title={pending ? t('pendingTitle') : t('blockedTitle')}>
      <div className="auth-form">
        <div style={{ display: 'flex', gap: 14, alignItems: 'flex-start' }}>
          {pending ? <Clock size={28} color="var(--brass)" /> : <ShieldOff size={28} color="var(--signal)" />}
          <p>{pending ? t('pendingBody') : t('blockedBody')}</p>
        </div>
        {me?.status_note && <div className="feedback"><p className="small muted">Admin note</p><p>{me.status_note}</p></div>}
        <p className="small muted">{me?.full_name}, {me?.email}</p>
        <button className="btn btn-ghost btn-block" onClick={() => api.logout()}>{t('logout')}</button>
      </div>
    </AuthLayout>
  )
}
