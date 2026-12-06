export type Lang = 'en' | 'hi' | 'gu'
export type I18n = Partial<Record<Lang, string>>
export type AccountStatus =
  | 'EMAIL_UNVERIFIED' | 'PENDING_APPROVAL' | 'ACTIVE' | 'REJECTED'
  | 'SUSPENDED' | 'DEACTIVATED' | 'CORRECTION_REQUESTED'
export type RoleKey = 'super_admin' | 'admin' | 'manager' | 'salesman' | string

export interface Me {
  id: string; full_name: string; email: string; role_key: RoleKey; status: AccountStatus
  preferred_lang: Lang; city: string; state: string; status_note?: string | null
}

export interface SessionCard {
  id: string; seq: number; title: I18n; programme_id: string; duration: number
  video_provider: 'youtube' | 'hosted'; video_ref: string
  unlocked: boolean; passed: boolean; locked_out: boolean
  attempts_used: number; attempts_allowed: number; video_done: boolean
  best_score: number | null; resume_at: number | null; watched_pct: number | null
}

export interface Dashboard {
  profile: { name: string; lang: Lang; role: RoleKey }
  programmes: { id: string; title: I18n; deadline_at: string | null; completed_at: string | null; total: number; passed: number }[]
  sessions: SessionCard[]
  revision_due: { id: string; session_id: string; day: number; due_on: string }[]
  assignments_pending: { id: string; title: I18n; session_id: string; status: string | null; feedback: string | null }[]
  unread_notifications: number
}

export interface ExamQuestion { id: string; question: string; options: string[] }
export interface ExamStart { attempt_id: string; attempt_no: number; questions: ExamQuestion[] }
export interface ExamResult {
  correct: number; total: number; passed: boolean; attempts_left: number; locked_out: boolean
  must_rewatch: boolean; review: { question: string; your_answer: string | null; correct: boolean; explanation: string }[]
}

export interface Employee {
  id: string; full_name: string; email: string; mobile: string; city: string; state: string
  role_key: RoleKey; status: AccountStatus; manager_id: string | null; created_at: string
}

export interface Permission { key: string; module_key: string; action: string; sensitive: boolean }
export interface PermModule { key: string; sort_order: number; name: I18n }
export interface EffectivePerm {
  permission_key: string; module_key: string; action: string; allowed: boolean
  source: 'super_admin' | 'revoked' | 'direct' | 'inherited' | 'none'; can_delegate: boolean
}
export interface PermChange { perm: string; effect: 'grant' | 'revoke' | null; can_delegate?: boolean }

export interface AuditRow {
  id: number; created_at: string; actor_id: string | null; subject_id: string | null
  event_type: string; module: string; status: string; risk: 'info' | 'low' | 'medium' | 'high' | 'critical'
  details: Record<string, unknown>
}

export interface Submission {
  id: string; user_name: string; assignment_title: I18n; text_body: string | null
  status: string; created_at: string
}

export type Ok = { ok: boolean; error?: string }

export interface Alert {
  id: string; created_at: string; last_seen_at: string; occurrences: number; subject_id: string | null; subject_name?: string
  kind: string; risk: 'LOW' | 'MEDIUM' | 'HIGH'; summary: string; status: 'open' | 'investigating' | 'resolved' | 'escalated'
  notes: { by: string; at: string; action: string; text: string }[]
}
export interface Notification { id: string; kind: string; title: string; body: string | null; link: string | null; read_at: string | null; created_at: string }
export interface SkillSource { recent: number | null; previous: number | null; all_time: number | null; count: number }
export interface SkillSummary {
  categories: { category: string; name: I18n; sources: Partial<Record<'exam' | 'roleplay' | 'assignment' | 'manager' | 'revision', SkillSource>> }[]
  certified_at: string | null; market_ready_at: string | null
  focus: { category: string; name: I18n; average: number } | null
}
export interface LeaderRow { user_id: string; full_name: string; city: string; improvement: number; assessments: number; revisions: number; badges: number }
export interface Badge { badge: string; name: I18n; period: string; reason: string | null; awarded_at: string }
export interface TeamMember {
  id: string; full_name: string; city: string; passed: number; total: number; deadline_at: string | null
  training_certified_at: string | null; market_ready_at: string | null; pending_reviews: number; open_alerts: number | null; last_activity: string | null
}
export interface ExtraRequest { id: string; user_name: string; session_title: I18n; reason: string | null; created_at: string; attempts_used: number }
export interface Audience { all?: boolean; states?: string[]; cities?: string[]; users?: string[] }
