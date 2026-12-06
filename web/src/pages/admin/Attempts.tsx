import { useEffect, useState } from 'react'
import { api } from '../../lib/api'
import { useAuth } from '../../lib/auth'
import { useI18n } from '../../lib/i18n'
import type { ExtraRequest } from '../../lib/types'

export default function Attempts() {
  const [rows, setRows] = useState<ExtraRequest[]>([]), [msg, setMsg] = useState('')
  const { can } = useAuth(); const { tx } = useI18n()
  const load = () => api.extraRequests().then(setRows, e => setMsg(e.message))
  useEffect(() => { load() }, [])
  async function decide(r: ExtraRequest, approve: boolean) {
    const res = await api.decideExtra(r.id, approve)
    setMsg(res.ok ? `${r.user_name}: 4th attempt ${approve ? 'approved' : 'rejected'}.` : `Not allowed: ${res.error}`); load()
  }
  return (
    <>
      <div className="main-head"><div><h1>4th attempt requests</h1>
        <p className="muted">After 3 failed attempts a session locks. Approving gives one more attempt; the salesman must still rewatch the full video.</p></div></div>
      {msg && <p className="notice" role="status" style={{ marginBottom: 12 }}>{msg}</p>}
      <div style={{ overflowX: 'auto' }}><table className="table">
        <thead><tr><th>Salesman</th><th>Session</th><th>Reason given</th><th>Requested</th><th /></tr></thead>
        <tbody>{rows.map(r => (
          <tr key={r.id}><td><b>{r.user_name}</b></td><td>{tx(r.session_title)}</td><td className="small">{r.reason || <span className="muted">none</span>}</td>
            <td className="small muted">{new Date(r.created_at).toLocaleString('en-IN', { dateStyle: 'short', timeStyle: 'short' })}</td>
            <td style={{ whiteSpace: 'nowrap', textAlign: 'right' }}>
              {can('extra_attempts.approve') && <button className="btn btn-primary btn-sm" onClick={() => decide(r, true)}>Approve</button>}{' '}
              {can('extra_attempts.reject') && <button className="btn btn-ghost btn-sm" onClick={() => decide(r, false)}>Reject</button>}</td></tr>))}
          {rows.length === 0 && <tr><td colSpan={5} className="muted">No requests waiting.</td></tr>}</tbody></table></div>
    </>
  )
}
