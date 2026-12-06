import { NavLink, Outlet } from 'react-router-dom'
import { Bell, RotateCcw, ClipboardCheck, Gauge, KeyRound, LogOut, Megaphone, ScrollText, ShieldAlert, Smartphone, UsersRound, Users } from 'lucide-react'
import { api } from '../lib/api'
import { useAuth } from '../lib/auth'
import DemoBanner from './DemoBanner'

export const ADMIN_MENU = [
  { to: '/admin', label: 'Command centre', icon: Gauge, perm: 'dashboard.view', end: true },
  { to: '/admin/employees', label: 'Employees', icon: Users, perm: 'employees.view' },
  { to: '/admin/team', label: 'My team', icon: UsersRound, perm: 'employee_performance.view' },
  { to: '/admin/reviews', label: 'Reviews', icon: ClipboardCheck, perm: 'manager_review.view' },
  { to: '/admin/attempts', label: '4th attempts', icon: RotateCcw, perm: 'extra_attempts.view' },
  { to: '/admin/alerts', label: 'Security alerts', icon: ShieldAlert, perm: 'security_alerts.view' },
  { to: '/admin/announce', label: 'Announcements', icon: Megaphone, perm: 'notifications.create' },
  { to: '/admin/permissions', label: 'Roles & permissions', icon: KeyRound, perm: 'permissions.view' },
  { to: '/admin/audit', label: 'Activity log', icon: ScrollText, perm: 'audit_logs.view' },
]

export default function AdminShell() {
  const { me, can } = useAuth()
  return (
    <>
      <DemoBanner />
      <div className="admin">
        <nav className="side" aria-label="Admin">
          <div className="wordmark"><i aria-hidden />VRN Sales Mastery</div>
          {/* Menu shows only what the user may open; the database enforces it regardless. */}
          {ADMIN_MENU.filter(m => can(m.perm)).map(m => (
            <NavLink key={m.to} to={m.to} end={m.end}><m.icon size={18} />{m.label}</NavLink>))}
          <NavLink to="/admin/notifications"><Bell size={18} />Notifications</NavLink>
          <NavLink to="/"><Smartphone size={18} />Salesman app</NavLink>
          <div className="spacer" />
          <button className="navbtn" onClick={() => api.logout()}><LogOut size={18} />Log out</button>
          <div className="who"><b style={{ color: '#fff' }}>{me?.full_name}</b><br />{me?.role_key.replace('_', ' ')}</div>
        </nav>
        <main className="main"><Outlet /></main>
      </div>
    </>
  )
}
