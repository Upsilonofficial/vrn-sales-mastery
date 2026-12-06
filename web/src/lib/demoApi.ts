import type { Api } from './api'
import type {
  Alert, Badge, LeaderRow, Notification, SkillSummary, TeamMember,
  AuditRow, Dashboard, EffectivePerm, Employee, ExamResult, Me, Permission, PermModule, SessionCard, Submission, PermChange,
} from './types'

/**
 * DEMO MODE — runs entirely in the browser with sample data so the design and flows can be reviewed
 * before a Supabase project exists. It mirrors the fixed exam rules, but it is NOT a security boundary.
 * Session titles come from the brief's *suggested* areas; questions are generic field-sales samples,
 * not company content. Both are replaced by real content after the video research is completed.
 */
const wait = (ms = 250) => new Promise(r => setTimeout(r, ms))
const uid = () => Math.random().toString(36).slice(2, 10)

const MODULES: [string, string, string[]][] = [
  ['dashboard', 'Dashboard Access', ['view']], ['employees', 'Employee Management', ['view', 'create', 'edit', 'delete', 'assign', 'export']],
  ['registrations', 'Registration Approval', ['view', 'approve', 'reject']], ['employee_profile', 'Employee Profile View/Edit', ['view', 'edit']],
  ['admins', 'Admin Management', ['view', 'create', 'edit', 'delete', 'manage']], ['managers', 'Manager Management', ['view', 'create', 'edit', 'delete', 'manage']],
  ['roles', 'Role Management', ['view', 'create', 'edit', 'delete', 'manage']], ['permissions', 'Permission Management', ['view', 'manage', 'delegate']],
  ['training_programmes', 'Training Programme Management', ['view', 'create', 'edit', 'delete', 'assign']], ['video_library', 'Video Library Management', ['view', 'create', 'edit', 'delete']],
  ['sessions_chapters', 'Session and Chapter Management', ['view', 'create', 'edit', 'delete']], ['learning_material', 'Learning Material Management', ['view', 'create', 'edit', 'delete']],
  ['question_bank', 'Question Bank Management', ['view', 'create', 'edit', 'delete', 'export']], ['exam_settings', 'Examination Settings', ['view', 'edit']],
  ['exam_results', 'Exam Results and Attempts', ['view', 'export']], ['extra_attempts', 'Extra Attempt Approval', ['view', 'approve', 'reject']],
  ['smart_revision', 'Smart Revision Management', ['view', 'manage']], ['ai_roleplay', 'AI Roleplay Management', ['view', 'manage']],
  ['market_assignments', 'Market Assignment Management', ['view', 'create', 'edit', 'delete', 'assign']], ['manager_review', 'Manager Review and Approval', ['view', 'approve', 'reject']],
  ['skill_analytics', 'Skill Analytics', ['view', 'export']], ['employee_performance', 'Employee Performance', ['view', 'export']],
  ['reports', 'Reports and Data Export', ['view', 'export']], ['notifications', 'Notifications', ['view', 'create', 'manage']],
  ['audit_logs', 'Audit Logs', ['view', 'export']], ['security_alerts', 'Security Alerts', ['view', 'manage']],
  ['system_settings', 'System Settings', ['view', 'edit']], ['backup_recovery', 'Data Backup and Recovery', ['view', 'manage']],
]
const PERMS: Permission[] = MODULES.flatMap(([m, , acts]) => acts.map(a => ({ key: `${m}.${a}`, module_key: m, action: a,
  sensitive: ['delete', 'approve', 'manage', 'delegate', 'reject'].includes(a) })))
const ROLE_DEFAULTS: Record<string, string[]> = {
  admin: PERMS.filter(p => !['admins', 'roles', 'backup_recovery', 'system_settings', 'permissions'].includes(p.module_key) && p.action !== 'delete').map(p => p.key).concat('permissions.view'),
  manager: ['dashboard.view', 'employees.view', 'employee_profile.view', 'exam_results.view', 'manager_review.view', 'manager_review.approve',
    'manager_review.reject', 'employee_performance.view', 'skill_analytics.view', 'smart_revision.view', 'ai_roleplay.view', 'market_assignments.view'],
  salesman: [],
}
const overrides: Record<string, Record<string, { effect: 'grant' | 'revoke'; can_delegate: boolean }>> = {}

