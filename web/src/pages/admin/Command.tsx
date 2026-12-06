import { useEffect, useState } from 'react'
import { Link } from 'react-router-dom'
import { api } from '../../lib/api'
import type { AuditRow } from '../../lib/types'
import { useAuth } from '../../lib/auth'

const M: [string, string, string, boolean?][] = [
  ['pending_registrations', 'Registrations waiting for approval', '/admin/employees?status=PENDING_APPROVAL'],
  ['total_employees', 'Employees you can see', '/admin/employees'],
  ['approved', 'Approved by admin', '/admin/employees?status=ACTIVE'],
  ['active', 'Active', '/admin/employees?status=ACTIVE'],
  ['inactive', 'Suspended or deactivated', '/admin/employees?status=SUSPENDED'],
  ['not_started', 'Training not started', '/admin/employees'],
  ['in_progress', 'Training in progress', '/admin/employees'],
  ['behind_schedule', 'Behind the 15-day deadline', '/admin/employees', true],
  ['completed', 'Training completed', '/admin/employees'],
  ['training_certified', 'Training certified', '/admin/team'],
  ['market_ready', 'Market ready (manager approved)', '/admin/team'],
  ['exam_failures_7d', 'Exam failures, last 7 days', '/admin/audit?event=exam_failed'],
  ['extra_attempts_pending', '4th attempts awaiting approval', '/admin/attempts', true],
  ['assignments_pending_review', 'Assignments awaiting review', '/admin/reviews'],
  ['high_risk_alerts_open', 'Open high-risk security alerts', '/admin/alerts', true],
]

export default function Command() {
  const [m, setM] = useState<Record<string, number | null> | null>(null), [err, setErr] = useState('')
  const { me, can } = useAuth(); const [recent, setRecent] = useState<AuditRow[]>([])
  useEffect(() => { api.metrics().then(setM, e => setErr(e.message)); if (can('audit_logs.view')) api.audit(8).then(r => setRecent(r.slice(0, 8)), () => {}) }, [])
  return (
    <>
      <div className="main-head"><div><h1>Command centre</h1><p className="muted">Everything here is limited to the employees and regions {me?.role_key === 'super_admin' ? 'in the company' : 'assigned to you'}.</p></div></div>
      {err && <div className="error">{err}</div>}
      {m && (
        <div className="metrics">
          {M.filter(([k]) => m[k] !== null && m[k] !== undefined).map(([k, label, to, alert], i) => (
            <Link key={k} to={to} className={'metric' + (i === 0 ? ' lead' : '') + (alert && (m[k] ?? 0) > 0 ? ' alert' : '')}>
              <b className="num">{m[k]}</b><span>{label}</span>
            </Link>))}
        </div>)}
      {recent.length > 0 && <section style={{ marginTop: 28 }}>
        <div className="section-head" style={{ marginBottom: 10 }}><h2>Recent activity</h2><Link to="/admin/audit" className="link small">Open activity log</Link></div>
        <div className="row-list">{recent.map(r => (
          <div className="row" key={r.id} style={{ minHeight: 48 }}><span className="grow">{r.event_type.replace(/_/g, ' ')} <span className="muted small">{r.module}</span></span>
            {r.status === 'blocked' && <span className="tag no">blocked</span>}<span className="small muted">{new Date(r.created_at).toLocaleString('en-IN', { dateStyle: 'short', timeStyle: 'short' })}</span></div>))}</div>
      </section>}
    </>
  )
}
