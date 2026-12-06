import { useI18n } from '../../lib/i18n'
import { daysLeft, useDashboard } from '../../lib/useDashboard'
import RouteMap from '../../components/RouteMap'

export default function Training() {
  const { d } = useDashboard(); const { t, tx } = useI18n()
  if (!d) return <div className="page" aria-busy="true" />
  return (
    <div className="page">
      {d.programmes.map(p => (
        <section key={p.id} style={{ display: 'grid', gap: 18 }}>
          <div><h1>{tx(p.title)}</h1>
            <p className="muted">{p.passed}/{p.total} {t('sessionsPassed')}, {daysLeft(p.deadline_at) ?? '—'} {t('daysLeft')}</p></div>
          <RouteMap sessions={d.sessions.filter(s => s.programme_id === p.id)} />
        </section>
      ))}
    </div>
  )
}
