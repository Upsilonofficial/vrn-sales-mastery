import { useEffect, useState } from 'react'
import { useNavigate } from 'react-router-dom'
import { api } from '../../lib/api'
import type { Notification } from '../../lib/types'

export default function Notifications() {
  const [rows, setRows] = useState<Notification[] | null>(null); const nav = useNavigate()
  const load = () => api.notifications().then(setRows)
  useEffect(() => { load() }, [])
  if (!rows) return <div className="page" aria-busy="true" />
  const unread = rows.filter(r => !r.read_at).length
  return (
    <div className="page">
      <div className="section-head"><h1>Notifications</h1>
        {unread > 0 && <button className="link small" onClick={() => api.markRead().then(load)}>Mark all as read</button>}</div>
      {rows.length === 0 && <p className="muted">Nothing yet. New training, results and feedback will appear here.</p>}
      <div className="row-list">{rows.map(n => (
        <button key={n.id} className="row" style={{ width: '100%', border: 0, background: 'none', textAlign: 'left', cursor: 'pointer' }}
          onClick={() => { api.markRead([n.id]); if (n.link) nav(n.link); else load() }}>
          <span style={{ width: 8, height: 8, borderRadius: 4, background: n.read_at ? 'transparent' : 'var(--signal)', flex: 'none' }} aria-label={n.read_at ? 'read' : 'unread'} />
          <span className="grow"><b style={{ fontWeight: n.read_at ? 500 : 700 }}>{n.title}</b>{n.body && <div className="small muted">{n.body}</div>}
            <div className="small muted">{new Date(n.created_at).toLocaleString('en-IN', { dateStyle: 'medium', timeStyle: 'short' })}</div></span>
        </button>))}</div>
    </div>
  )
}