const now = Date.now(), day = 86400000
const people: Employee[] = [
  { id: 'u-sa', full_name: 'Super Admin', email: 'owner@vrnlifestyle.in', mobile: '9800000001', city: 'Ahmedabad', state: 'Gujarat', role_key: 'super_admin', status: 'ACTIVE', manager_id: null, created_at: new Date(now - 60 * day).toISOString() },
  { id: 'u-ad', full_name: 'Asha Patel', email: 'asha@vrnlifestyle.in', mobile: '9800000002', city: 'Ahmedabad', state: 'Gujarat', role_key: 'admin', status: 'ACTIVE', manager_id: null, created_at: new Date(now - 40 * day).toISOString() },
  { id: 'u-mg', full_name: 'Mehul Shah', email: 'mehul@vrnlifestyle.in', mobile: '9800000003', city: 'Surat', state: 'Gujarat', role_key: 'manager', status: 'ACTIVE', manager_id: 'u-ad', created_at: new Date(now - 30 * day).toISOString() },
  { id: 'u-s1', full_name: 'Ravi Solanki', email: 'ravi@vrnlifestyle.in', mobile: '9800000004', city: 'Surat', state: 'Gujarat', role_key: 'salesman', status: 'ACTIVE', manager_id: 'u-mg', created_at: new Date(now - 6 * day).toISOString() },
  { id: 'u-s2', full_name: 'Kiran Desai', email: 'kiran@vrnlifestyle.in', mobile: '9800000005', city: 'Vadodara', state: 'Gujarat', role_key: 'salesman', status: 'ACTIVE', manager_id: 'u-mg', created_at: new Date(now - 9 * day).toISOString() },
  { id: 'u-s3', full_name: 'Imran Qureshi', email: 'imran@vrnlifestyle.in', mobile: '9800000006', city: 'Rajkot', state: 'Gujarat', role_key: 'salesman', status: 'PENDING_APPROVAL', manager_id: null, created_at: new Date(now - 1 * day).toISOString() },
  { id: 'u-s4', full_name: 'Pooja Rathod', email: 'pooja@vrnlifestyle.in', mobile: '9800000007', city: 'Bhavnagar', state: 'Gujarat', role_key: 'salesman', status: 'PENDING_APPROVAL', manager_id: null, created_at: new Date(now - 2 * 3600000).toISOString() },
  { id: 'u-s5', full_name: 'Sunil Yadav', email: 'sunil@vrnlifestyle.in', mobile: '9800000008', city: 'Mumbai', state: 'Maharashtra', role_key: 'salesman', status: 'SUSPENDED', manager_id: null, created_at: new Date(now - 50 * day).toISOString() },
]

