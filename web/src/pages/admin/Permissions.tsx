import { useEffect, useMemo, useState } from 'react'
import { Search } from 'lucide-react'
import { api } from '../../lib/api'
import { useAuth } from '../../lib/auth'
import { ADMIN_MENU } from '../../components/AdminShell'
import type { EffectivePerm, Employee, PermChange, PermModule, Permission } from '../../lib/types'

const ROLE_ORDER = ['super_admin', 'admin', 'manager', 'salesman']
const ROLE_LABEL: Record<string, string> = { super_admin: 'Super Admin', admin: 'Admin', manager: 'Manager', salesman: 'Salesman' }
const SOURCE_COLOR: Record<string, string> = { inherited: '#C9D0DE', direct: 'var(--ink)', revoked: 'var(--signal)', none: 'var(--line)' }

export default function Permissions() {
  const { can, me } = useAuth()
  const [people, setPeople] = useState<Employee[]>([])
  const [mods, setMods] = useState<PermModule[]>([]), [perms, setPerms] = useState<Permission[]>([])
  const [sel, setSel] = useState<Employee | null>(null)
  const [eff, setEff] = useState<EffectivePerm[]>([])
  const [draft, setDraft] = useState<Record<string, boolean>>({})
  const [q, setQ] = useState(''), [msg, setMsg] = useState<{ ok: boolean; text: string } | null>(null)
  const [confirm, setConfirm] = useState<PermChange[] | null>(null), [busy, setBusy] = useState(false)

  useEffect(() => {
    api.employees().then(p => setPeople(p.filter(x => x.status === 'ACTIVE')))
    api.modules().then(setMods); api.permissions().then(setPerms)
  }, [])
  const loadUser = (u: Employee) => {
    setSel(u); setMsg(null)
    api.effectivePermissions(u.id).then(e => { setEff(e); setDraft(Object.fromEntries(e.map(x => [x.permission_key, x.allowed]))) })
  }
  const byKey = useMemo(() => Object.fromEntries(eff.map(e => [e.permission_key, e])), [eff])
  const isSuper = sel?.role_key === 'super_admin'
  const editable = can('permissions.manage') || can('permissions.delegate')

  const changes: PermChange[] = useMemo(() => eff.filter(e => draft[e.permission_key] !== e.allowed).map(e => {
    const inherited = e.source === 'inherited' || e.source === 'revoked'
    const want = draft[e.permission_key]
    return { perm: e.permission_key, effect: want ? (inherited ? null : 'grant') : (inherited ? 'revoke' : null) }
  }), [eff, draft])

  const visibleMods = mods.filter(m => !q || m.name.en?.toLowerCase().includes(q.toLowerCase()) ||
    perms.some(p => p.module_key === m.key && p.key.includes(q.toLowerCase())))
  const setMany = (keys: string[], v: boolean) => setDraft(d => ({ ...d, ...Object.fromEntries(keys.map(k => [k, v])) }))

  async function save(list: PermChange[]) {
    setBusy(true); setConfirm(null)
    const r = await api.savePermissions(sel!.id, list)
    setBusy(false)
    setMsg(r.ok ? { ok: true, text: `Saved ${list.length} change${list.length === 1 ? '' : 's'} for ${sel!.full_name}. They apply on the next request.` }
               : { ok: false, text: `Not saved: ${r.error?.replace(/_/g, ' ').toLowerCase()}. The attempt was recorded in the activity log.` })
    if (r.ok) loadUser(sel!)
  }
  function onSave() {
    const sensitive = changes.filter(c => perms.find(p => p.key === c.perm)?.sensitive && c.effect !== 'revoke' && draft[c.perm])
    if (sensitive.length) setConfirm(changes); else save(changes)
  }

  // ---- live preview, computed from the draft ----
  const allowed = Object.entries(draft).filter(([, v]) => v).map(([k]) => k)
  const menu = ADMIN_MENU.filter(m => isSuper || draft[m.perm])
  const direct = eff.filter(e => (e.source === 'direct' && draft[e.permission_key]) || (!e.allowed && draft[e.permission_key] && e.source === 'none'))
  const inheritedOn = eff.filter(e => (e.source === 'inherited' || e.source === 'revoked') && draft[e.permission_key])
  const restricted = eff.filter(e => !draft[e.permission_key] && (e.source === 'inherited' || e.source === 'revoked'))

  const grouped = ROLE_ORDER.map(r => [r, people.filter(p => p.role_key === r)] as const).filter(([, l]) => l.length)
  return (
    <>
      <div className="main-head">
        <div><h1>Roles & permissions</h1><p className="muted">Choose a person, tick what they may do, check the preview, then save.</p></div>
        <div className="legend">
          <span><i className="sw" style={{ background: SOURCE_COLOR.inherited }} />From role</span>
          <span><i className="sw" style={{ background: SOURCE_COLOR.direct }} />Given directly</span>
          <span><i className="sw" style={{ background: SOURCE_COLOR.revoked }} />Removed from role</span>
          <span><i className="sw" style={{ background: 'var(--signal)', borderRadius: 6, width: 6, height: 6 }} />Sensitive</span>
        </div>
      </div>

      <div className="perm">
        {/* LEFT: hierarchy */}
        <aside className="panel" aria-label="People by role">
          <div className="panel-h"><b>Hierarchy</b></div>
          <div className="tree">
            {grouped.map(([role, list]) => (
              <div key={role}>
                <div className="lvl">{ROLE_LABEL[role] ?? role}</div>
                {list.map(p => (
                  <button key={p.id} aria-pressed={sel?.id === p.id} onClick={() => loadUser(p)}>
                    <span className="mini">{p.full_name.split(' ').map(s => s[0]).slice(0, 2).join('')}</span>
                    <span style={{ minWidth: 0 }}><span style={{ display: 'block' }}>{p.full_name}</span><span className="small muted">{p.city}</span></span>
                  </button>))}
              </div>))}
          </div>
        </aside>

        {/* CENTRE: matrix */}
        <section className="panel" aria-label="Permissions">
          {!sel ? <p className="muted" style={{ padding: 24 }}>Select a person on the left to see and change what they can do.</p> : <>
            <div className="panel-h" style={{ flexWrap: 'wrap' }}>
              <div><b>{sel.full_name}</b> <span className="muted small">{ROLE_LABEL[sel.role_key]}</span></div>
              <div style={{ display: 'flex', gap: 8, alignItems: 'center' }}>
                <label style={{ position: 'relative' }}><Search size={16} style={{ position: 'absolute', left: 12, top: 14 }} aria-hidden />
                  <input className="input" style={{ minHeight: 44, paddingLeft: 36, width: 210 }} placeholder="Search permissions" value={q} onChange={e => setQ(e.target.value)} aria-label="Search permissions" /></label>
                {!isSuper && editable && <>
                  <button className="btn btn-ghost btn-sm" onClick={() => setMany(perms.map(p => p.key), true)}>Select all</button>
                  <button className="btn btn-ghost btn-sm" onClick={() => setMany(perms.map(p => p.key), false)}>Deselect all</button></>}
              </div>
            </div>
            {isSuper && <p className="notice" style={{ margin: 16 }}>Super Admin always has every permission. This cannot be reduced, so the company is never locked out.</p>}
            {sel.id === me?.id && <p className="error" style={{ margin: 16 }}>You cannot change your own permissions.</p>}
            {visibleMods.map(m => {
              const mp = perms.filter(p => p.module_key === m.key)
              const allOn = mp.every(p => draft[p.key])
              return (
                <div className="mod" key={m.key}>
                  <div className="mod-h">
                    <input type="checkbox" aria-label={`All of ${m.name.en}`} checked={allOn} disabled={isSuper || !editable}
                      ref={el => { if (el) el.indeterminate = !allOn && mp.some(p => draft[p.key]) }}
                      onChange={() => setMany(mp.map(p => p.key), !allOn)} style={{ width: 18, height: 18, accentColor: 'var(--ink)' }} />
                    <h3>{m.name.en}</h3>
                  </div>
                  <div className="acts">
                    {mp.map(p => {
                      const e = byKey[p.key]; const on = !!draft[p.key]; const changed = e && on !== e.allowed
                      return (
                        <label key={p.key} className={'act' + (on ? ' on' : '') + (changed ? ' changed' : '')}
                          style={{ borderLeft: e ? `4px solid ${SOURCE_COLOR[e.source] ?? 'var(--line)'}` : undefined }}>
                          <input type="checkbox" checked={on} disabled={isSuper || !editable || sel.id === me?.id}
                            onChange={() => setDraft(d => ({ ...d, [p.key]: !on }))} />
                          {p.action === 'delegate' ? 'delegate permissions' : p.action}
                          {p.sensitive && <span className="s" title="Sensitive" />}
                        </label>)
                    })}
                  </div>
                </div>)
            })}
            {!isSuper && editable && (
              <div className="savebar">
                <span className="muted small" style={{ flex: 1 }}>{changes.length ? `${changes.length} unsaved change${changes.length === 1 ? '' : 's'}` : 'No changes'}</span>
                <button className="btn btn-ghost btn-sm" disabled={!changes.length} onClick={() => loadUser(sel)}>Cancel</button>
                <button className="btn btn-primary btn-sm" disabled={!changes.length || busy} onClick={onSave}>Save changes</button>
              </div>)}
          </>}
          {msg && <p className={msg.ok ? 'notice' : 'error'} role="status" style={{ margin: 16 }}>{msg.text}</p>}
        </section>

        {/* RIGHT: live preview */}
        <aside className="panel" aria-label="Live access preview">
          <div className="panel-h"><b>Live preview</b><span className="small muted">{sel ? `${allowed.length} allowed` : ''}</span></div>
          {sel && <div className="preview">
            <div><h4>Menu items they will see</h4><ul>{menu.length ? menu.map(m => <li key={m.to}>{m.label}</li>) : <li className="muted">Salesman app only</li>}</ul></div>
            <div><h4>Allowed actions</h4><ul>{allowed.slice(0, 12).map(k => <li key={k}>{k.replace('.', ': ').replace(/_/g, ' ')}</li>)}
              {allowed.length > 12 && <li className="muted">and {allowed.length - 12} more</li>}{!allowed.length && <li className="muted">None</li>}</ul></div>
            <div><h4>Inherited from role ({inheritedOn.length})</h4><p className="muted">{ROLE_LABEL[sel.role_key]} defaults</p></div>
            <div><h4>Given directly ({direct.length})</h4><ul>{direct.slice(0, 8).map(e => <li key={e.permission_key}>{e.permission_key}</li>)}</ul></div>
            <div><h4>Restricted from role defaults ({restricted.length})</h4><ul>{restricted.slice(0, 8).map(e => <li key={e.permission_key} style={{ color: 'var(--signal)' }}>{e.permission_key}</li>)}</ul></div>
            <p className="small muted">Data access is separate: {sel.full_name.split(' ')[0]} only sees employees inside their assigned team, city, state or region.</p>
          </div>}
        </aside>
      </div>

      {confirm && (
        <div className="modal-back" role="dialog" aria-modal="true" aria-labelledby="cf">
          <div className="modal">
            <h2 id="cf">Confirm sensitive access</h2>
            <p>You are giving {sel?.full_name} the power to approve, delete, manage or delegate:</p>
            <ul>{confirm.filter(c => perms.find(p => p.key === c.perm)?.sensitive && draft[c.perm]).map(c => <li key={c.perm}>{c.perm}</li>)}</ul>
            <div style={{ display: 'flex', gap: 10, justifyContent: 'flex-end' }}>
              <button className="btn btn-ghost" onClick={() => setConfirm(null)}>Go back</button>
              <button className="btn btn-danger" onClick={() => save(confirm)}>Give access</button>
            </div>
          </div>
        </div>)}
    </>
  )
}
