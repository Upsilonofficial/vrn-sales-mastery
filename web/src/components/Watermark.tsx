import { useAuth } from '../lib/auth'
/** Faint, repeating per-user watermark over confidential content. A deterrent: it identifies the source of a leaked photo. */
export default function Watermark() {
  const { me } = useAuth()
  const text = `${me?.full_name ?? ''} ${me?.email ?? ''} ${new Date().toLocaleDateString('en-IN')}`
  return (
    <div aria-hidden style={{ position: 'absolute', inset: 0, pointerEvents: 'none', overflow: 'hidden', zIndex: 5 }}>
      <div style={{ position: 'absolute', inset: '-50%', display: 'flex', flexWrap: 'wrap', gap: '48px 72px', transform: 'rotate(-24deg)', alignContent: 'center' }}>
        {Array.from({ length: 30 }, (_, i) => <span key={i} style={{ color: 'rgba(255,255,255,.13)', fontSize: 13, whiteSpace: 'nowrap', mixBlendMode: 'difference' }}>{text}</span>)}
      </div>
    </div>
  )
}