const SESSION_TITLES: [string, string, string][] = [
  ['Salesman mindset', 'सेल्समैन की सोच', 'સેલ્સમેનની માનસિકતા'],
  ['First impression', 'पहली छाप', 'પ્રથમ છાપ'],
  ['Understanding the retailer', 'रिटेलर को समझना', 'રિટેલરને સમજવું'],
  ['Finding the need', 'ज़रूरत पहचानना', 'જરૂરિયાત ઓળખવી'],
  ['Presenting the product', 'प्रोडक्ट प्रेज़ेंटेशन', 'પ્રોડક્ટ પ્રેઝન્ટેશન'],
  ['Handling objections', 'आपत्तियों का जवाब', 'વાંધાઓનો જવાબ'],
  ['Closing the order', 'ऑर्डर क्लोज़ करना', 'ઓર્ડર ક્લોઝ કરવો'],
  ['Repeat orders', 'रिपीट ऑर्डर', 'રિપીટ ઓર્ડર'],
]
const DUR = 30 // demo video length in seconds
const sessions: SessionCard[] = SESSION_TITLES.map(([en, hi, gu], i) => ({
  id: `s${i + 1}`, seq: i + 1, title: { en, hi, gu }, programme_id: 'p1', duration: DUR, video_provider: 'youtube', video_ref: '',
  unlocked: i <= 2, passed: i < 2, locked_out: false, attempts_used: i < 2 ? 1 : 0, attempts_allowed: 3,
  video_done: i < 2, best_score: i === 0 ? 9 : i === 1 ? 8 : null, resume_at: null, watched_pct: null,
}))
const SAMPLE_Q: [string, string[], number, string][] = [
  ['दुकान में घुसते ही सबसे पहले क्या करना चाहिए?', ['सीधे रेट बताना', 'मुस्कुराकर नमस्ते और अपना परिचय', 'दूसरे ब्रांड की बुराई', 'फ़ोन पर बात करते रहना'], 1, 'अच्छी शुरुआत भरोसा बनाती है।'],
  ['रिटेलर बोले "अभी टाइम नहीं है" — सही जवाब?', ['बहस करना', 'चले जाना और कभी न लौटना', 'छोटा समय माँगना या अगला समय तय करना', 'ज़बरदस्ती कैटलॉग खोलना'], 2, 'उसका समय मानें, अगला मौका तय करें।'],
  ['ज़रूरत समझने का सबसे अच्छा तरीका?', ['खुले सवाल पूछना और सुनना', 'लगातार बोलते रहना', 'सिर्फ़ डिस्काउंट की बात', 'कुछ न पूछना'], 0, 'सवाल और सुनना ज़रूरत सामने लाते हैं।'],
  ['फ़ीचर और फ़ायदे में फ़र्क?', ['कोई फ़र्क नहीं', 'फ़ायदा बताता है कि ग्राहक को क्या मिलेगा', 'फ़ीचर हमेशा ज़्यादा ज़रूरी', 'फ़ायदा सिर्फ़ कीमत है'], 1, 'ग्राहक फ़ायदे पर खरीदता है।'],
  ['आपत्ति आने पर पहला कदम?', ['ध्यान से सुनना और स्वीकार करना', 'तुरंत काटना', 'नाराज़ होना', 'विषय बदलना'], 0, 'पहले सुनें, फिर जवाब दें।'],
  ['प्रतियोगी ब्रांड के बारे में कैसे बात करें?', ['उसकी बुराई करें', 'अपने प्रोडक्ट की खूबियाँ तथ्य के साथ बताएँ', 'झूठी तुलना करें', 'चुप रहें'], 1, 'बुराई से भरोसा घटता है।'],
  ['ऑर्डर माँगने का सही समय?', ['जब ग्राहक रुचि के संकेत दे', 'पहले ही वाक्य में', 'कभी नहीं', 'जाते समय दरवाज़े पर'], 0, 'खरीद संकेत पहचानें।'],
  ['रिपीट ऑर्डर के लिए सबसे ज़रूरी?', ['समय पर फ़ॉलो-अप और वादा निभाना', 'सिर्फ़ एक बार मिलना', 'फ़ोन न उठाना', 'हर बार नया ब्रांड'], 0, 'भरोसा रिपीट ऑर्डर लाता है।'],
  ['डेमो दिखाते समय?', ['ग्राहक को खुद अनुभव करने दें', 'जल्दी-जल्दी खत्म करें', 'सिर्फ़ ब्रोशर दें', 'डेमो न करें'], 0, 'अनुभव से यकीन बनता है।'],
  ['बात करते समय बॉडी लैंग्वेज?', ['आँख मिलाकर, सीधे खड़े होकर', 'हाथ बाँधकर', 'नीचे देखते हुए', 'फ़ोन चलाते हुए'], 0, 'आत्मविश्वास दिखता है।'],
  ['"कीमत ज़्यादा है" पर पहला जवाब?', ['तुरंत डिस्काउंट', 'वैल्यू और फ़ायदा समझाना', 'बहस', 'चले जाना'], 1, 'पहले वैल्यू, फिर बात।'],
  ['विज़िट के बाद क्या करें?', ['नोट्स लिखें और फ़ॉलो-अप तय करें', 'भूल जाएँ', 'अगले दिन नया इलाका', 'कुछ नहीं'], 0, 'फ़ॉलो-अप ही ऑर्डर बनाता है।'],
]
type Attempt = { id: string; session: string; qs: number[]; orders: number[][]; no: number; done: boolean }
const attempts: Attempt[] = []
const watched: Record<string, { pos: number; t: number; buckets: Set<number>; playing: boolean }> = {}
const audit: AuditRow[] = []
let auditId = 1
const log = (event_type: string, module: string, risk: AuditRow['risk'] = 'info', status = 'ok', details: Record<string, unknown> = {}, subject: string | null = null) =>
  audit.unshift({ id: auditId++, created_at: new Date().toISOString(), actor_id: current?.id ?? null, subject_id: subject ?? current?.id ?? null, event_type, module, status, risk, details })
