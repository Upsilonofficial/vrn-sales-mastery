import { useEffect, useState } from 'react'
import { Award, BadgeCheck, Store } from 'lucide-react'
import { api } from '../../lib/api'
import { useAuth } from '../../lib/auth'
import { useI18n } from '../../lib/i18n'
import { useDashboard } from '../../lib/useDashboard'
import type { Badge, LeaderRow, SkillSummary } from '../../lib/types'

const SOURCES: [string, string][] = [['exam', 'Exam'], ['roleplay', 'Roleplay'], ['assignment', 'Market'], ['manager', 'Manager']]

function Trend({ r, p }: { r: number | null; p: number | null }) {
  if (r === null) return <span className="muted">—</span>
  const d = p === null ? null : r - p
  return <span className="num">{r}{d !== null && d !== 0 && <small style={{ color: d > 0 ? 'var(--teal)' : 'var(--signal)', marginLeft: 3 }}>{d > 0 ? '▲' : '▼'}{Math.abs(d)}</small>}</span>
}

export default function Performance() {
  const { d } = useDashboard(); const { t, tx } = useI18n(); const { me } = useAuth()
  const [s, setS] = useState<SkillSummary | null>(null), [lb, setLb] = useState<LeaderRow[]>([]), [badges, setBadges] = useState<Badge[]>([])
  useEffect(() => { api.skillSummary().then(setS, () => {}); api.leaderboard().then(setLb, () => {}); api.badges().then(setBadges, () => {}) }, [])
  if (!d) return <div className="page" aria-busy="true" />
  const passed = d.sessions.filter(x => x.passed)
  return (
    <div className="page">
      <h1>{t('performance')}</h1>

      <section className="row-list" aria-label="Status">
        <div className="row"><span className="ico" style={{ background: s?.certified_at ? 'var(--teal-soft)' : undefined }}><BadgeCheck size={18} color={s?.certified_at ? 'var(--teal)' : undefined} /></span>
          <span className="grow"><b>Training certified</b><div className="small muted">{s?.certified_at ? new Date(s.certified_at).toLocaleDateString('en-IN') : `${passed.length}/${d.sessions.length} ${t('sessionsPassed')}`}</div></span></div>
        <div className="row"><span className="ico" style={{ background: s?.market_ready_at ? 'var(--brass-soft)' : undefined }}><Store size={18} color={s?.market_ready_at ? 'var(--brass)' : undefined} /></span>
          <span className="grow"><b>Market ready</b><div className="small muted">{s?.market_ready_at ? new Date(s.market_ready_at).toLocaleDateString('en-IN') : 'Your manager approves this after you show your skills in the market. Exams alone do not count.'}</div></span></div>
      </section>

      {s?.focus && <section className="feedback"><p className="small muted">Focus this month</p><p><b>{tx(s.focus.name)}</b>, average {s.focus.average}/100. Practise it in roleplay and ask your manager for a market review.</p></section>}

      {s && <section>
        <h2 style={{ marginBottom: 6 }}>Skills</h2>
        <p className="small muted" style={{ marginBottom: 10 }}>Each source is kept separate, out of 100, last 30 days. ▲▼ compares with the 30 days before.</p>
        <div style={{ overflowX: 'auto' }}><table className="table">
          <thead><tr><th>Skill</th>{SOURCES.map(([k, l]) => <th key={k} style={{ textAlign: 'right' }}>{l}</th>)}</tr></thead>
          <tbody>{s.categories.map(c => (
            <tr key={c.category}><td>{tx(c.name)}</td>{SOURCES.map(([k]) => { const v = (c.sources as any)[k]; return <td key={k} style={{ textAlign: 'right' }}>{v ? <Trend r={v.recent ?? v.all_time} p={v.previous} /> : <span className="muted">—</span>}</td> })}</tr>))}</tbody>
        </table></div>
      </section>}

      <section>
        <h2 style={{ marginBottom: 10 }}>VRN Warrior</h2>
        {badges.length === 0 ? <p className="muted small">Badges reward real skill: certification with 9+/10, 90+ product knowledge, and monthly manager awards.</p> :
          <div className="row-list">{badges.map(b => (
            <div className="row" key={b.badge + b.period}><span className="ico" style={{ background: 'var(--brass-soft)' }}><Award size={18} color="var(--brass)" /></span>
              <span className="grow"><b>{tx(b.name)}</b><div className="small muted">{b.reason}{b.period !== 'all' ? `, ${b.period}` : ''}</div></span></div>))}</div>}
      </section>

      {lb.length > 0 && <section>
        <h2 style={{ marginBottom: 6 }}>This month's leaderboard</h2>
        <p className="small muted" style={{ marginBottom: 10 }}>Ranked by improvement: how much your skill scores rose compared with before this month.</p>
        <table className="table"><thead><tr><th>#</th><th>Name</th><th style={{ textAlign: 'right' }}>Improvement</th><th style={{ textAlign: 'right' }}>Assessed</th></tr></thead>
          <tbody>{lb.map((r, i) => (
            <tr key={r.user_id} style={r.user_id === me?.id ? { background: '#F0F2F7', fontWeight: 700 } : undefined}>
              <td className="num">{i + 1}</td><td>{r.full_name}<div className="small muted">{r.city}</div></td>
              <td className="num" style={{ textAlign: 'right' }}>{r.improvement > 0 ? '+' : ''}{r.improvement}</td><td className="num" style={{ textAlign: 'right' }}>{r.assessments}</td></tr>))}</tbody></table>
      </section>}

      <section>
        <h2 style={{ marginBottom: 10 }}>Exam history</h2>
        <table className="table">
          <thead><tr><th>Session</th><th style={{ textAlign: 'right' }}>Best</th><th style={{ textAlign: 'right' }}>{t('attempts')}</th></tr></thead>
          <tbody>{d.sessions.filter(x => x.unlocked).map(x => (
            <tr key={x.id}><td>{x.seq}. {tx(x.title)}</td><td className="num" style={{ textAlign: 'right' }}>{x.best_score ?? '—'}</td><td className="num" style={{ textAlign: 'right' }}>{x.attempts_used}/{x.attempts_allowed}</td></tr>))}</tbody>
        </table>
      </section>
    </div>
  )
}
