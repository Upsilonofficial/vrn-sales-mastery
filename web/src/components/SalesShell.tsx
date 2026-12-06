import { useEffect, useState } from 'react'
import { NavLink, Outlet, useLocation, useNavigate } from 'react-router-dom'
import { Bell, BookOpen, ClipboardCheck, Home, LayoutDashboard, LogOut, Repeat, TrendingUp } from 'lucide-react'
import { api } from '../lib/api'
import { useAuth } from '../lib/auth'
import { useI18n } from '../lib/i18n'
import DemoBanner from './DemoBanner'
import LangSwitch from './LangSwitch'

export default function SalesShell() {
  const { t } = useI18n(); const { me } = useAuth(); const nav = useNavigate()
  const loc = useLocation(); const [unread, setUnread] = useState(0)
  useEffect(() => { api.notifications().then(n => setUnread(n.filter(x => !x.read_at).length), () => {}) }, [loc.pathname])
  const initials = (me?.full_name ?? '?').split(' ').map(s => s[0]).slice(0, 2).join('')
  const items = [
    ['/', t('home'), Home], ['/training', t('training'), BookOpen], ['/practice', t('practice'), Repeat],
    ['/assignments', t('assignments'), ClipboardCheck], ['/performance', t('performance'), TrendingUp],
  ] as const
  return (
    <>
      <DemoBanner />
      <div className="app">
        <header className="topbar">
          <div className="avatar" aria-hidden>{initials}</div>
          <div style={{ flex: 1, minWidth: 0, whiteSpace: 'nowrap', overflow: 'hidden', textOverflow: 'ellipsis' }}><b>{me?.full_name.split(' ')[0]}</b><div className="small muted">{me?.city}</div></div>
          <LangSwitch light />
          {me?.role_key !== 'salesman' && <button className="iconbtn" aria-label="Admin panel" onClick={() => nav('/admin')}><LayoutDashboard size={20} /></button>}
          <button className="iconbtn" aria-label={`Notifications, ${unread} unread`} onClick={() => nav('/notifications')}><Bell size={20} />{unread > 0 && <span className="dot" />}</button>
          <button className="iconbtn" aria-label={t('logout')} onClick={() => api.logout()}><LogOut size={20} /></button>
        </header>
        <Outlet />
      </div>
      <nav className="bottomnav" aria-label="Main">
        <ul>{items.map(([to, label, Icon]) => (
          <li key={to}><NavLink to={to} end={to === '/'}><Icon size={22} strokeWidth={2} />{label}</NavLink></li>
        ))}</ul>
      </nav>
    </>
  )
}
