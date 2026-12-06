import { useEffect, useState } from 'react'
import { api } from '../../lib/api'
import { useAuth } from '../../lib/auth'
import { useI18n } from '../../lib/i18n'
import type { Submission } from '../../lib/types'

export default function Reviews() {
  const [rows, setRows] = useState<Submission[]>([]), [fb, setFb] = useState<Record<string, string>>({}), [msg, setMsg] = useState('')
  const { can } = useAuth(); const { tx } = useI18n()
  const load = () => api.pendingSubmissions().then(setRows, e => setMsg(e.message))
  useEffect(() => { load() }, [])
  async function decide(s: Submission, status: 'approved' | 'rejected' | 'resubmit_requested') {
    const r = await api.reviewSubmission(s.id, status, fb[s.id] ?? '')
    setMsg(r.ok ? `${s.user_name}: ${status.replace('_', ' ')}` : `Not allowed: ${r.error}`); load()
  }
  return (
    <>
      <div className="main-head"><div><h1>Assignment reviews</h1><p className="muted">A mandatory assignment keeps the next session locked until you approve it.</p></div></div>
      {msg && <p className="notice" role="status" style={{ marginBottom: 12 }}>{msg}</p>}
      {rows.length === 0 && <p className="muted">Nothing waiting for review.</p>}
      <div style={{ display: 'grid', gap: 14, maxWidth: 720 }}>
        {rows.map(s => (
          <section className="q-card" key={s.id}>
            <div className="section-head"><h2>{s.user_name}</h2><span className="small muted">{new Date(s.created_at).toLocaleString('en-IN', { dateStyle: 'medium', timeStyle: 'short' })}</span></div>
            <p className="muted">{tx(s.assignment_title)}</p>
            <p>{s.text_body}</p>
            <textarea className="input" style={{ minHeight: 80, padding: 12 }} placeholder="Feedback for the salesman" value={fb[s.id] ?? ''} onChange={e => setFb({ ...fb, [s.id]: e.target.value })} />
            <div style={{ display: 'flex', gap: 8, flexWrap: 'wrap' }}>
              {can('manager_review.approve') && <button className="btn btn-primary btn-sm" onClick={() => decide(s, 'approved')}>Approve</button>}
              {can('manager_review.reject') && <button className="btn btn-ghost btn-sm" onClick={() => decide(s, 'resubmit_requested')}>Ask to resubmit</button>}
              {can('manager_review.reject') && <button className="btn btn-ghost btn-sm" onClick={() => decide(s, 'rejected')}>Reject</button>}
            </div>
          </section>))}
      </div>
    </>
  )
}