;[['registration', 'auth', 'u-s4'], ['email_verified', 'auth', 'u-s4'], ['exam_passed', 'exam', 'u-s2'], ['video_completed', 'training', 'u-s1']]
  .forEach(([e, m, s], i) => audit.push({ id: auditId++, created_at: new Date(now - (i + 1) * 3600000).toISOString(), actor_id: s, subject_id: s, event_type: e, module: m, status: 'ok', risk: 'info', details: {} }))
audit.push({ id: auditId++, created_at: new Date(now - 7 * 3600000).toISOString(), actor_id: 'u-s5', subject_id: 'u-s5', event_type: 'privilege_escalation_attempt', module: 'security', status: 'blocked', risk: 'high', details: { reason: 'OUTSIDE_DELEGATION_SCOPE' } })
const submissions: Submission[] = [
  { id: 'sub1', user_name: 'Kiran Desai', assignment_title: { en: 'Visit five retailers', hi: 'पाँच रिटेलर विज़िट करें' }, text_body: 'Visited 5 shops on Alkapuri road; 2 asked for a follow-up call next week.', status: 'submitted', created_at: new Date(now - 5 * 3600000).toISOString() },
]

const H = 3600000
const alerts: Alert[] = [
  { id: 'al1', created_at: new Date(now - 7 * H).toISOString(), last_seen_at: new Date(now - 6 * H).toISOString(), occurrences: 3, subject_id: 'u-s5', subject_name: 'Sunil Yadav',
    kind: 'privilege_escalation', risk: 'HIGH', summary: 'privilege escalation: OUTSIDE_DELEGATION_SCOPE', status: 'open', notes: [] },
  { id: 'al2', created_at: new Date(now - 26 * H).toISOString(), last_seen_at: new Date(now - 25 * H).toISOString(), occurrences: 4, subject_id: 'u-s2', subject_name: 'Kiran Desai',
    kind: 'suspicious_video_completion', risk: 'MEDIUM', summary: 'suspicious video completion', status: 'investigating',
    notes: [{ by: 'u-ad', at: new Date(now - 20 * H).toISOString(), action: 'investigate', text: 'Kiran says the network kept dropping. Watching.' }] },
]
const notes: Notification[] = [
  { id: 'n1', kind: 'assignment', title: 'Assignment resubmit requested', body: 'Photo blurry hai — shop ka board dikhna chahiye.', link: '/assignments', read_at: null, created_at: new Date(now - 3 * H).toISOString() },
  { id: 'n2', kind: 'announcement', title: 'Diwali stock arrives Monday', body: 'Sample announcement for the demo.', link: null, read_at: null, created_at: new Date(now - 20 * H).toISOString() },
  { id: 'n3', kind: 'training', title: 'Next session unlocked', body: null, link: '/training', read_at: new Date(now - 30 * H).toISOString(), created_at: new Date(now - 48 * H).toISOString() },
]
const CATS: [string, string, string][] = [['product_knowledge', 'Product Knowledge', 'प्रोडक्ट नॉलेज'], ['communication', 'Communication', 'कम्युनिकेशन'], ['presentation', 'Presentation', 'प्रेज़ेंटेशन'],
  ['customer_handling', 'Customer Handling', 'ग्राहक संभालना'], ['objection_handling', 'Objection Handling', 'आपत्ति संभालना'], ['negotiation', 'Negotiation', 'मोलभाव'],
  ['closing', 'Closing Skills', 'क्लोज़िंग'], ['market_execution', 'Market Execution', 'मार्केट एक्ज़िक्यूशन']]
