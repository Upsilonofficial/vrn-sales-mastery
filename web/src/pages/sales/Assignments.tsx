import { useState } from 'react'
import { Camera, Mic } from 'lucide-react'
import { api } from '../../lib/api'
import { useI18n } from '../../lib/i18n'
import { useDashboard } from '../../lib/useDashboard'

export default function Assignments() {
  const { d, reload } = useDashboard(); const { t, tx } = useI18n()
  const [text, setText] = useState<Record<string, string>>({}), [sent, setSent] = useState<Record<string, boolean>>({}), [err, setErr] = useState('')
  if (!d) return <div className="page" aria-busy="true" />
  return (
    <div className="page">
      <h1>{t('assignments')}</h1>
      {err && <div className="error">{err}</div>}
      {d.assignments_pending.length === 0 && <p className="muted">Pass a session exam to unlock its market assignment.</p>}
      {d.assignments_pending.map(a => (
        <section key={a.id} className="q-card">
          <div className="section-head"><h2>{tx(a.title)}</h2>{a.status && <span className={'tag ' + (a.status === 'submitted' ? 'n' : 'warn')}>{a.status.replace(/_/g, ' ')}</span>}</div>
          {a.feedback && <div className="feedback"><p className="small muted">{t('managerFeedback')}</p><p>{a.feedback}</p></div>}
          {sent[a.id] ? <p className="notice">Submitted for your manager's review.</p> : <>
            <textarea className="input" style={{ minHeight: 120, padding: 14 }} placeholder="What did you do in the market?" value={text[a.id] ?? ''} onChange={e => setText({ ...text, [a.id]: e.target.value })} />
            <div style={{ display: 'flex', gap: 10 }}>
              <button className="btn btn-ghost btn-sm" type="button" disabled title="Uploads need the storage bucket (see SETUP)"><Camera size={16} /> Photo</button>
              <button className="btn btn-ghost btn-sm" type="button" disabled title="Uploads need the storage bucket (see SETUP)"><Mic size={16} /> Audio</button>
            </div>
            <button className="btn btn-primary" disabled={!(text[a.id] ?? '').trim()} onClick={() => api.submitAssignment(a.id, text[a.id]).then(() => { setSent({ ...sent, [a.id]: true }); reload() }, e => setErr(e.message))}>Submit for review</button>
          </>}
        </section>))}
    </div>
  )
}
