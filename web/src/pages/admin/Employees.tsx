import { useEffect, useMemo, useState } from 'react'
import { useSearchParams } from 'react-router-dom'
import { Download } from 'lucide-react'
import { api } from '../../lib/api'
import { useAuth } from '../../lib/auth'
import type { AccountStatus, Employee } from '../../lib/types'

const STATUS_TAG: Record<string, string> = { ACTIVE: 'ok', PENDING_APPROVAL: 'warn', SUSPENDED: 'no', DEACTIVATED: 'no', REJECTED: 'no', EMAIL_UNVERIFIED: 'n', CORRECTION_REQUESTED: 'warn' }
const FILTERS: [string, string][] = [['', 'All'], ['PENDING_APPROVAL', 'Pending'], ['ACTIVE', 'Active'], ['SUSPENDED', 'Suspended']]

export default function Employees() {
  const [rows, setRows] = useState<Employee[]>([]), [q, setQ] = useState(''), [msg, setMsg] = useState('')
  const [params, setParams] = useSearchParams(); const status = params.get('status') ?? ''
  const { can } = useAuth()
  const load = () => api.employees().then(setRows, e => setMsg(e.message))
  useEffect(() => { load() }, [])
  const list = useMemo(() => rows.filter(r => (!status || r.status === status) &&
    (!q || `${r.full_name} ${r.email} ${r.city} ${r.state}`.toLowerCase().includes(q.toLowerCase()))), [rows, q, status])
  async function act(e: Employee, s: AccountStatus) {
    const r = await api.setStatus(e.id, s); setMsg(r.ok ? `${e.full_name}: ${s.replace(/_/g, ' ').toLowerCase()}` : `Not allowed: ${r.error}`); load()
  }
  function exportCsv() {
    const csv = ['name,email,mobile,city,state,role,status', ...list.map(r => [r.full_name, r.email, r.mobile, r.city, r.state, r.role_key, r.status].map(v => `"${String(v).replace(/"/g, '""')}"`).join(','))].join('\n')
    const a = document.createElement('a'); a.href = URL.createObjectURL(new Blob([csv], { type: 'text/csv' })); a.download = 'vrn-employees.csv'; a.click()
  }
  return (
    <>
      <div className="main-head"><h1>Employees</h1>
        {can('employees.export') && <button className="btn btn-ghost btn-sm" onClick={exportCsv}><Download size={16} />Export CSV</button>}</div>
      <div className="toolbar">
        <input className="input" placeholder="Search name, email, city" value={q} onChange={e => setQ(e.target.value)} aria-label="Search" />
        <div className="chips">{FILTERS.map(([k, l]) => <button key={k} className="chip" aria-pressed={status === k} onClick={() => setParams(k ? { status: k } : {})}>{l}</button>)}</div>
      </div>
      {msg && <p className="notice" role="status" style={{ marginBottom: 12 }}>{msg}</p>}
      <div style={{ overflowX: 'auto' }}>
        <table className="table">
          <thead><tr><th>Name</th><th>City</th><th>Role</th><th>Status</th><th>Registered</th><th /></tr></thead>
          <tbody>{list.map(e => (
            <tr key={e.id}>
              <td><b>{e.full_name}</b><div className="small muted">{e.email}, {e.mobile}</div></td>
              <td>{e.city}, {e.state}</td>
              <td style={{ textTransform: 'capitalize' }}>{e.role_key.replace('_', ' ')}</td>
              <td><span className={'tag ' + STATUS_TAG[e.status]}>{e.status.replace(/_/g, ' ').toLowerCase()}</span></td>
              <td className="small muted">{new Date(e.created_at).toLocaleDateString('en-IN')}</td>
              <td style={{ whiteSpace: 'nowrap', textAlign: 'right' }}>
                {e.status === 'PENDING_APPROVAL' && <>
                  {can('registrations.approve') && <button className="btn btn-primary btn-sm" onClick={() => act(e, 'ACTIVE')}>Approve</button>}{' '}
                  {can('registrations.reject') && <button className="btn btn-ghost btn-sm" onClick={() => act(e, 'CORRECTION_REQUESTED')}>Ask for correction</button>}{' '}
                  {can('registrations.reject') && <button className="btn btn-ghost btn-sm" onClick={() => act(e, 'REJECTED')}>Reject</button>}</>}
                {e.status === 'ACTIVE' && can('employees.edit') && <button className="btn btn-ghost btn-sm" onClick={() => act(e, 'SUSPENDED')}>Suspend</button>}
                {e.status === 'SUSPENDED' && can('employees.edit') && <button className="btn btn-ghost btn-sm" onClick={() => act(e, 'ACTIVE')}>Reactivate</button>}
              </td>
            </tr>))}
            {list.length === 0 && <tr><td colSpan={6} className="muted">No employees match this filter.</td></tr>}
          </tbody>
        </table>
      </div>
    </>
  )
}
