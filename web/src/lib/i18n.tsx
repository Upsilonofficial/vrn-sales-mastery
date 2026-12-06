import { createContext, useContext, useState, type ReactNode } from 'react'
import type { I18n, Lang } from './types'

const D = {
  appName: { en: 'VRN Sales Mastery', hi: 'VRN सेल्स मास्टरी', gu: 'VRN સેલ્સ માસ્ટરી' },
  home: { en: 'Home', hi: 'होम', gu: 'હોમ' },
  training: { en: 'My Training', hi: 'मेरी ट्रेनिंग', gu: 'મારી ટ્રેનિંગ' },
  practice: { en: 'Practice', hi: 'प्रैक्टिस', gu: 'પ્રેક્ટિસ' },
  assignments: { en: 'Assignments', hi: 'असाइनमेंट', gu: 'અસાઇનમેન્ટ' },
  performance: { en: 'My Performance', hi: 'मेरा प्रदर्शन', gu: 'મારું પ્રદર્શન' },
  greetMorning: { en: 'Good morning', hi: 'सुप्रभात', gu: 'સુપ્રભાત' },
  greetDay: { en: 'Namaste', hi: 'नमस्ते', gu: 'નમસ્તે' },
  greetEvening: { en: 'Good evening', hi: 'शुभ संध्या', gu: 'શુભ સાંજ' },
  todayPlan: { en: "Today's plan", hi: 'आज का प्लान', gu: 'આજનો પ્લાન' },
  continueLearning: { en: 'Continue learning', hi: 'सीखना जारी रखें', gu: 'શીખવાનું ચાલુ રાખો' },
  resume: { en: 'Resume video', hi: 'वीडियो आगे चलाएँ', gu: 'વિડિયો આગળ ચલાવો' },
  takeExam: { en: 'Take the exam', hi: 'परीक्षा दें', gu: 'પરીક્ષા આપો' },
  daysLeft: { en: 'days left', hi: 'दिन बाकी', gu: 'દિવસ બાકી' },
  deadline: { en: 'Training deadline', hi: 'ट्रेनिंग की आखिरी तारीख', gu: 'ટ્રેનિંગની છેલ્લી તારીખ' },
  sessionsPassed: { en: 'sessions passed', hi: 'सेशन पास', gu: 'સેશન પાસ' },
  managerFeedback: { en: 'Manager feedback', hi: 'मैनेजर का फ़ीडबैक', gu: 'મેનેજરનો ફીડબેક' },
  revisionDue: { en: 'Revision due today', hi: 'आज का रिवीजन', gu: 'આજનું રિવિઝન' },
  achievements: { en: 'Achievements', hi: 'उपलब्धियाँ', gu: 'સિદ્ધિઓ' },
  yourRoute: { en: 'Your route', hi: 'आपका रूट', gu: 'તમારો રૂટ' },
  locked: { en: 'Locked — pass the previous stop first', hi: 'लॉक — पहले पिछला सेशन पास करें', gu: 'લૉક — પહેલાં પાછલું સેશન પાસ કરો' },
  passed: { en: 'Passed', hi: 'पास', gu: 'પાસ' },
  attempts: { en: 'attempts', hi: 'प्रयास', gu: 'પ્રયાસ' },
  watchFull: { en: 'Watch the full video to unlock the exam', hi: 'परीक्षा खोलने के लिए पूरा वीडियो देखें', gu: 'પરીક્ષા ખોલવા માટે આખો વિડિયો જુઓ' },
  watched: { en: 'watched', hi: 'देखा', gu: 'જોયું' },
  submit: { en: 'Submit answers', hi: 'जवाब जमा करें', gu: 'જવાબ જમા કરો' },
  next: { en: 'Next', hi: 'अगला', gu: 'આગળ' },
  back: { en: 'Back', hi: 'पीछे', gu: 'પાછળ' },
  logout: { en: 'Log out', hi: 'लॉग आउट', gu: 'લૉગ આઉટ' },
  login: { en: 'Log in', hi: 'लॉग इन', gu: 'લૉગ ઇન' },
  email: { en: 'Email', hi: 'ईमेल', gu: 'ઇમેઇલ' },
  password: { en: 'Password', hi: 'पासवर्ड', gu: 'પાસવર્ડ' },
  forgot: { en: 'Forgot password?', hi: 'पासवर्ड भूल गए?', gu: 'પાસવર્ડ ભૂલી ગયા?' },
  register: { en: 'New employee? Register', hi: 'नए कर्मचारी? रजिस्टर करें', gu: 'નવા કર્મચારી? રજિસ્ટર કરો' },
  fullName: { en: 'Full name', hi: 'पूरा नाम', gu: 'પૂરું નામ' },
  mobile: { en: 'Mobile number', hi: 'मोबाइल नंबर', gu: 'મોબાઇલ નંબર' },
  city: { en: 'City', hi: 'शहर', gu: 'શહેર' },
  state: { en: 'State', hi: 'राज्य', gu: 'રાજ્ય' },
  sendCode: { en: 'Send verification code', hi: 'वेरिफ़िकेशन कोड भेजें', gu: 'વેરિફિકેશન કોડ મોકલો' },
  enterCode: { en: 'Enter the 6-digit code sent to', hi: 'इस ईमेल पर भेजा 6 अंकों का कोड डालें', gu: 'આ ઇમેઇલ પર મોકલેલો 6 અંકનો કોડ નાખો' },
  verify: { en: 'Verify email', hi: 'ईमेल वेरिफ़ाई करें', gu: 'ઇમેઇલ વેરિફાય કરો' },
  createPassword: { en: 'Create your password', hi: 'अपना पासवर्ड बनाएँ', gu: 'તમારો પાસવર્ડ બનાવો' },
  savePassword: { en: 'Save password', hi: 'पासवर्ड सेव करें', gu: 'પાસવર્ડ સેવ કરો' },
  pendingTitle: { en: 'Waiting for approval', hi: 'मंज़ूरी का इंतज़ार', gu: 'મંજૂરીની રાહ' },
  pendingBody: { en: 'Your email is verified. An admin will review your registration; training opens once you are approved.', hi: 'आपका ईमेल वेरिफ़ाई हो गया है। एडमिन आपका रजिस्ट्रेशन देखेंगे; मंज़ूरी के बाद ट्रेनिंग खुलेगी।', gu: 'તમારો ઇમેઇલ વેરિફાય થઈ ગયો છે. એડમિન તમારું રજિસ્ટ્રેશન જોશે; મંજૂરી પછી ટ્રેનિંગ ખુલશે.' },
  blockedTitle: { en: 'Account not active', hi: 'अकाउंट चालू नहीं है', gu: 'એકાઉન્ટ ચાલુ નથી' },
  blockedBody: { en: 'Please contact your manager or the VRN admin team.', hi: 'कृपया अपने मैनेजर या VRN एडमिन टीम से संपर्क करें।', gu: 'કૃપા કરીને તમારા મેનેજર અથવા VRN એડમિન ટીમનો સંપર્ક કરો.' },
  sendReset: { en: 'Send reset link', hi: 'रीसेट लिंक भेजें', gu: 'રીસેટ લિંક મોકલો' },
  resetSent: { en: 'If this email is registered, a reset link is on its way.', hi: 'अगर यह ईमेल रजिस्टर्ड है, तो रीसेट लिंक भेज दिया गया है।', gu: 'જો આ ઇમેઇલ રજિસ્ટર્ડ હોય, તો રીસેટ લિંક મોકલી દેવાઈ છે.' },
  resultPass: { en: 'You passed this stop', hi: 'आपने यह सेशन पास कर लिया', gu: 'તમે આ સેશન પાસ કરી લીધું' },
  resultFail: { en: 'Not passed this time', hi: 'इस बार पास नहीं हुए', gu: 'આ વખતે પાસ ન થયા' },
  rewatchNote: { en: 'Watch the full video again before your next attempt.', hi: 'अगले प्रयास से पहले पूरा वीडियो दोबारा देखें।', gu: 'આગલા પ્રયાસ પહેલાં આખો વિડિયો ફરી જુઓ.' },
  lockedOut: { en: 'All 3 attempts used. Ask for a 4th attempt — an admin must approve it.', hi: '3 प्रयास पूरे। चौथे प्रयास के लिए अनुरोध करें — एडमिन मंज़ूरी देंगे।', gu: '3 પ્રયાસ પૂરા. ચોથા પ્રયાસ માટે વિનંતી કરો — એડમિન મંજૂરી આપશે.' },
  requestAttempt: { en: 'Request 4th attempt', hi: 'चौथा प्रयास माँगें', gu: 'ચોથો પ્રયાસ માગો' },
  backToRoute: { en: 'Back to my route', hi: 'मेरे रूट पर वापस', gu: 'મારા રૂટ પર પાછા' },
  answerAll: { en: 'Answer all 10 questions to submit.', hi: 'जमा करने के लिए सभी 10 सवालों के जवाब दें।', gu: 'જમા કરવા માટે બધા 10 પ્રશ્નોના જવાબ આપો.' },
  question: { en: 'Question', hi: 'सवाल', gu: 'પ્રશ્ન' },
  passRule: { en: '10 questions, pass with 8 correct', hi: '10 सवाल, पास के लिए 8 सही', gu: '10 પ્રશ્નો, પાસ માટે 8 સાચા' },
} satisfies Record<string, Record<Lang, string>>

export type Key = keyof typeof D
const Ctx = createContext<{ lang: Lang; setLang: (l: Lang) => void; t: (k: Key) => string; tx: (v: I18n | undefined) => string }>(null!)

export function I18nProvider({ children }: { children: ReactNode }) {
  const [lang, setLangState] = useState<Lang>(() => {
    try { return (localStorage.getItem('vrn-lang') as Lang) || 'hi' } catch { return 'hi' }
  })
  const setLang = (l: Lang) => { setLangState(l); try { localStorage.setItem('vrn-lang', l) } catch { /* ignore */ } document.documentElement.lang = l }
  const t = (k: Key) => D[k][lang]
  const tx = (v: I18n | undefined) => (v && (v[lang] || v.hi || v.en)) || ''
  return <Ctx.Provider value={{ lang, setLang, t, tx }}>{children}</Ctx.Provider>
}
export const useI18n = () => useContext(Ctx)
