import { useEffect, useState } from 'react'
import { Link, useNavigate, useParams } from 'react-router-dom'
import { X } from 'lucide-react'
import { api } from '../../lib/api'
import { useI18n } from '../../lib/i18n'
import type { ExamResult, ExamStart } from '../../lib/types'
import DemoBanner from '../../components/DemoBanner'
import Watermark from '../../components/Watermark'

const KEYS = ['A', 'B', 'C', 'D', 'E', 'F']

export default function Exam() {
  const { id = '' } = useParams(); const nav = useNavigate(); const { t, lang } = useI18n()
  const [ex, setEx] = useState<ExamStart | null>(null), [err, setErr] = useState('')
  const [ans, setAns] = useState<(number | null)[]>([]), [i, setI] = useState(0)
  const [res, setRes] = useState<ExamResult | null>(null), [busy, setBusy] = useState(false), [asked, setAsked] = useState(false)
  useEffect(() => { api.startExam(id, lang).then(e => { setEx(e); setAns(e.questions.map(() => null)) }, e => setErr(e.message)) }, [id])

  if (err) return (
    <div className="app"><div className="page">
      <div className="error" role="alert">{err === 'VIDEO_NOT_COMPLETED' ? t('watchFull') : err === 'SESSION_LOCKED_NEEDS_ADMIN_APPROVAL' ? t('lockedOut') : err}</div>
      <Link to={`/session/${id}`} className="btn btn-ghost">{t('back')}</Link>
    </div></div>)
  if (!ex) return <div className="app" aria-busy="true" />

  if (res) return (
    <><DemoBanner /><div className="app" style={{ paddingBottom: 32 }}><div className="page">
      <p className="muted">{res.passed ? t('resultPass') : t('resultFail')}</p>
      <div className="score num" style={{ color: res.passed ? 'var(--teal)' : 'var(--ink)' }}>{res.correct}<small>/{res.total}</small></div>
      {!res.passed && !res.locked_out && <p className="notice">{t('rewatchNote')} {res.attempts_left} {t('attempts')}.</p>}
      {res.locked_out && <>
        <p className="error">{t('lockedOut')}</p>
        <button className="btn btn-ghost" disabled={asked} onClick={() => api.requestExtraAttempt(id, '').then(() => setAsked(true))}>{asked ? '✓' : t('requestAttempt')}</button>
      </>}
      <Link to={res.passed ? '/' : `/session/${id}`} className="btn btn-primary btn-block">{res.passed ? t('backToRoute') : t('resume')}</Link>
      <section>
        {res.review.map((r, k) => (
          <div className="review-item" key={k}>
            <p><b>{k + 1}.</b> {r.question}</p>
            <p className="small"><span className={'tag ' + (r.correct ? 'ok' : 'no')}>{r.correct ? '✓' : '✗'}</span> {r.your_answer ?? '—'}</p>
            <p className="small muted">{r.explanation}</p>
          </div>))}
      </section>
    </div></div></>)

  const q = ex.questions[i], complete = ans.every(a => a !== null)
  async function submit() {
    setBusy(true)
    try { setRes(await api.submitExam(ex!.attempt_id, ans as number[])) } catch (e) { setErr((e as Error).message) } finally { setBusy(false) }
  }
  return (
    <><DemoBanner /><div className="app" style={{ paddingBottom: 32 }}>
      <header className="topbar">
        <button className="iconbtn" aria-label="Close" onClick={() => nav(`/session/${id}`)}><X size={20} /></button>
        <span className="muted num" style={{ flex: 1 }}>{t('question')} {i + 1}/{ex.questions.length}</span>
        <span className="tag n">#{ex.attempt_no}</span>
      </header>
      <div className="page">
        <div className="qdots" role="tablist">{ex.questions.map((_, k) => (
          <button key={k} className={(ans[k] !== null ? 'ans ' : '') + (k === i ? 'cur' : '')} onClick={() => setI(k)} aria-label={`${t('question')} ${k + 1}`}>{k + 1}</button>))}</div>
        <div className="q-card" style={{ position: 'relative', overflow: 'hidden' }}>
          <Watermark />
          <h2>{q.question}</h2>
          <div style={{ display: 'grid', gap: 10 }} role="radiogroup">
            {q.options.map((o, k) => (
              <button key={k} className="opt" aria-pressed={ans[i] === k} onClick={() => { const a = [...ans]; a[i] = k; setAns(a); if (i < ex.questions.length - 1) setTimeout(() => setI(i + 1), 180) }}>
                <span className="k">{KEYS[k]}</span><span>{o}</span></button>))}
          </div>
        </div>
        <div style={{ display: 'flex', gap: 10 }}>
          <button className="btn btn-ghost" disabled={i === 0} onClick={() => setI(i - 1)}>{t('back')}</button>
          {i < ex.questions.length - 1
            ? <button className="btn btn-ghost" style={{ flex: 1 }} onClick={() => setI(i + 1)}>{t('next')}</button>
            : <button className="btn btn-primary" style={{ flex: 1 }} disabled={!complete || busy} onClick={submit}>{t('submit')}</button>}
        </div>
        {!complete && i === ex.questions.length - 1 && <p className="small muted">{t('answerAll')}</p>}
      </div>
    </div></>)
}