const team: TeamMember[] = [
  { id: 'u-s1', full_name: 'Ravi Solanki', city: 'Surat', passed: 2, total: 8, deadline_at: new Date(now + 9 * day).toISOString(), training_certified_at: null, market_ready_at: null, pending_reviews: 0, open_alerts: 0, last_activity: new Date(now - 2 * H).toISOString() },
  { id: 'u-s2', full_name: 'Kiran Desai', city: 'Vadodara', passed: 8, total: 8, deadline_at: null, training_certified_at: new Date(now - 2 * day).toISOString(), market_ready_at: null, pending_reviews: 1, open_alerts: 1, last_activity: new Date(now - 5 * H).toISOString() },
]
let privacyOk = false
const extra = [{ id: 'x1', user_name: 'Kiran Desai', session_title: { en: 'Handling objections', hi: 'आपत्तियों का जवाब' }, reason: 'Network dropped during attempt 3 (sample)', created_at: new Date(now - 4 * H).toISOString(), attempts_used: 3 }]

let current: Me | null = null
try { const s = sessionStorage.getItem('vrn-demo-user'); if (s) current = JSON.parse(s) } catch { /* storage unavailable */ }
const toMe = (e: Employee): Me => ({ id: e.id, full_name: e.full_name, email: e.email, role_key: e.role_key, status: e.status, preferred_lang: 'hi', city: e.city, state: e.state })
const listeners = new Set<() => void>()
const emit = () => listeners.forEach(l => l())
const shuffle = <T,>(a: T[]) => { const b = [...a]; for (let i = b.length - 1; i > 0; i--) { const j = Math.floor(Math.random() * (i + 1)); [b[i], b[j]] = [b[j], b[i]] } return b }
const has = (u: Employee, p: string) => u.role_key === 'super_admin' || (overrides[u.id]?.[p]?.effect === 'grant') ||
  (overrides[u.id]?.[p]?.effect !== 'revoke' && (ROLE_DEFAULTS[u.role_key] ?? []).includes(p))
const me = () => people.find(p => p.id === current?.id)!

