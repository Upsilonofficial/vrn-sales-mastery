import { Link } from 'react-router-dom'
import { Check, Lock } from 'lucide-react'
import { useI18n } from '../lib/i18n'
import type { SessionCard } from '../lib/types'
import { fmtTime } from '../lib/useDashboard'

/** The signature element: training sessions drawn as a salesman's route of shop stops. */
export default function RouteMap({ sessions }: { sessions: SessionCard[] }) {
  const { t, tx } = useI18n()
  const currentId = sessions.find(s => s.unlocked && !s.passed)?.id
  return (
    <ol className="route" style={{ listStyle: 'none', margin: 0, padding: 0 }}>
      {sessions.map(s => {
        const state = s.passed ? 'done' : s.locked_out ? 'lockedout' : s.id === currentId ? 'current' : s.unlocked ? 'open' : 'locked'
        const body = (
          <>
            <div className="pin" aria-hidden>{s.passed ? <Check size={22} strokeWidth={3} /> : !s.unlocked ? <Lock size={18} /> : s.seq}</div>
            <div className="stop-body">
              <h3>{tx(s.title)}</h3>
              <div className="stop-meta">
                {state === 'locked' && <span>{t('locked')}</span>}
                {s.passed && <span className="tag ok">{t('passed')} {s.best_score}/10</span>}
                {s.unlocked && !s.passed && <span>{fmtTime(s.duration)}</span>}
                {s.unlocked && !s.passed && <span className="num">{s.attempts_used}/{s.attempts_allowed} {t('attempts')}</span>}
                {s.locked_out && <span className="tag no">{t('requestAttempt')}</span>}
              </div>
              {state === 'current' && <div className="minibar" aria-label={`${s.watched_pct ?? 0}% ${t('watched')}`}><i style={{ width: `${s.video_done ? 100 : s.watched_pct ?? 0}%` }} /></div>}
            </div>
          </>
        )
        return (
          <li key={s.id}>
            {s.unlocked
              ? <Link to={`/session/${s.id}`} className={`stop ${state}`} aria-current={state === 'current' ? 'step' : undefined}>{body}</Link>
              : <div className={`stop ${state}`} aria-disabled>{body}</div>}
          </li>
        )
      })}
    </ol>
  )
}
