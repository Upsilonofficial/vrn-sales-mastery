import React from 'react'
import ReactDOM from 'react-dom/client'
import { HashRouter, MemoryRouter } from 'react-router-dom'
import './styles.css'
import { I18nProvider } from './lib/i18n'
import { AuthProvider } from './lib/auth'
import App from './App'

// Hosted preview pages may not allow #/path URLs, so the preview build keeps routes in memory.
const Router = import.meta.env.VITE_ROUTER === 'memory' ? MemoryRouter : HashRouter

ReactDOM.createRoot(document.getElementById('root')!).render(
  <React.StrictMode>
    <Router>
      <I18nProvider>
        <AuthProvider>
          <App />
        </AuthProvider>
      </I18nProvider>
    </Router>
  </React.StrictMode>,
)
