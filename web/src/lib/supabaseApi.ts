import { createClient, type SupabaseClient } from '@supabase/supabase-js'
import type { Api } from './api'
import type { Me, Ok } from './types'

const APP_VERSION = '0.1.0'

/** Live backend: every rule is enforced by Postgres functions + RLS (see supabase/migrations). */
export function supabaseApi(): Api {
  const sb: SupabaseClient = createClient(import.meta.env.VITE_SUPABASE_URL, import.meta.env.VITE_SUPABASE_ANON_KEY, {
    auth: { persistSession: true, autoRefreshToken: true, detectSessionInUrl: true },
    global: { headers: { 'x-app-version': APP_VERSION, 'x-client-device': navigator.userAgent.slice(0, 120) } },
  })

  async function rpc<T>(fn: string, args?: Record<string, unknown>): Promise<T> {
    const { data, error } = await sb.rpc(fn, args)
    if (error) throw new Error(error.message)
    // Security denials come back as {ok:false,error} so they can be audit-logged server-side
    if (data && typeof data === 'object' && 'ok' in data && (data as Ok).ok === false) throw new Error((data as Ok).error)
    return data as T
  }
  const okRpc = async (fn: string, args: Record<string, unknown>): Promise<Ok> => {
    const { data, error } = await sb.rpc(fn, args)
    if (error) return { ok: false, error: error.message }
    return data as Ok
  }

  return {
    mode: 'live',
    async register(i) {
      // Step 1 of 3: email OTP creates the auth user with registration metadata (no SMS).
      const { error } = await sb.auth.signInWithOtp({
        email: i.email,
        options: { shouldCreateUser: true, data: { full_name: i.full_name, mobile: i.mobile, city: i.city, state: i.state, lang: i.lang } },
      })
      if (error) throw error
    },
    async verifyEmailOtp(email, code) {
      const { error } = await sb.auth.verifyOtp({ email, token: code, type: 'email' })
      if (error) throw error
    },
    async setPassword(password) {
      const { error } = await sb.auth.updateUser({ password })
      if (error) throw error
      await sb.rpc('report_client_event', { p_event: 'password_changed' })
    },
    async login(email, password) {
      const { error } = await sb.auth.signInWithPassword({ email, password })
      if (error) {
        await sb.rpc('report_failed_login', { p_email: email }).then(() => {}, () => {})
        throw error
      }
      await sb.rpc('record_login', { p_device: navigator.userAgent.slice(0, 120), p_app_version: APP_VERSION })
    },
    async sendPasswordReset(email) {
      const { error } = await sb.auth.resetPasswordForEmail(email, { redirectTo: `${location.origin}${location.pathname}#/set-password` })
      if (error) throw error
    },
    async logout() {
      await sb.rpc('report_client_event', { p_event: 'logout' }).then(() => {}, () => {})
      await sb.auth.signOut()
    },
    async me() {
      const { data: { user } } = await sb.auth.getUser()
      if (!user) return null
      const { data } = await sb.from('profiles').select('id,full_name,email,role_key,status,preferred_lang,city,state,status_note').eq('id', user.id).maybeSingle()
      return (data as Me) ?? null
    },
    onAuthChange(cb) {
      const { data } = sb.auth.onAuthStateChange(() => cb())
      return () => data.subscription.unsubscribe()
    },
    dashboard: () => rpc('my_dashboard'),
    videoHeartbeat: (s, p, st) => rpc('video_heartbeat', { p_session: s, p_position: p, p_state: st }),
    startExam: (s, lang) => rpc('start_exam', { p_session: s, p_lang: lang }),
    submitExam: (a, answers) => rpc('submit_exam', { p_attempt: a, p_answers: answers }),
    requestExtraAttempt: (s, reason) => rpc('request_extra_attempt', { p_session: s, p_reason: reason }),
    async submitAssignment(id, text) { await rpc('submit_assignment', { p_assignment: id, p_text: text, p_files: [] }) },
    metrics: () => rpc('admin_metrics'),
    async employees() {
      const { data, error } = await sb.from('profiles').select('id,full_name,email,mobile,city,state,role_key,status,manager_id,created_at').order('created_at', { ascending: false })
      if (error) throw error
      return data ?? []
    },
    setStatus: (id, status, note) => okRpc('admin_set_status', { p_target: id, p_status: status, p_note: note ?? null }),
    async modules() { const { data } = await sb.from('permission_modules').select('*').order('sort_order'); return data ?? [] },
    async permissions() { const { data } = await sb.from('permissions').select('*'); return data ?? [] },
    effectivePermissions: (u) => rpc('effective_permissions', { p_user: u }),
    savePermissions: (u, changes) => okRpc('save_user_permissions', { p_target: u, p_changes: changes }),
    async myPermissions() {
      const { data: { user } } = await sb.auth.getUser()
      if (!user) return new Set()
      const rows = await rpc<{ permission_key: string; allowed: boolean }[]>('effective_permissions', { p_user: user.id })
      return new Set(rows.filter(r => r.allowed).map(r => r.permission_key))
    },
    async audit(limit = 200) {
      const { data, error } = await sb.from('audit_log').select('*').order('created_at', { ascending: false }).limit(limit)
      if (error) throw error
      return data ?? []
    },
    async pendingSubmissions() {
      const { data, error } = await sb.from('assignment_submissions')
        .select('id,text_body,status,created_at, profiles!assignment_submissions_user_id_fkey(full_name), assignments(title)')
        .eq('status', 'submitted').order('created_at')
      if (error) throw error
      return (data ?? []).map((r: any) => ({ id: r.id, text_body: r.text_body, status: r.status, created_at: r.created_at,
        user_name: r.profiles?.full_name ?? '—', assignment_title: r.assignments?.title ?? {} }))
    },
    reviewSubmission: (id, status, feedback) => okRpc('review_assignment', { p_submission: id, p_status: status, p_feedback: feedback }),
    async alerts() {
      const { data, error } = await sb.from('security_alerts').select('*, profiles!security_alerts_subject_id_fkey(full_name)').order('last_seen_at', { ascending: false }).limit(200)
      if (error) throw error
      return (data ?? []).map((a: any) => ({ ...a, subject_name: a.profiles?.full_name }))
    },
    alertAction: (id, action, note, to) => okRpc('alert_action', { p_alert: id, p_action: action, p_note: note, p_escalate_to: to ?? null }),
    announce: (title, body, audience, priority) => okRpc('create_announcement', { p_title: title, p_body: body, p_audience: audience, p_priority: priority }) as any,
    async notifications() {
      const { data, error } = await sb.from('notifications').select('*').order('created_at', { ascending: false }).limit(100)
      if (error) throw error
      return data ?? []
    },
    async markRead(ids) { await sb.rpc('mark_notifications_read', { p_ids: ids ?? null }) },
    async skillSummary(userId) {
      const id = userId ?? (await sb.auth.getUser()).data.user!.id
      return rpc('skill_summary', { p_user: id })
    },
    leaderboard: () => rpc('monthly_leaderboard', {}),
    async badges(userId) {
      const id = userId ?? (await sb.auth.getUser()).data.user!.id
      const { data } = await sb.from('user_achievements').select('badge,period,reason,awarded_at, achievements(name)').eq('user_id', id).order('awarded_at', { ascending: false })
      return (data ?? []).map((b: any) => ({ ...b, name: b.achievements?.name ?? {} }))
    },
    team: () => rpc('team_overview'),
    setMarketReady: (u, ready, note) => okRpc('set_market_ready', { p_user: u, p_ready: ready, p_note: note }),
    evaluate: (u, c, score, note) => okRpc('manager_evaluate', { p_user: u, p_category: c, p_score: score, p_note: note }),
    award: (u, b, reason) => okRpc('award_achievement', { p_user: u, p_badge: b, p_reason: reason }),
    async extraRequests() {
      const { data, error } = await sb.from('extra_attempt_requests')
        .select('id,reason,created_at,user_id,session_id, profiles!extra_attempt_requests_user_id_fkey(full_name), sessions(title)').eq('status', 'pending').order('created_at')
      if (error) throw error
      return (data ?? []).map((r: any) => ({ id: r.id, reason: r.reason, created_at: r.created_at, user_name: r.profiles?.full_name ?? '—', session_title: r.sessions?.title ?? {}, attempts_used: 3 }))
    },
    decideExtra: (id, approve) => okRpc('decide_extra_attempt', { p_request: id, p_approve: approve }),
    privacyStatus: () => rpc('my_privacy_status'),
    async acceptPrivacy(kind) { await rpc('accept_privacy', { p_kind: kind }) },
  }
}
