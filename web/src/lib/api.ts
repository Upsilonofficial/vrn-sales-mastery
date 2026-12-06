import type {
  AuditRow, Dashboard, EffectivePerm, Employee, ExamResult, ExamStart, Me, Ok,
  PermChange, PermModule, Permission, Submission, AccountStatus, Lang,
  Alert, Notification, SkillSummary, LeaderRow, Badge, TeamMember, Audience, ExtraRequest,
} from './types'
import { supabaseApi } from './supabaseApi'
import { demoApi } from './demoApi'

export interface RegisterInput { full_name: string; mobile: string; email: string; city: string; state: string; lang: Lang }

/** One contract, two implementations. The UI never knows which one is active,
 *  except for the visible DEMO banner when no backend is configured. */
export interface Api {
  mode: 'live' | 'demo'
  // auth
  register(input: RegisterInput): Promise<void>            // sends email OTP
  verifyEmailOtp(email: string, code: string): Promise<void>
  setPassword(password: string): Promise<void>
  login(email: string, password: string): Promise<void>
  sendPasswordReset(email: string): Promise<void>
  logout(): Promise<void>
  me(): Promise<Me | null>
  onAuthChange(cb: () => void): () => void
  // salesman
  dashboard(): Promise<Dashboard>
  videoHeartbeat(sessionId: string, position: number, state: 'started' | 'playing' | 'paused' | 'ended'): Promise<{ completed: boolean; watched_pct?: number; error?: string }>
  startExam(sessionId: string, lang: Lang): Promise<ExamStart>
  submitExam(attemptId: string, answers: number[]): Promise<ExamResult>
  requestExtraAttempt(sessionId: string, reason: string): Promise<void>
  submitAssignment(assignmentId: string, text: string): Promise<void>
  // management
  metrics(): Promise<Record<string, number | null>>
  employees(): Promise<Employee[]>
  setStatus(id: string, status: AccountStatus, note?: string): Promise<Ok>
  modules(): Promise<PermModule[]>
  permissions(): Promise<Permission[]>
  effectivePermissions(userId: string): Promise<EffectivePerm[]>
  savePermissions(userId: string, changes: PermChange[]): Promise<Ok>
  myPermissions(): Promise<Set<string>>
  audit(limit?: number): Promise<AuditRow[]>
  pendingSubmissions(): Promise<Submission[]>
  reviewSubmission(id: string, status: 'approved' | 'rejected' | 'resubmit_requested', feedback: string): Promise<Ok>
  // phase 2
  alerts(): Promise<Alert[]>
  alertAction(id: string, action: 'note' | 'investigate' | 'resolve' | 'escalate' | 'reopen', note: string, escalateTo?: string): Promise<Ok>
  announce(title: string, body: string, audience: Audience, priority: 'normal' | 'important'): Promise<Ok & { recipients?: number }>
  notifications(): Promise<Notification[]>
  markRead(ids?: string[]): Promise<void>
  skillSummary(userId?: string): Promise<SkillSummary>
  leaderboard(): Promise<LeaderRow[]>
  badges(userId?: string): Promise<Badge[]>
  team(): Promise<TeamMember[]>
  setMarketReady(userId: string, ready: boolean, note: string): Promise<Ok>
  evaluate(userId: string, category: string, score: number, note: string): Promise<Ok>
  award(userId: string, badge: string, reason: string): Promise<Ok>
  extraRequests(): Promise<ExtraRequest[]>
  decideExtra(id: string, approve: boolean): Promise<Ok>
  privacyStatus(): Promise<{ version: string; monitoring: boolean; recording: boolean }>
  acceptPrivacy(kind: 'monitoring' | 'recording'): Promise<void>
}

const live = !!import.meta.env.VITE_SUPABASE_URL && !!import.meta.env.VITE_SUPABASE_ANON_KEY
export const api: Api = live ? supabaseApi() : demoApi()
