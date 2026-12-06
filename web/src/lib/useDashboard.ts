import { useCallback, useEffect, useState } from 'react'
import { api } from './api'
import type { Dashboard } from './types'
export function useDashboard() {
  const [d, setD] = useState<Dashboard | null>(null), [err, setErr] = useState('')
  const load = useCallback(() => { api.dashboard().then(setD, e => setErr(e.message)) }, [])
  useEffect(load, [load])
  return { d, err, reload: load }
}
export const daysLeft = (iso: string | null) => iso ? Math.max(0, Math.ceil((new Date(iso).getTime() - Date.now()) / 86400000)) : null
export const fmtTime = (s: number) => `${Math.floor(s / 60)}:${String(Math.floor(s % 60)).padStart(2, '0')}`
