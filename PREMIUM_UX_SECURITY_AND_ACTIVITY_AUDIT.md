# Premium UX, security and activity audit

## Design system
- **Palette:**
  - Ink `#14213D` (car-dashboard navy)
  - Porcelain `#F5F6F8`
  - Brass `#A8834E` (perfume-cap metal, used for the one accent)
  - Evair teal `#2F6F73` (success and progress)
  - Signal `#B9412E` (alerts only)
  - No gradients.
- **Type:** one family across three scripts: Mukta (Latin and Devanagari) plus Mukta Vaani (Gujarati). Fonts are bundled, so the APK works offline. Scale: 30/21/17/14 px.
- **Signature element:** the training journey drawn as a salesman's **route** of shop stops. Numbered pins are justified because sessions really unlock in order.
- **Mobile-first, one-handed:** 48 px tap targets, a bottom navigation with the five tabs from the brief, and the main action at thumb height in the hero card.
- **Languages:** Hindi (default), Gujarati and English for all interface text. Training content will be written in simple Hindi/Hinglish once the sources are available.

## Screen inventory (all screenshot-checked, 0 console errors)
- **Salesman:**
  - Login, register, email code, set password, waiting for approval, privacy notice
  - Home (welcome, next action, deadline countdown, plan, manager feedback, route)
  - My Training, Session player (resume, segment bar, watermark), Exam (10 questions, review after submit)
  - Practice (revision, flashcards, 10 roleplay personas clearly marked "Simulated")
  - Assignments, Performance (statuses, separate skill sources, badges, leaderboard, exam history), Notifications
- **Manager:** My team (progress, statuses, evaluate, Market Ready approval, badges), Reviews.
- **Admin:** Command centre (15 metrics with drill-down, recent activity), 4th-attempt approvals, Employees (filters, approve/reject/correction/suspend, CSV), Roles & permissions (three-column with live preview), Security alerts (notes, investigate, resolve, escalate), Announcements, Activity log.

## Accessibility
Visible focus ring (brass), labelled controls, `aria-pressed` on toggles, `aria-current` on the current route stop, motion disabled under `prefers-reduced-motion`, text contrast ≥ 4.5:1 on body text.

## Activity monitoring: what is recorded
Registration, email verification, approval/status changes, login/logout, failed logins, video started/paused/resumed/completed, exam started/passed/failed, session unlocked, lockout, extra-attempt requests and decisions, assignment submitted/reviewed, uploads, revision completed, roleplay completed, password changed, permission/role/scope changes, settings changes, alerts and actions on them, announcements, privacy consent.
Each record holds the actor, employee, event, module, status (ok, blocked, failed), risk, details, device and app version (sent as headers by the app), and time.

## What is NOT recorded (by design)
Nothing outside the VRN app: no WhatsApp, calls, SMS, contacts, photos, browsing, other apps, background microphone or camera, or location.

## Known UX gaps
- The content editor (sessions, chapters, questions) is not built. Content is loaded by SQL until the editor exists.
- Bulk import and bulk assignment screens are not built (the database functions exist).
- The assignment photo/audio buttons are visible but disabled until Storage upload is wired up.
