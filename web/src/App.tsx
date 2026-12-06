import { Navigate, Route, Routes } from 'react-router-dom'
import { useAuth } from './lib/auth'
import Login from './pages/auth/Login'
import Register from './pages/auth/Register'
import Forgot from './pages/auth/Forgot'
import SetPassword from './pages/auth/SetPassword'
import Gate from './pages/auth/Gate'
import SalesShell from './components/SalesShell'
import Home from './pages/sales/Home'
import Training from './pages/sales/Training'
import SessionPlayer from './pages/sales/SessionPlayer'
import Exam from './pages/sales/Exam'
import Practice from './pages/sales/Practice'
import Assignments from './pages/sales/Assignments'
import Performance from './pages/sales/Performance'
import AdminShell from './components/AdminShell'
import Command from './pages/admin/Command'
import Employees from './pages/admin/Employees'
import Permissions from './pages/admin/Permissions'
import Audit from './pages/admin/Audit'
import Reviews from './pages/manager/Reviews'
import Team from './pages/manager/Team'
import Alerts from './pages/admin/Alerts'
import Announce from './pages/admin/Announce'
import Attempts from './pages/admin/Attempts'
import Notifications from './pages/sales/Notifications'
import PrivacyNotice from './pages/auth/PrivacyNotice'
import { useEffect, useState } from 'react'
import { api } from './lib/api'

export default function App() {
  const { me, loading } = useAuth()
  const [privacy, setPrivacy] = useState<boolean | null>(null)
  useEffect(() => { if (me?.status === 'ACTIVE') api.privacyStatus().then(p => setPrivacy(p.monitoring), () => setPrivacy(true)) }, [me?.id, me?.status])
  if (loading) return <div className="auth" aria-busy="true" />
  if (!me) return (
    <Routes>
      <Route path="/register" element={<Register />} />
      <Route path="/forgot" element={<Forgot />} />
      <Route path="/set-password" element={<SetPassword />} />
      <Route path="*" element={<Login />} />
    </Routes>
  )
  // Not active → only the status screen (or password setup right after email verification)
  if (me.status !== 'ACTIVE') return (
    <Routes>
      <Route path="/set-password" element={<SetPassword />} />
      <Route path="*" element={<Gate />} />
    </Routes>
  )
  if (privacy === null) return <div className="auth" aria-busy="true" />
  if (!privacy) return <PrivacyNotice onDone={() => setPrivacy(true)} />
  const staff = me.role_key !== 'salesman'
  return (
    <Routes>
      <Route element={<SalesShell />}>
        <Route path="/" element={staff ? <Navigate to="/admin" replace /> : <Home />} />
        <Route path="/training" element={<Training />} />
        <Route path="/practice" element={<Practice />} />
        <Route path="/assignments" element={<Assignments />} />
        <Route path="/performance" element={<Performance />} />
        <Route path="/notifications" element={<Notifications />} />
      </Route>
      <Route path="/session/:id" element={<SessionPlayer />} />
      <Route path="/exam/:id" element={<Exam />} />
      <Route path="/admin" element={<AdminShell />}>
        <Route index element={<Command />} />
        <Route path="employees" element={<Employees />} />
        <Route path="permissions" element={<Permissions />} />
        <Route path="reviews" element={<Reviews />} />
        <Route path="team" element={<Team />} />
        <Route path="alerts" element={<Alerts />} />
        <Route path="announce" element={<Announce />} />
        <Route path="attempts" element={<Attempts />} />
        <Route path="notifications" element={<Notifications />} />
        <Route path="audit" element={<Audit />} />
      </Route>
      <Route path="*" element={<Navigate to="/" replace />} />
    </Routes>
  )
}
