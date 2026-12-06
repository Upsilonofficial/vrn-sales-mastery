import { useI18n } from '../lib/i18n'
import type { Lang } from '../lib/types'
const L: [Lang, string][] = [['hi', 'हिं'], ['gu', 'ગુ'], ['en', 'EN']]
export default function LangSwitch({ light }: { light?: boolean }) {
  const { lang, setLang } = useI18n()
  return (
    <div className={'lang-switch' + (light ? ' on-light' : '')} role="group" aria-label="Language">
      {L.map(([k, label]) => <button key={k} aria-pressed={lang === k} onClick={() => setLang(k)}>{label}</button>)}
    </div>
  )
}
