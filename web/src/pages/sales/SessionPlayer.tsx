import { useEffect, useRef, useState } from 'react'
import { Link, useNavigate, useParams } from 'react-router-dom'
import { ArrowLeft, Pause, Play } from 'lucide-react'
import { api } from '../../lib/api'
import { useI18n } from '../../lib/i18n'
import { fmtTime, useDashboard } from '../../lib/useDashboard'
import DemoBanner from '../../components/DemoBanner'
import Watermark from '../../components/Watermark'

declare global { interface Window { YT: any; onYouTubeIframeAPIReady?: () => void } }
const HEARTBEAT_SEC = 5

/** Sends position heartbeats; the server credits only real elapsed playback (see video_heartbeat). */
function useHeartbeat(sessionId: string, onUpdate: (r: { completed: boolean; watched_pct?: number }) => void) {
  const last = useRef(0)
  return (pos: number, state: 'started' | 'playing' | 'paused' | 'ended', force = false) => {
    const now = Date.now()
    if (!force && now - last.current < HEARTBEAT_SEC * 1000 - 300) return
    last.current = now
    api.videoHeartbeat(sessionId, Math.floor(pos * 10) / 10, state).then(onUpdate, () => {})
  }
}

function YouTubePlayer({ videoId, start, beat }: { videoId: string; start: number; beat: ReturnType<typeof useHeartbeat> }) {
  const el = useRef<HTMLDivElement>(null)
  useEffect(() => {
    let player: any, timer: number
    const make = () => {
      player = new window.YT.Player(el.current, {
        videoId, playerVars: { start: Math.floor(start), rel: 0, modestbranding: 1, playsinline: 1 },
        events: {
          onReady: () => beat(player.getCurrentTime(), 'started', true),
          onStateChange: (e: any) => {
            const t = player.getCurrentTime()
            if (e.data === 1) beat(t, 'playing', true)
            if (e.data === 2) beat(t, 'paused', true)
            if (e.data === 0) beat(t, 'ended', true)
          },
        },
      })
      timer = window.setInterval(() => { if (player?.getPlayerState?.() === 1) beat(player.getCurrentTime(), 'playing') }, 1000)
    }
    if (window.YT?.Player) make()
    else {
      window.onYouTubeIframeAPIReady = make
      if (!document.getElementById('yt-api')) { const s = document.createElement('script'); s.id = 'yt-api'; s.src = 'https://www.youtube.com/iframe_api'; document.body.appendChild(s) }
    }
    return () => { clearInterval(timer); player?.destroy?.() }
  }, [videoId])
  return <div ref={el} />
}

/** Stand-in player for demo mode and for sessions whose video is not yet attached. No seeking. */
function SimPlayer({ duration, start, beat }: { duration: number; start: number; beat: ReturnType<typeof useHeartbeat> }) {
  const [pos, setPos] = useState(start), [playing, setPlaying] = useState(false)
  const posRef = useRef(start)
  useEffect(() => { beat(start, 'started', true) }, [])
  useEffect(() => {
    if (!playing) return
    const id = window.setInterval(() => {
      posRef.current = Math.min(duration, posRef.current + 1); setPos(posRef.current)
      if (posRef.current >= duration) { setPlaying(false); beat(duration, 'ended', true) } else beat(posRef.current, 'playing')
    }, 1000)
    return () => clearInterval(id)
  }, [playing])
  const toggle = () => { const next = !playing; setPlaying(next); beat(posRef.current, next ? 'playing' : 'paused', true) }
  return (
    <div className="sim">
      <button className="bigplay" onClick={toggle} aria-label={playing ? 'Pause' : 'Play'}>{playing ? <Pause size={30} /> : <Play size={30} />}</button>
      <p className="num">{fmtTime(pos)} / {fmtTime(duration)}</p>
      <p className="small" style={{ color: '#B8C0D0' }}>Placeholder player: the training video goes here once it is produced.</p>
    </div>
  )
}

export default function SessionPlayer() {
  const { id = '' } = useParams(); const nav = useNavigate()
  const { d } = useDashboard(); const { t, tx } = useI18n()
  const [done, setDone] = useState(false), [pct, setPct] = useState(0)
  const beat = useHeartbeat(id, r => { setDone(r.completed); if (r.watched_pct !== undefined) setPct(r.watched_pct) })
  const s = d?.sessions.find(x => x.id === id)
  useEffect(() => { if (s) { setDone(s.video_done); setPct(s.video_done ? 100 : s.watched_pct ?? 0) } }, [s?.id])
  if (!d) return <div className="app" aria-busy="true" />
  if (!s || !s.unlocked) return <div className="app"><div className="page"><div className="error">{t('locked')}</div><Link to="/training" className="btn btn-ghost">{t('back')}</Link></div></div>
  const buckets = Math.min(30, Math.ceil(s.duration / 5)), on = Math.round(buckets * pct / 100)
  return (
    <>
      <DemoBanner />
      <div className="app" style={{ paddingBottom: 32 }}>
        <header className="topbar"><button className="iconbtn" aria-label={t('back')} onClick={() => nav('/')}><ArrowLeft size={20} /></button>
          <span className="muted">{s.seq}/{d.sessions.length}</span></header>
        <div className="page">
          <h1>{tx(s.title)}</h1>
          <div className="player">
            {api.mode === 'live' && s.video_provider === 'youtube' && s.video_ref
              ? <YouTubePlayer videoId={s.video_ref} start={s.resume_at ?? 0} beat={beat} />
              : <SimPlayer duration={s.duration} start={s.resume_at ?? 0} beat={beat} />}
            <Watermark />
          </div>
          <div style={{ display: 'grid', gap: 8 }}>
            <div className="watchbar" aria-hidden>{Array.from({ length: buckets }, (_, i) => <i key={i} className={i < on ? 'on' : ''} />)}</div>
            <p className="small muted num">{pct}% {t('watched')}</p>
          </div>
          {s.passed ? <p className="tag ok">{t('passed')} {s.best_score}/10</p>
            : done ? <Link to={`/exam/${s.id}`} className="btn btn-brass btn-block">{t('takeExam')}</Link>
            : <p className="notice">{t('watchFull')}</p>}
          <p className="small muted">{t('passRule')}. {s.attempts_used}/{s.attempts_allowed} {t('attempts')}.</p>
        </div>
      </div>
    </>
  )
}
