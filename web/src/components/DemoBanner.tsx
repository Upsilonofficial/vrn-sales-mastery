import { api } from '../lib/api'
export default function DemoBanner() {
  if (api.mode !== 'demo') return null
  return <div className="demo-banner" role="note"><b>Demo mode</b> — sample data in your browser only. Connect Supabase to go live.</div>
}
