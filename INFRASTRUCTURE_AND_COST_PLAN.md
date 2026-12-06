# Infrastructure and cost plan

Approach: free first. Nothing paid is switched on. Figures were checked on 5 December 2026 from the providers' pricing pages. Re-check them before relying on them: providers change limits.

| Service | Purpose | Free tier (checked Dec 2026) | Limits that matter for VRN | Cost now | Future cost |
|---|---|---|---|---|---|
| Supabase Free | Database, Auth, Storage, API | 500 MB database, 1 GB file storage, 5 GB egress, 50,000 monthly active users, unlimited API requests, 2 active projects | **Projects pause after 1 week of inactivity.** **No automatic backups.** Built-in email is for testing only. | ₹0 | Pro from $25/month: 8 GB DB, 100 GB storage, 250 GB egress, daily backups (7 days). Recommended before company-wide launch. |
| Supabase Auth email | Registration codes, password reset | Built-in sender is rate-limited to a few emails per hour, and only to project team addresses | Not usable for real employees | ₹0 | Use custom SMTP (Brevo, Resend, Zoho, or company Google Workspace SMTP). Several have free tiers; confirm the daily limit when signing up. Supabase then defaults to 30 emails/hour, which can be raised in Auth → Rate Limits. |
| Cloudflare Pages | Host the web app | Unlimited bandwidth and static requests, 500 builds/month, 1 build at a time | 25 MiB max file size | ₹0 | Pro $25/month, only if builds exceed 500/month (unlikely) |
| GitHub (private repo) | Code, APK build, tests, backups | 2,000 Actions minutes/month, 500 MB artifact storage | APK build ≈ 6–10 min; artifacts kept 14 days (APK) / 30 days (backups) to stay under 500 MB | ₹0 | GitHub Pro/Team only if minutes run out |
| pg_cron (inside Supabase) | Daily reminders and clean-up | Included | — | ₹0 | — |
| Video hosting | Training videos | YouTube unlisted embeds: ₹0 | Cannot prove a person watched; anyone with the link can view | ₹0 | Private hosting (Supabase Storage on Pro, or Cloudflare Stream) if content is confidential. Decide after content is final. |
| AI voice roleplay | Spoken practice | Simulated (scripted) practice built in | Real AI voice needs a paid speech + LLM provider | ₹0 (disabled: `roleplay_ai_enabled=false`) | Pay-per-use. Get a quote and approval first. |
| Push notifications | Phone alerts | In-app notifications work now | Firebase Cloud Messaging is free but needs setup and approval | ₹0 (disabled) | ₹0 (FCM) + setup effort |
| SMS | — | Not used (brief: no SMS OTP) | — | ₹0 | — |

## Keeping the free project alive
A free project nobody uses for 7 days stops serving requests until someone restores it. The daily pg_cron job and the daily backup workflow both touch the database. Daily employee use keeps it active anyway. **Before launch to all salesmen, move to Supabase Pro.** That gives no pausing, daily backups and room to grow, for about $25/month plus usage.

## Estimated sizes for about 200 salesmen
- **Database:** profiles, attempts and audit logs come to well under 200 MB in year one. The audit log grows fastest; archive entries older than 12 months if needed.
- **Storage:** assignment photos and audio at about 0.5 MB each, 10 per salesman per month, comes to about 1 GB per month. **This exceeds the free 1 GB within the first month or two** → Pro, or keep only compressed photos and short audio.
- **Egress:** without self-hosted video, mostly small API calls. Fine on the free tier for a pilot.

## Migration strategy
Everything is standard PostgreSQL plus a React static site. `pg_dump` (already automated) moves the data to any Postgres host. The web app builds to static files that run on any host. Only Supabase Auth and Storage are platform-specific. Both have documented export paths.

## Approval needed before any spend
1. Supabase Pro (recommended at launch)
2. A custom SMTP provider (needed before real registrations)
3. Optional: private video hosting, AI voice provider, push notifications
