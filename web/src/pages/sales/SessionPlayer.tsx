import { useEffect, useRef, useState } from 'react'
import { Link, useNavigate, useParams } from 'react-router-dom'
import { ArrowLeft, CheckCircle2, Pause, Play, PlayCircle } from 'lucide-react'
import { api } from '../../lib/api'
import { useI18n } from '../../lib/i18n'
import { fmtTime, useDashboard } from '../../lib/useDashboard'
import DemoBanner from '../../components/DemoBanner'
import Watermark from '../../components/Watermark'
import type { I18n } from '../../lib/types'

/** One lesson: a time range of a company video. offset = where it starts on the module's joined timeline. */
type Clip = { video: string; start: number; end: number; title: I18n; offset: number }
const L = {
  watchAll: { en: 'Watch all the lessons to unlock the exam', hi: 'परीक्षा खोलने के लिए सारे लेसन देखें', gu: 'પરીક્ષા ખોલવા માટે બધા લેસન જુઓ' },
  lessons: { en: 'Lessons', hi: 'लेसन', gu: 'લેસન' },
  lesson: { en: 'Lesson', hi: 'लेसन', gu: 'લેસન' },
}
const lessonBtn = (cur: boolean): React.CSSProperties => ({
  width: '100%', display: 'flex', alignItems: 'center', gap: 10, textAlign: 'left', padding: '10px 12px',
  border: `1px solid ${cur ? 'var(--teal)' : 'var(--line)'}`, boxShadow: cur ? 'inset 3px 0 0 var(--teal)' : 'none',
  borderRadius: 'var(--r-md)', background: 'transparent', color: 'inherit', font: 'inherit', cursor: 'pointer',
})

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

/** Index of the lesson that contains a position on the module's joined timeline. */
function clipAt(clips: Clip[], pos: number) {
  let i = 0
  for (let k = 0; k < clips.length; k++) if (clips[k].offset <= pos) i = k
  return i
}

/**
 * Plays only the chosen parts of the company videos, one lesson after another.
 * Positions sent to the server are on the module's joined timeline (lesson offset + time inside the lesson),
 * so the existing 5-second-bucket heartbeat rule works unchanged.
 */
