import { Link } from 'react-router-dom'
import { ClipboardCheck, Repeat, Award } from 'lucide-react'
import { useAuth } from '../../lib/auth'
import { useI18n } from '../../lib/i18n'
import { daysLeft, useDashboard } from '../../lib/useDashboard'
import RouteMap from '../../components/RouteMap'

export default function Home() {
  const { d, err } = useDashboard(); const { t, tx } = useI18n(); const { me } = useAuth()
  if (err) return <div className="page"><div className="error">{err}</div></div>
  if (!d) return <div className="page" aria-busy="true" />
  const h = new Date().getHours()
  const greet = h < 12 ? t('greetMorning') : h < 17 ? t('greetDay') : t('greetEvening')
  const prog = d.programmes[0]
  const current = d.sessions.find(s => s.unlocked && !s.passed)
  const left = daysLeft(prog?.deadline_at ?? null)
  const fb = d.assignments_pending.find(a => a.feedback)
  return (
    <div className="page">
      <h1>{greet}, {me?.full_name.split(' ')[0]}</h1>

      {current ? (
        <section className="hero" aria-labelledby="next">
          <p className="meta">{t('continueLearning')} — {tx(prog?.title)}, {current.seq}/{d.sessions.length}</p>
          <h2 id="next">{tx(current.title)}</h2>
          <div className="hero-bar"><i style={{ width: `${current.video_done ? 100 : current.watched_pct ?? 0}%` }} /></div>
          <Link to={current.video_done ? `/exam/${current.id}` : `/session/${current.id}`} className="btn btn-primary btn-block">
            {current.video_done ? t('takeExam') : t('resume')}
          </Link>
        </section>
      ) : prog?.completed_at ? <section className="hero"><h2>{t('passed')} — {tx(prog.title)}</h2></section> : null}

      <div className="strip">
        <div className={left !== null && left <= 3 ? 'warn' : ''}><b className="num">{left ?? '—'}</b><span>{t('daysLeft')}</span></div>
        <div><b className="num">{prog?.passed ?? 0}/{prog?.total ?? 0}</b><span>{t('sessionsPassed')}</span></div>
        <div><b className="num">{d.sessions.filter(s => s.best_score === 10).length}</b><span>{t('achievements')}</span></div>
      </div>

      {(d.revision_due.length > 0 || d.assignments_pending.length > 0) && (
        <section>
          <h2 style={{ marginBottom: 10 }}>{t('todayPlan')}</h2>
          <div className="row-list">
            {d.revision_due.map(r => (
              <Link to="/practice" className="row" key={r.id}><span className="ico"><Repeat size={18} /></span>
                <span className="grow"><b>{t('revisionDue')}</b><div className="small muted">{tx(d.sessions.find(s => s.id === r.session_id)?.title)}, Day {r.day}</div></span></Link>
            ))}
            {d.assignments_pending.map(a => (
              <Link to="/assignments" className="row" key={a.id}><span className="ico"><ClipboardCheck size={18} /></span>
                <span className="grow"><b>{tx(a.title)}</b><div className="small muted">{a.status ? a.status.replace(/_/g, ' ') : t('assignments')}</div></span></Link>
            ))}
          </div>
        </section>
      )}

      {fb && (
        <section className="feedback">
          <p className="small muted">{t('managerFeedback')}</p>
          <p>{fb.feedback}</p>
        </section>
      )}

      <section>
        <div className="section-head" style={{ marginBottom: 14 }}><h2>{t('yourRoute')}</h2><Award size={18} color="var(--brass)" aria-hidden /></div>
        <RouteMap sessions={d.sessions} />
      </section>
    </div>
  )
}
