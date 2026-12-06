import { useEffect, useState } from 'react'
import { api } from '../../lib/api'
import { useAuth } from '../../lib/auth'
import type { Alert, Employee } from '../../lib/types'

const RISK: Record<string, string> = { HIGH: 'no', MEDIUM: 'warn', LOW: 'n' }
const ST: Record<string, string> = { open: 'no', investigating: 'warn', escalated: 'warn', resolved: 'ok' }

export default function Alerts() {
  const [rows, setRows] = useState<Alert[]>([]), [sel, setSel] = useState<Alert | null>(null), [note, setNote] = useState('')
  const [filter, setFilter] = useState<'active' | 'all'>('active'), [msg, setMsg] = useState('')
  const { can } = useAuth()
  const [staff, setStaff] = useState<Employee[]>([]), [to, setTo] = useState('')
  useEffect(() => { api.employees().then(e => setStaff(e.filter(x => x.role_key !== 'salesman' && x.status === 'ACTIVE'))) }, [])
  const load = () => api.alerts().then(r => { setRows(r); if (sel) setSel(r.find(x => x.id === sel.id) ?? null) })
  useEffect(() => { load() }, [])
  const list = rows.filter(r => filter === 'all' || r.status !== 'resolved')
  async function act(action: 'note' | 'investigate' | 'resolve' | 'reopen' | 'escalate') {
    if (!sel) return
    const r = await api.alertAction(sel.id, action, note, action === 'escalate' ? to : undefined)
    setMsg(r.ok ? 'Saved.' : `Not allowed: ${r.error}`); if (r.ok) setNote(''); load()
  }
  return (
    <>
      <div className="main-head"><div><h1>Security alerts</h1>
        <p className="muted">Raised automatically from blocked or unusual activity inside this app. A person reviews every alert; no alert punishes anyone by itself.</p></div>
        <div className="chips"><button className="chip" aria-pressed={filter === 'active'} onClick={() => setFilter('active')}>Needs attention</button>
          <button className="chip" aria-pressed={filter === 'all'} onClick={() => setFilter('all')}>All</button></div></div>
      <div style={{ display: 'grid', gridTemplateColumns: 'minmax(0,1fr) minmax(0,380px)', gap: 18, alignItems: 'start' }} className="alerts-grid">
        <div style={{ overflowX: 'auto' }}><table className="table">
          <thead><tr><th>Risk</th><th>What happened</th><th>Employee</th><th>Seen</th><th>Status</th></tr></thead>
          <tbody>{list.map(a => (
            <tr key={a.id} onClick={() => { setSel(a); setMsg('') }} style={{ cursor: 'pointer', background: sel?.id === a.id ? '#F0F2F7' : undefined }}>
              <td><span className={'tag ' + RISK[a.risk]}>{a.risk.toLowerCase()}</span></td>
              <td>{a.summary}{a.occurrences > 1 && <span className="small muted"> ({a.occurrences} times)</span>}</td>
              <td>{a.subject_name ?? '—'}</td>
              <td className="small muted" style={{ whiteSpace: 'nowrap' }}>{new Date(a.last_seen_at).toLocaleString('en-IN', { dateStyle: 'short', timeStyle: 'short' })}</td>
              <td><span className={'tag ' + ST[a.status]}>{a.status}</span></td></tr>))}
            {list.length === 0 && <tr><td colSpan={5} className="muted">No alerts need attention.</td></tr>}</tbody></table></div>
        <aside className="panel" aria-label="Alert detail">
          {!sel ? <p className="muted" style={{ padding: 20 }}>Select an alert to review it.</p> : <div style={{ padding: 18, display: 'grid', gap: 12 }}>
            <h2 style={{ fontSize: 18 }}>{sel.summary}</h2>
            <p className="small muted">{sel.subject_name ?? 'Unknown user'}, first seen {new Date(sel.created_at).toLocaleString('en-IN')}</p>
            <div style={{ display: 'grid', gap: 8 }}>{sel.notes.length === 0 ? <p className="small muted">No notes yet.</p> : sel.notes.map((n, i) => (
              <div key={i} className="feedback"><p className="small muted">{n.action}, {new Date(n.at).toLocaleString('en-IN', { dateStyle: 'short', timeStyle: 'short' })}</p><p>{n.text}</p></div>))}</div>
            <textarea className="input" style={{ minHeight: 80, padding: 12 }} placeholder="What did you find? Who did you speak to?" value={note} onChange={e => setNote(e.target.value)} />
            <div style={{ display: 'flex', gap: 8, flexWrap: 'wrap' }}>
              <button className="btn btn-ghost btn-sm" disabled={!note.trim()} onClick={() => act('note')}>Add note</button>
              {can('security_alerts.manage') && sel.status !== 'resolved' && <>
                {sel.status === 'open' && <button className="btn btn-ghost btn-sm" onClick={() => act('investigate')}>Start investigating</button>}
                <button className="btn btn-primary btn-sm" onClick={() => act('resolve')}>Resolve</button>
                {staff.length > 0 && <span style={{ display: 'flex', gap: 6, width: '100%' }}>
                  <select className="input" style={{ minHeight: 36 }} value={to} onChange={e => setTo(e.target.value)} aria-label="Escalate to">
                    <option value="">Escalate to…</option>{staff.map(p => <option key={p.id} value={p.id}>{p.full_name} ({p.role_key.replace('_', ' ')})</option>)}</select>
                  <button className="btn btn-ghost btn-sm" disabled={!to} onClick={() => act('escalate')}>Escalate</button></span>}</>}
              {can('security_alerts.manage') && sel.status === 'resolved' && <button className="btn btn-ghost btn-sm" onClick={() => act('reopen')}>Reopen</button>}
            </div>
            {msg && <p className="small" role="status">{msg}</p>}
          </div>}
        </aside>
      </div>
    </>
  )
}
