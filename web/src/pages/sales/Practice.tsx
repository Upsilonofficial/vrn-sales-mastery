import { useState } from 'react'
import { MessageSquare, RotateCw } from 'lucide-react'
import { useI18n } from '../../lib/i18n'
import { useDashboard } from '../../lib/useDashboard'

const PERSONAS = [
  ['Price-sensitive retailer', 'कीमत पर अटका रिटेलर'], ['Competitor-loyal retailer', 'दूसरे ब्रांड का वफ़ादार'], ['Busy retailer', 'बहुत व्यस्त रिटेलर'],
  ['Quality-focused retailer', 'क्वालिटी पूछने वाला'], ['Distributor negotiating margins', 'मार्जिन पर मोलभाव करता डिस्ट्रीब्यूटर'], ['Doubtful retailer', 'शक करने वाला रिटेलर'],
  ['Interested buyer', 'रुचि रखने वाला ग्राहक'], ['Retailer refusing to purchase', 'मना करने वाला रिटेलर'], ['Comparing competitors', 'तुलना करने वाला ग्राहक'], ['Difficult objections', 'कठिन आपत्तियाँ'],
]
// Sample cards for the demo; real cards are generated from the researched lessons.
const CARDS = [
  ['ग्राहक "महँगा है" बोले तो?', 'पहले उसकी बात मानें, फिर फ़ायदे और वैल्यू समझाएँ — तुरंत डिस्काउंट नहीं।'],
  ['ज़रूरत कैसे पहचानें?', 'खुले सवाल पूछें: "आपके ग्राहक सबसे ज़्यादा क्या माँगते हैं?" और ध्यान से सुनें।'],
  ['विज़िट के बाद?', 'नोट्स लिखें, अगली तारीख तय करें, वादा समय पर निभाएँ।'],
]

export default function Practice() {
  const { d } = useDashboard(); const { t, tx, lang } = useI18n()
  const [k, setK] = useState(0), [flip, setFlip] = useState(false)
  return (
    <div className="page">
      <h1>{t('practice')}</h1>
      <p className="muted small">Practice never uses your official exam attempts.</p>

      {d && d.revision_due.length > 0 && (
        <section className="row-list">{d.revision_due.map(r => (
          <div className="row" key={r.id}><span className="ico"><RotateCw size={18} /></span>
            <span className="grow"><b>{t('revisionDue')}</b><div className="small muted">{tx(d.sessions.find(s => s.id === r.session_id)?.title)}, Day {r.day}</div></span></div>))}
        </section>)}

      <section style={{ display: 'grid', gap: 12 }}>
        <h2>Flashcards</h2>
        <button className="q-card" style={{ minHeight: 190, textAlign: 'left', cursor: 'pointer', border: 0 }} onClick={() => setFlip(!flip)} aria-live="polite">
          <span className="small muted">{flip ? 'Answer' : `${k + 1}/${CARDS.length}`}</span>
          <h2>{CARDS[k][flip ? 1 : 0]}</h2>
          <span className="small muted">Tap to {flip ? 'see the question' : 'reveal'}</span>
        </button>
        <button className="btn btn-ghost" onClick={() => { setK((k + 1) % CARDS.length); setFlip(false) }}>{t('next')}</button>
      </section>

      <section style={{ display: 'grid', gap: 12 }}>
        <div className="section-head"><h2>Customer practice</h2><span className="tag warn">Simulated</span></div>
        <p className="small muted">Scripted practice partners. Live AI voice conversation is built in but switched off until VRN approves a provider.</p>
        <div className="row-list">{PERSONAS.map(([en, hi]) => (
          <div className="row" key={en}><span className="ico"><MessageSquare size={18} /></span><span className="grow">{lang === 'en' ? en : hi}</span></div>))}
        </div>
      </section>
    </div>
  )
}
