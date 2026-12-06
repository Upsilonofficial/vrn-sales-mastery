import type { ReactNode } from 'react'
import LangSwitch from '../../components/LangSwitch'
import DemoBanner from '../../components/DemoBanner'

export default function AuthLayout({ title, sub, step, children }: { title: string; sub?: string; step?: number; children: ReactNode }) {
  return (
    <>
      <DemoBanner />
      <div className="auth">
        <header className="auth-head">
          <div className="wordmark"><i aria-hidden />VRN Sales Mastery<LangSwitch /></div>
          <h1>{title}</h1>
          {sub && <p>{sub}</p>}
          {step !== undefined && <div className="steps" aria-label={`Step ${step} of 3`}>{[1, 2, 3].map(n => <span key={n} className={n <= step ? 'on' : ''} />)}</div>}
        </header>
        <main className="auth-body">{children}</main>
      </div>
    </>
  )
}
