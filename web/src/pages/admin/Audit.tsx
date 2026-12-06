import { useEffect, useMemo, useState } from 'react'
import { useSearchParams } from 'react-router-dom'
import { api } from '../../lib/api'
import type { AuditRow } from '../../lib/types'

const RISK: Record<string, string> = { info: 'n', low: 'n', medium: 'warn', high: 'no', critical: 'no' }
export default function Audit() {
  const [rows, setRows] = useState<AuditRow[]>([]), [err, setErr] = useState('')
  const [p, setP] = useSearchParams(); const risk = p.get('risk') ?? '', event = p.get('event') ?? ''
  useEffect(() => { api.audit().then(setRows, e => setErr(e.message)) }, [])
  const list = useMemo(() => rows.filter(r => (!risk || ['high', 'critical'].includes(r.risk)) && (!event || r.event_type === event)), [rows, risk, event])
  return (
    <>
      <div className="main-head"><div><h1>Activity log</h1><p className="muted">Append-only. Nobody, including Super Admin, can edit or delete entries.</p></div>
        <div className="chips"><button className="chip" aria-pressed={!risk && !event} onClick={() => setP({})}>All</button>
          <button className="chip" aria-pressed={!!risk} onClick={() => setP({ risk: 'high' })}>High risk</button></div></div>
      {err && <div className="error">{err}</div>}
      <div style={{ overflowX: 'auto' }}><table className="table">
        <thead><tr><th>When</th><th>Event</th><th>Module</th><th>Outcome</th><th>Risk</th><th>Details</th></tr></thead>
        <tbody>{list.map(r => (
          <tr key={r.id}>
            <td className="small num" style={{ whiteSpace: 'nowrap' }}>{new Date(r.created_at).toLocaleString('en-IN', { dateStyle: 'medium', timeStyle: 'short' })}</td>
            <td>{r.event_type.replace(/_/g, ' ')}</td><td className="muted">{r.module}</td>
            <td>{r.status === 'blocked' ? <span className="tag no">blocked</span> : r.status}</td>
            <td><span className={'tag ' + RISK[r.risk]}>{r.risk}</span></td>
            <td className="small muted" style={{ maxWidth: 320, overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap' }}>{Object.keys(r.details ?? {}).length ? JSON.stringify(r.details) : ''}</td>
          </tr>))}</tbody></table></div>
    </>
  )
}