function ClipPlayer({ clips, start, jump, onLesson, beat }: {
  clips: Clip[]; start: number; jump: { idx: number; n: number }; onLesson: (i: number) => void; beat: ReturnType<typeof useHeartbeat>
}) {
  const el = useRef<HTMLDivElement>(null)
  const playerRef = useRef<any>(null)
  const idxRef = useRef(clipAt(clips, start))
  const total = clips.reduce((a, c) => a + (c.end - c.start), 0)
  const vpos = (t: number) => { const c = clips[idxRef.current]; return c.offset + Math.min(c.end - c.start, Math.max(0, t - c.start)) }
  const load = (i: number, from?: number) => {
    const c = clips[i]; idxRef.current = i; onLesson(i)
    playerRef.current?.loadVideoById({ videoId: c.video, startSeconds: from ?? c.start, endSeconds: c.end })
  }
  const lastNext = useRef(0)
  const next = () => {
    if (Date.now() - lastNext.current < 2000) return   // end-of-lesson can be seen by both the timer and the 'ended' event
    lastNext.current = Date.now()
    const i = idxRef.current, c = clips[i]
    if (i + 1 < clips.length) { beat(c.offset + (c.end - c.start), 'playing', true); load(i + 1) }
    else beat(total, 'ended', true)
  }
  useEffect(() => {
    let timer: number
    const i0 = idxRef.current, c0 = clips[i0]
    const from = c0.start + Math.max(0, Math.min(c0.end - c0.start - 2, start - c0.offset))
    onLesson(i0)
    const make = () => {
      playerRef.current = new window.YT.Player(el.current, {
        videoId: c0.video,
        playerVars: { start: Math.floor(from), end: c0.end, rel: 0, modestbranding: 1, playsinline: 1 },
        events: {
          onReady: () => beat(vpos(playerRef.current.getCurrentTime()), 'started', true),
          onStateChange: (e: any) => {
            const p = playerRef.current, t = p.getCurrentTime()
            if (e.data === 1) beat(vpos(t), 'playing', true)
            if (e.data === 2) beat(vpos(t), 'paused', true)
            if (e.data === 0) next()
          },
        },
      })
      timer = window.setInterval(() => {
        const p = playerRef.current
        if (p?.getPlayerState?.() !== 1) return
        const t = p.getCurrentTime(), c = clips[idxRef.current]
        if (t >= c.end - 0.4) { p.pauseVideo(); next() } else beat(vpos(t), 'playing')
      }, 1000)
    }
    if (window.YT?.Player) make()
    else {
      window.onYouTubeIframeAPIReady = make
      if (!document.getElementById('yt-api')) { const s = document.createElement('script'); s.id = 'yt-api'; s.src = 'https://www.youtube.com/iframe_api'; document.body.appendChild(s) }
    }
    return () => { clearInterval(timer); playerRef.current?.destroy?.() }
  }, [])
  useEffect(() => { if (jump.n > 0 && playerRef.current) { beat(vpos(playerRef.current.getCurrentTime?.() ?? 0), 'paused', true); load(jump.idx) } }, [jump.n])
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
  const [lesson, setLesson] = useState(0), [jump, setJump] = useState({ idx: 0, n: 0 })
  const beat = useHeartbeat(id, r => { setDone(r.completed); if (r.watched_pct !== undefined) setPct(r.watched_pct) })
  const s = d?.sessions.find(x => x.id === id)
  useEffect(() => { if (s) { setDone(s.video_done); setPct(s.video_done ? 100 : s.watched_pct ?? 0) } }, [s?.id])
  if (!d) return <div className="app" aria-busy="true" />
  if (!s || !s.unlocked) return <div className="app"><div className="page"><div className="error">{t('locked')}</div><Link to="/training" className="btn btn-ghost">{t('back')}</Link></div></div>
  const buckets = Math.min(30, Math.ceil(s.duration / 5)), on = Math.round(buckets * pct / 100)
  const clips: Clip[] = (s as any).clips ?? []
  const reached = (done ? s.duration : s.duration * pct / 100)
  return (
    <>
      <DemoBanner />
      <div className="app" style={{ paddingBottom: 32 }}>
        <header className="topbar"><button className="iconbtn" aria-label={t('back')} onClick={() => nav('/')}><ArrowLeft size={20} /></button>
          <span className="muted">{s.seq}/{d.sessions.length}</span></header>
        <div className="page">
          <h1>{tx(s.title)}</h1>
          <div className="player">
            {api.mode === 'live' && clips.length > 0
              ? <ClipPlayer clips={clips} start={s.resume_at ?? 0} jump={jump} onLesson={setLesson} beat={beat} />
              : api.mode === 'live' && s.video_provider === 'youtube' && s.video_ref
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
            : <p className="notice">{clips.length ? tx(L.watchAll) : t('watchFull')}</p>}
          {clips.length > 0 && (
            <section aria-label={tx(L.lessons)}>
              <h2 style={{ fontSize: 16, margin: '4px 0 8px' }}>{tx(L.lessons)} · {clips.length}</h2>
              <ol style={{ listStyle: 'none', margin: 0, padding: 0, display: 'grid', gap: 6 }}>
                {clips.map((c, i) => {
                  const len = c.end - c.start, isDone = reached >= c.offset + len - 5, cur = i === lesson
                  return (
                    <li key={i}>
                      <button style={lessonBtn(cur)} aria-current={cur ? 'true' : undefined}
                        onClick={() => { setLesson(i); setJump(j => ({ idx: i, n: j.n + 1 })) }}>
                        {isDone ? <CheckCircle2 size={20} color="var(--teal)" /> : <PlayCircle size={20} />}
                        <span style={{ flex: 1, lineHeight: 1.35 }}><b>{tx(L.lesson)} {i + 1}</b> {tx(c.title)}</span>
                        <span className="small muted num">{fmtTime(len)}</span>
                      </button>
                    </li>
                  )
                })}
              </ol>
            </section>
          )}
          <p className="small muted">{t('passRule')}. {s.attempts_used}/{s.attempts_allowed} {t('attempts')}.</p>
        </div>
      </div>
    </>
  )
}