export function demoApi(): Api & { loginAs(id: string): void } {
  return {
    mode: 'demo',
    loginAs(id) {
      const e = people.find(p => p.id === id)!; current = toMe(e)
      try { sessionStorage.setItem('vrn-demo-user', JSON.stringify(current)) } catch { /* ignore */ }
      log('login', 'auth'); emit()
    },
    async register() { await wait() }, async verifyEmailOtp() { await wait() },
    async setPassword() { await wait(); current = { ...toMe(people[6]) }; emit() },
    async login(email) {
      await wait(); const e = people.find(p => p.email === email.trim().toLowerCase())
      if (!e) throw new Error('Email or password is incorrect.')
      this.loginAs(e.id)
    },
    async sendPasswordReset() { await wait() },
    async logout() { log('logout', 'client'); current = null; try { sessionStorage.removeItem('vrn-demo-user') } catch { /* ignore */ } emit() },
    async me() { return current },
    onAuthChange(cb) { listeners.add(cb); return () => listeners.delete(cb) },

    async dashboard(): Promise<Dashboard> {
      await wait(120)
      return {
        profile: { name: current!.full_name, lang: 'hi', role: current!.role_key },
        programmes: [{ id: 'p1', title: { en: 'Field Sales Foundation', hi: 'फ़ील्ड सेल्स फ़ाउंडेशन', gu: 'ફીલ્ડ સેલ્સ ફાઉન્ડેશન' },
          deadline_at: new Date(now + 9 * day).toISOString(), completed_at: null, total: sessions.length, passed: sessions.filter(s => s.passed).length }],
        sessions: sessions.map(s => ({ ...s })),
        revision_due: [{ id: 'r1', session_id: 's1', day: 3, due_on: new Date().toISOString().slice(0, 10) }],
        assignments_pending: [{ id: 'a2', title: { en: 'Present products to a retailer', hi: 'एक रिटेलर को प्रोडक्ट प्रेज़ेंट करें', gu: 'એક રિટેલરને પ્રોડક્ટ રજૂ કરો' }, session_id: 's2', status: 'resubmit_requested', feedback: 'Photo blurry hai — shop ka board dikhna chahiye.' }],
        unread_notifications: 2,
      }
    },
    async videoHeartbeat(sid, pos, state) {
      const s = sessions.find(x => x.id === sid)!; if (!s.unlocked) return { completed: false, error: 'SESSION_LOCKED' }
      const w = watched[sid] ??= { pos: 0, t: Date.now(), buckets: new Set(), playing: false }
      const elapsed = (Date.now() - w.t) / 1000, delta = pos - w.pos
      if (w.playing && delta > 0 && delta <= elapsed * 2 + 3) for (let b = Math.floor(w.pos / 5); b <= Math.floor((pos - 0.01) / 5); b++) w.buckets.add(b)
      w.pos = pos; w.t = Date.now(); w.playing = state === 'playing'
      const nb = Math.ceil(s.duration / 5), pct = Math.round(100 * w.buckets.size / nb)
      s.watched_pct = pct; s.resume_at = pos
      if (w.buckets.size >= nb && !s.video_done) { s.video_done = true; log('video_completed', 'training') }
      return { completed: s.video_done, watched_pct: pct }
    },
    async startExam(sid) {
      await wait(); const s = sessions.find(x => x.id === sid)!
      if (!s.unlocked) throw new Error('SESSION_LOCKED')
      const open = attempts.find(a => a.session === sid && !a.done)
      if (!open) {
        if (!s.video_done) throw new Error('VIDEO_NOT_COMPLETED')
        if (s.attempts_used >= s.attempts_allowed) throw new Error('SESSION_LOCKED_NEEDS_ADMIN_APPROVAL')
        const qs = shuffle(SAMPLE_Q.map((_, i) => i)).slice(0, 10)
        attempts.push({ id: uid(), session: sid, qs, orders: qs.map(() => shuffle([0, 1, 2, 3])), no: s.attempts_used + 1, done: false })
        log('exam_started', 'exam')
      }
      const a = attempts.find(x => x.session === sid && !x.done)!
      return { attempt_id: a.id, attempt_no: a.no, questions: a.qs.map((qi, i) => ({ id: String(qi), question: SAMPLE_Q[qi][0], options: a.orders[i].map(o => SAMPLE_Q[qi][1][o]) })) }
    },
    async submitExam(aid, answers): Promise<ExamResult> {
      await wait(400); const a = attempts.find(x => x.id === aid)!; const s = sessions.find(x => x.id === a.session)!
      a.done = true
      const review = a.qs.map((qi, i) => { const orig = a.orders[i][answers[i]]; const q = SAMPLE_Q[qi]
        return { question: q[0], your_answer: q[1][orig] ?? null, correct: orig === q[2], explanation: q[3] } })
      const correct = review.filter(r => r.correct).length, passed = correct >= 8
      s.attempts_used++; s.best_score = Math.max(s.best_score ?? 0, correct)
      if (passed) { s.passed = true; const n = sessions.find(x => x.seq === s.seq + 1); if (n) n.unlocked = true }
      else { s.video_done = false; s.watched_pct = 0; s.resume_at = 0; delete watched[s.id] }
      const left = s.attempts_allowed - s.attempts_used
      if (!passed && left <= 0) s.locked_out = true
      log(passed ? 'exam_passed' : 'exam_failed', 'exam', 'info', 'ok', { score: correct })
      return { correct, total: 10, passed, attempts_left: Math.max(left, 0), locked_out: !passed && left <= 0, must_rewatch: !passed, review }
    },
    async requestExtraAttempt() { await wait(); log('extra_attempt_requested', 'exam') },
    async submitAssignment() { await wait(); log('assignment_submitted', 'assignments') },

    async metrics() {
      await wait(150); const v = people.filter(p => p.id !== current?.id)
      return { total_employees: v.length, pending_registrations: v.filter(p => p.status === 'PENDING_APPROVAL').length,
        active: v.filter(p => p.status === 'ACTIVE').length, inactive: v.filter(p => ['SUSPENDED', 'DEACTIVATED'].includes(p.status)).length,
        not_started: 1, in_progress: 2, behind_schedule: 1, completed: 0, exam_failures_7d: 3, extra_attempts_pending: 1,
        assignments_pending_review: submissions.filter(s => s.status === 'submitted').length, approved: v.filter(p => p.status === 'ACTIVE').length,
        training_certified: team.filter(t => t.training_certified_at).length, market_ready: team.filter(t => t.market_ready_at).length,
        high_risk_alerts_open: alerts.filter(a => a.risk === 'HIGH' && a.status !== 'resolved').length }
    },
    async employees() { await wait(150); return people.filter(p => p.id !== current?.id).map(p => ({ ...p })) },
    async setStatus(id, status) {
      await wait(); const p = people.find(x => x.id === id)!
      if (id === current?.id) return { ok: false, error: 'CANNOT_CHANGE_OWN_STATUS' }
      if (!has(me(), status === 'ACTIVE' ? 'registrations.approve' : 'employees.edit')) { log('access_denied', 'security', 'high', 'blocked'); return { ok: false, error: 'NOT_AUTHORIZED' } }
      log('account_status_changed', 'employees', 'info', 'ok', { from: p.status, to: status }, id); p.status = status; return { ok: true }
    },
    async modules(): Promise<PermModule[]> { return MODULES.map(([key, en], i) => ({ key, sort_order: i + 1, name: { en } })) },
    async permissions() { return PERMS },
    async effectivePermissions(userId): Promise<EffectivePerm[]> {
      await wait(120); const u = people.find(p => p.id === userId)!
      return PERMS.map(p => {
        const o = overrides[userId]?.[p.key]; const inherited = (ROLE_DEFAULTS[u.role_key] ?? []).includes(p.key)
        const source = u.role_key === 'super_admin' ? 'super_admin' : o?.effect === 'revoke' ? 'revoked' : o?.effect === 'grant' ? 'direct' : inherited ? 'inherited' : 'none'
        return { permission_key: p.key, module_key: p.module_key, action: p.action, allowed: has(u, p.key), source, can_delegate: u.role_key === 'super_admin' || !!o?.can_delegate }
      })
    },
    async savePermissions(userId, changes: PermChange[]) {
      await wait(350)
      if (userId === current?.id) { log('privilege_escalation_attempt', 'security', 'high', 'blocked'); return { ok: false, error: 'CANNOT_CHANGE_OWN_PERMISSIONS' } }
      if (me().role_key !== 'super_admin') { log('privilege_escalation_attempt', 'security', 'high', 'blocked'); return { ok: false, error: 'OUTSIDE_DELEGATION_SCOPE' } }
      const o = overrides[userId] ??= {}
      for (const c of changes) { if (c.effect) o[c.perm] = { effect: c.effect, can_delegate: !!c.can_delegate }; else delete o[c.perm]
        log('permission_' + (c.effect ?? 'cleared'), 'permissions', 'medium', 'ok', { perm: c.perm }, userId) }
      return { ok: true }
    },
    async myPermissions() { const u = current && people.find(p => p.id === current!.id); return new Set(u ? PERMS.filter(p => has(u, p.key)).map(p => p.key) : []) },
    async audit() { await wait(120); return audit.slice(0, 200) },
    async pendingSubmissions() { await wait(120); return submissions.filter(s => s.status === 'submitted') },
    async reviewSubmission(id, status) { await wait(); const s = submissions.find(x => x.id === id)!; s.status = status; log('assignment_reviewed', 'assignments', 'info', 'ok', { status }); return { ok: true } },
    async alerts() { await wait(120); return alerts.map(a => ({ ...a })) },
    async alertAction(id, action, note) {
      await wait(); const a = alerts.find(x => x.id === id)!
      if (!has(me(), action === 'note' ? 'security_alerts.view' : 'security_alerts.manage')) return { ok: false, error: 'NOT_AUTHORIZED' }
      if (note) a.notes.push({ by: current!.id, at: new Date().toISOString(), action, text: note })
      a.status = ({ investigate: 'investigating', resolve: 'resolved', escalate: 'escalated', reopen: 'open' } as const)[action as 'investigate'] ?? a.status
      log('alert_' + action, 'security_alerts'); return { ok: true }
    },
    async announce(title, body, audience) {
      await wait(); if (!has(me(), 'notifications.create')) return { ok: false, error: 'NOT_AUTHORIZED' }
      const n = people.filter(p => p.id !== current!.id && p.status === 'ACTIVE' && (audience.all || audience.states?.includes(p.state) || audience.cities?.includes(p.city))).length
      log('announcement_created', 'notifications', 'info', 'ok', { recipients: n }); return { ok: true, recipients: n }
    },
    async notifications() { await wait(100); return notes.map(n => ({ ...n })) },
    async markRead(ids) { notes.forEach(n => { if (!ids || ids.includes(n.id)) n.read_at ??= new Date().toISOString() }) },
    async skillSummary(): Promise<SkillSummary> {
      await wait(120)
      const sample: Record<string, any> = { communication: { exam: [90, 80, 2], roleplay: [70, 55, 3] }, objection_handling: { roleplay: [60, 45, 2] }, market_execution: { assignment: [60, null, 1] }, presentation: { manager: [75, null, 1] } }
      return { certified_at: null, market_ready_at: null, focus: { category: 'market_execution', name: { en: 'Market Execution', hi: 'मार्केट एक्ज़िक्यूशन' }, average: 60 },
        categories: CATS.map(([k, en, hi]) => ({ category: k, name: { en, hi }, sources: Object.fromEntries(Object.entries(sample[k] ?? {}).map(([src, [r, p, n]]: any) => [src, { recent: r, previous: p, all_time: r, count: n }])) })) }
    },
    async leaderboard(): Promise<LeaderRow[]> {
      await wait(120)
      return [{ user_id: 'u-s2', full_name: 'Kiran Desai', city: 'Vadodara', improvement: 14.5, assessments: 6, revisions: 4, badges: 2 },
        { user_id: 'u-s1', full_name: 'Ravi Solanki', city: 'Surat', improvement: 9, assessments: 5, revisions: 2, badges: 1 }]
    },
    async badges(): Promise<Badge[]> { return [{ badge: 'best_presentation', name: { en: 'Best Presentation', hi: 'बेस्ट प्रेज़ेंटेशन', gu: 'બેસ્ટ પ્રેઝન્ટેશન' }, period: '2026-12', reason: 'Clear store demo (sample)', awarded_at: new Date(now - 2 * day).toISOString() }] },
    async team() { await wait(120); return team.map(t => ({ ...t })) },
    async setMarketReady(id, ready, note) {
      await wait(); const t = team.find(x => x.id === id)!
      if (!has(me(), 'manager_review.approve')) return { ok: false, error: 'NOT_AUTHORIZED' }
      if (ready && !t.training_certified_at) return { ok: false, error: 'NOT_TRAINING_CERTIFIED' }
      if (ready && !note.trim()) return { ok: false, error: 'NOTE_REQUIRED' }
      t.market_ready_at = ready ? new Date().toISOString() : null; log(ready ? 'market_ready_granted' : 'market_ready_revoked', 'performance'); return { ok: true }
    },
    async evaluate() { await wait(); if (!has(me(), 'manager_review.approve')) return { ok: false, error: 'NOT_AUTHORIZED' }; log('manager_evaluation', 'performance'); return { ok: true } },
    async award() { await wait(); if (!has(me(), 'manager_review.approve')) return { ok: false, error: 'NOT_AUTHORIZED' }; log('achievement_awarded', 'achievements'); return { ok: true } },
    async extraRequests() { await wait(100); return extra.map(e => ({ ...e })) },
    async decideExtra(id, approve) { await wait(); if (!has(me(), approve ? 'extra_attempts.approve' : 'extra_attempts.reject')) return { ok: false, error: 'NOT_AUTHORIZED' }; extra.splice(extra.findIndex(e => e.id === id), 1); log(approve ? 'extra_attempt_approved' : 'extra_attempt_rejected', 'exam'); return { ok: true } },
    async privacyStatus() { return { version: '2026-12-v1', monitoring: privacyOk, recording: privacyOk } },
    async acceptPrivacy() { privacyOk = true; log('privacy_accepted', 'privacy') },
  }
}
