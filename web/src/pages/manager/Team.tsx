import { Fragment, useEffect, useState } from 'react'
import { api } from '../../lib/api'
import { useAuth } from '../../lib/auth'
import type { TeamMember } from '../../lib/types'

const CATS = [['product_knowledge', 'Product Knowledge'], ['communication', 'Communication'], ['presentation', 'Presentation'], ['customer_handling', 'Customer Handling'],
  ['objection_handling', 'Objection Handling'], ['negotiation', 'Negotiation'], ['closing', 'Closing Skills'], ['market_execution', 'Market Execution']]
const BADGES = [['best_presentation', 'Best Presentation'], ['market_execution_champion', 'Market Execution Champion'], ['best_roleplay', 'Best Roleplay']]

export default function Team() {
  const [rows, setRows] = useState<TeamMember[]>([]), [open, setOpen] = useState<string | null>(null), [msg, setMsg] = useState('')
  const [cat, setCat] = useState('presentation'), [score, setScore] = useState(70), [note, setNote] = useState(''), [badge, setBadge] = useState('best_presentation')
  const { can } = useAuth()
  const load = () => api.team().then(setRows, e => setMsg(e.message))
  useEffect(() => { load() }, [])
  const done = (r: { ok: boolean; error?: string }, ok: string) => { setMsg(r.ok ? ok : `Not saved: ${r.error?.replace(/_/g, ' ').toLowerCase()}`); if (r.ok) { setNote(''); load() } }
  return (
    <>
      <div className="main-head"><div><h1>My team</h1><p className="muted">Market Ready is your decision: give it only after you have seen the salesman's skills in the market.</p></div></div>
      {msg && <p className="notice" role="status" style={{ marginBottom: 12 }}>{msg}</p>}
      <div style={{ overflowX: 'auto' }}><table className="table">
        <thead><tr><th>Salesman</th><th>Training</th><th>Status</th><th>Waiting</th><th>Last active</th><th /></tr></thead>
        <tbody>{rows.map(m => (<Fragment key={m.id}>
          <tr key={m.id}>
            <td><b>{m.full_name}</b><div className="small muted">{m.city}</div></td>
            <td className="num">{m.passed}/{m.total}{m.deadline_at && !m.training_certified_at && <div className="small muted">due {new Date(m.deadline_at).toLocaleDateString('en-IN')}</div>}</td>
            <td>{m.market_ready_at ? <span className="tag warn">market ready</span> : m.training_certified_at ? <span className="tag ok">certified</span> : <span className="tag n">in training</span>}</td>
            <td>{m.pending_reviews > 0 && <span className="tag n">{m.pending_reviews} review</span>} {(m.open_alerts ?? 0) > 0 && <span className="tag no">{m.open_alerts} alert</span>}</td>
            <td className="small muted">{m.last_activity ? new Date(m.last_activity).toLocaleString('en-IN', { dateStyle: 'short', timeStyle: 'short' }) : '—'}</td>
            <td style={{ textAlign: 'right' }}>{can('manager_review.approve') && <button className="btn btn-ghost btn-sm" onClick={() => setOpen(open === m.id ? null : m.id)}>{open === m.id ? 'Close' : 'Evaluate'}</button>}</td>
          </tr>
          {open === m.id && <tr key={m.id + 'x'}><td colSpan={6} style={{ background: '#FAFBFC' }}>
            <div style={{ display: 'grid', gap: 12, maxWidth: 640 }}>
              <div style={{ display: 'flex', gap: 8, flexWrap: 'wrap', alignItems: 'center' }}>
                <select className="input" style={{ maxWidth: 220, minHeight: 40 }} value={cat} onChange={e => setCat(e.target.value)} aria-label="Skill">{CATS.map(([k, l]) => <option key={k} value={k}>{l}</option>)}</select>
                <input className="input num" type="number" min={0} max={100} style={{ width: 90, minHeight: 40 }} value={score} onChange={e => setScore(+e.target.value)} aria-label="Score out of 100" /><span className="small muted">/100</span>
              </div>
              <textarea className="input" style={{ minHeight: 70, padding: 12 }} placeholder="What you saw in the market (required for Market Ready)" value={note} onChange={e => setNote(e.target.value)} />
              <div style={{ display: 'flex', gap: 8, flexWrap: 'wrap' }}>
                <button className="btn btn-ghost btn-sm" onClick={async () => done(await api.evaluate(m.id, cat, score, note), 'Evaluation saved.')}>Save evaluation</button>
                {!m.market_ready_at ? <button className="btn btn-brass btn-sm" disabled={!m.training_certified_at} title={m.training_certified_at ? '' : 'Needs Training Certified first'}
                    onClick={async () => done(await api.setMarketReady(m.id, true, note), `${m.full_name} is now Market Ready.`)}>Approve Market Ready</button>
                  : <button className="btn btn-ghost btn-sm" onClick={async () => done(await api.setMarketReady(m.id, false, note || 'Revoked'), 'Market Ready removed.')}>Remove Market Ready</button>}
              </div>
              <div style={{ display: 'flex', gap: 8, flexWrap: 'wrap' }}>
                <select className="input" style={{ maxWidth: 260, minHeight: 40 }} value={badge} onChange={e => setBadge(e.target.value)} aria-label="Badge">{BADGES.map(([k, l]) => <option key={k} value={k}>{l}</option>)}</select>
                <button className="btn btn-ghost btn-sm" onClick={async () => done(await api.award(m.id, badge, note || 'Manager recognition'), 'Badge awarded.')}>Award badge</button>
              </div>
            </div></td></tr>}
        </Fragment>))}
        {rows.length === 0 && <tr><td colSpan={6} className="muted">No active salesmen are assigned to you yet.</td></tr>}</tbody></table></div>
    </>
  )
}
