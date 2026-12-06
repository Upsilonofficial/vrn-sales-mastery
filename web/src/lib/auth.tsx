import { createContext, useCallback, useContext, useEffect, useState, type ReactNode } from 'react'
import { api } from './api'
import type { Me } from './types'

type AuthCtx = { me: Me | null; perms: Set<string>; loading: boolean; refresh: () => Promise<void>; can: (p: string) => boolean }
const Ctx = createContext<AuthCtx>(null!)

export function AuthProvider({ children }: { children: ReactNode }) {
  const [me, setMe] = useState<Me | null>(null)
  const [perms, setPerms] = useState<Set<string>>(new Set())
  const [loading, setLoading] = useState(true)
  const refresh = useCallback(async () => {
    const m = await api.me().catch(() => null)
    setMe(m)
    setPerms(m?.status === 'ACTIVE' ? await api.myPermissions().catch(() => new Set<string>()) : new Set())
    setLoading(false)
  }, [])
  useEffect(() => { refresh(); return api.onAuthChange(() => { refresh() }) }, [refresh])
  // UI hint only — every action is re-checked by the database.
  const can = (p: string) => me?.role_key === 'super_admin' || perms.has(p)
  return <Ctx.Provider value={{ me, perms, loading, refresh, can }}>{children}</Ctx.Provider>
}
export const useAuth = () => useContext(Ctx)
