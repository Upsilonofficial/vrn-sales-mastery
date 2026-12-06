import { useState } from 'react'
import { api } from '../../lib/api'
import { useI18n } from '../../lib/i18n'
import AuthLayout from './AuthLayout'

const POINTS: Record<string, string[]> = {
  en: ['We record your activity inside this app only: logins, videos watched, exams, assignments, practice and security events.',
    'We never read your WhatsApp, calls, photos, browsing, other apps, microphone or camera. Audio is recorded only when you press record in a practice or assignment.',
    'Your manager and authorised admins can see your training progress and results. Other salesmen cannot.',
    'Automated security alerts are reviewed by a person. They never lead to action on their own.',
    'Practice recordings are deleted automatically after the retention period set by VRN.'],
  hi: ['हम सिर्फ़ इस ऐप के अंदर की गतिविधि रिकॉर्ड करते हैं: लॉगिन, देखे गए वीडियो, परीक्षा, असाइनमेंट, प्रैक्टिस और सुरक्षा घटनाएँ।',
    'हम आपका WhatsApp, कॉल, फ़ोटो, ब्राउज़िंग, दूसरे ऐप, माइक या कैमरा कभी नहीं देखते। आवाज़ सिर्फ़ तब रिकॉर्ड होती है जब आप खुद रिकॉर्ड दबाते हैं।',
    'आपकी प्रगति और रिज़ल्ट आपके मैनेजर और अधिकृत एडमिन देख सकते हैं। दूसरे सेल्समैन नहीं।',
    'ऑटोमैटिक सुरक्षा अलर्ट को एक इंसान जाँचता है। सिर्फ़ अलर्ट से कोई कार्रवाई नहीं होती।',
    'प्रैक्टिस रिकॉर्डिंग VRN द्वारा तय समय के बाद अपने आप डिलीट हो जाती है।'],
  gu: ['અમે ફક્ત આ એપની અંદરની પ્રવૃત્તિ રેકોર્ડ કરીએ છીએ: લૉગિન, જોયેલા વિડિયો, પરીક્ષા, અસાઇનમેન્ટ, પ્રેક્ટિસ અને સુરક્ષા ઘટનાઓ.',
    'અમે તમારું WhatsApp, કૉલ, ફોટા, બ્રાઉઝિંગ, બીજી એપ, માઇક કે કેમેરા ક્યારેય જોતા નથી. અવાજ ફક્ત ત્યારે રેકોર્ડ થાય છે જ્યારે તમે જાતે રેકોર્ડ દબાવો.',
    'તમારી પ્રગતિ અને પરિણામ તમારા મેનેજર અને અધિકૃત એડમિન જોઈ શકે છે. બીજા સેલ્સમેન નહીં.',
    'ઑટોમેટિક સુરક્ષા અલર્ટ એક વ્યક્તિ તપાસે છે. ફક્ત અલર્ટથી કોઈ પગલાં લેવાતાં નથી.',
    'પ્રેક્ટિસ રેકોર્ડિંગ VRN નક્કી કરે તે સમય પછી આપમેળે ડિલીટ થાય છે.'],
}
export default function PrivacyNotice({ onDone }: { onDone: () => void }) {
  const { lang } = useI18n(); const [busy, setBusy] = useState(false), [rec, setRec] = useState(true)
  return (
    <AuthLayout title={lang === 'en' ? 'Your privacy' : lang === 'gu' ? 'તમારી પ્રાઇવસી' : 'आपकी प्राइवेसी'}>
      <div className="auth-form">
        <ul style={{ margin: 0, paddingLeft: 20, display: 'grid', gap: 10 }}>{POINTS[lang].map(p => <li key={p}>{p}</li>)}</ul>
        <label style={{ display: 'flex', gap: 10, alignItems: 'flex-start' }}>
          <input type="checkbox" checked={rec} onChange={e => setRec(e.target.checked)} style={{ width: 20, height: 20, marginTop: 3, accentColor: 'var(--ink)' }} />
          <span>{lang === 'en' ? 'I agree to audio recording in practice and assignments (optional; needed only for spoken practice).' : lang === 'gu' ? 'પ્રેક્ટિસ અને અસાઇનમેન્ટમાં ઑડિયો રેકોર્ડિંગ માટે સંમત છું (વૈકલ્પિક).' : 'प्रैक्टिस और असाइनमेंट में ऑडियो रिकॉर्डिंग के लिए सहमत हूँ (वैकल्पिक)।'}</span>
        </label>
        <button className="btn btn-primary btn-block" disabled={busy} onClick={async () => {
          setBusy(true); await api.acceptPrivacy('monitoring'); if (rec) await api.acceptPrivacy('recording'); onDone() }}>
          {lang === 'en' ? 'I understand, continue' : lang === 'gu' ? 'સમજાયું, આગળ વધો' : 'समझ गया, आगे बढ़ें'}
        </button>
      </div>
    </AuthLayout>
  )
}
