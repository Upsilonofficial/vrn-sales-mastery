import { useEffect, useMemo, useState } from 'react'
import { api } from '../../lib/api'
import type { Employee } from '../../lib/types'

export default function Announce() {
  const [people, setPeople] = useState<Employee[]>([])
  const [title, setTitle] = useState(''), [body, setBody] = useState(''), [priority, setPriority] = useState<'normal' | 'important'>('normal')
  const [mode, setMode] = useState<'all' | 'states' | 'cities' | 'users'>('all'), [picked, setPicked] = useState<string[]>([])
  const [msg, setMsg] = useState<{ ok: boolean; t: string } | null>(null), [busy, setBusy] = useState(false)
  useEffect(() => { api.employees().then(p => setPeople(p.filter(x => x.status === 'ACTIVE'))) }, [])
  const options = useMemo(() => mode === 'states' ? [...new Set(people.map(p => p.state))].map(v => [v, v])
    : mode === 'cities' ? [...new Set(people.map(p => p.city))].map(v => [v, v]) : mode === 'users' ? people.map(p => [p.id, `${p.full_name}, ${p.city}`]) : [], [mode, people])
  const toggle = (v: string) => setPicked(p => p.includes(v) ? p.filter(x => x !== v) : [...p, v])
  async function send() {
    setBusy(true)
    const r = await api.announce(title.trim(), body.trim(), mode === 'all' ? { all: true } : { [mode]: picked }, priority)
    setBusy(false)
    setMsg(r.ok ? { ok: true, t: `Sent to ${r.recipients} people.` } : { ok: false, t: `Not sent: ${r.error?.replace(/_/g, ' ').toLowerCase()}` })
    if (r.ok) { setTitle(''); setBody(''); setPicked([]) }
  }
  return (
    <>
      <div className="main-head"><div><h1>Announcements</h1><p className="muted">Goes to the in-app notifications of people you are allowed to see.</p></div></div>
      <div className="q-card" style={{ maxWidth: 680 }}>
        <div className="field"><label htmlFor="t">Title</label><input id="t" className="input" maxLength={140} value={title} onChange={e => setTitle(e.target.value)} /></div>
        <div className="field"><label htmlFor="b">Message</label><textarea id="b" className="input" style={{ minHeight: 120, padding: 14 }} maxLength={4000} value={body} onChange={e => setBody(e.target.value)} /></div>
        <div className="field"><label>Send to</label>
          <div className="chips">{([['all', 'Everyone I can see'], ['states', 'States'], ['cities', 'Cities'], ['users', 'Specific people']] as const).map(([k, l]) =>
            <button key={k} className="chip" aria-pressed={mode === k} onClick={() => { setMode(k); setPicked([]) }}>{l}</button>)}</div></div>
        {options.length > 0 && <div className="chips">{options.map(([v, l]) => <button key={v} className="chip" aria-pressed={picked.includes(v)} onClick={() => toggle(v)}>{l}</button>)}</div>}
        <label style={{ display: 'flex', gap: 8, alignItems: 'center' }}><input type="checkbox" checked={priority === 'important'} onChange={e => setPriority(e.target.checked ? 'important' : 'normal')} style={{ accentColor: 'var(--ink)', width: 18, height: 18 }} />Mark as important</label>
        <button className="btn btn-primary" disabled={busy || title.trim().length < 3 || !body.trim() || (mode !== 'all' && picked.length === 0)} onClick={send}>Send announcement</button>
        {msg && <p className={msg.ok ? 'notice' : 'error'} role="status">{msg.t}</p>}
      </div>
    </>
  )
}
