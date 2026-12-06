# Android APK guide

**App ID** `com.vrnlifestyle.salesmastery`. Minimum Android **8.0 (API 26)**, target API 35. Built with Capacitor 7 from the same code as the web app.

## 1. How the APK is built
This build environment cannot download the Android SDK, so the APK builds on GitHub's servers:

1. Push the code to a private GitHub repository.
2. Add these repository secrets: `VITE_SUPABASE_URL`, `VITE_SUPABASE_ANON_KEY`.
3. Go to Actions → **Android APK** → Run workflow.
4. Download the artifact `vrn-sales-mastery-apk`. It contains:
   - `debug/app-debug.apk`: for internal testing.
   - `release/app-release.apk`: only when the signing secrets exist.

Local alternative: `cd web && npm ci && npm run cap:sync`, then open `web/android` in Android Studio → Build → Build APK(s).

## 2. Installing on a phone (sideload)
1. Send the APK to the phone (Google Drive or WhatsApp to yourself, or USB).
2. Tap it. Android asks to allow "Install unknown apps" for that source (Drive, Files or WhatsApp). Allow it once.
3. Install, open, and log in with your email and password.
4. To update, install a newer APK signed with the **same key** over the old one. Progress is kept, because it lives on the server.

## 3. Release signing (one-time)
On any computer with Java installed:
```
keytool -genkeypair -v -keystore vrn-release.jks -alias vrn -keyalg RSA -keysize 4096 -validity 10000
base64 -w0 vrn-release.jks > vrn-release.jks.b64      # on macOS: base64 -i vrn-release.jks
```
Add these GitHub secrets: `ANDROID_KEYSTORE_BASE64` (the .b64 content), `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS` (= `vrn`), `ANDROID_KEY_PASSWORD`.
The workflow signs the release APK and prints the certificate fingerprint.

## 4. Signing-key backup (critical)
If the key is lost, **no update can ever be installed over the existing app**. Every employee would have to uninstall and reinstall.
- Keep `vrn-release.jks` and its passwords in **two** separate safe places. For example, an encrypted USB drive in the office safe plus a company password manager.
- Never commit the keystore to Git, and never send it on WhatsApp or by email.
- Write down the SHA-256 fingerprint printed by the build, so you can verify the key later.

## 5. Screen protection
`FLAG_SECURE` is set on the whole app window (`MainActivity.java`). On standard Android it blocks screenshots and screen recording, and blanks the app in the recent-apps switcher. Videos and exams also carry a faint per-user watermark (name, email, date).
**Not 100%:** a second phone's camera, rooted phones and modified Android builds can bypass it. The watermark and audit log are there to deter and trace leaks.

## 6. Release notes: v0.1.0 (first build)
- Registration with email code, approval gate, login, password reset
- Salesman app: route map, video with resume and server-validated completion, 10-question exam, practice, assignments, performance with separate skill sources, badges, leaderboard, notifications
- Manager and Admin screens in the same app (permission-based)
- Privacy notice and consent, watermark, FLAG_SECURE, Android 8.0+

## 7. Device testing: plan (NOT yet performed)
No real-device testing has been done yet. The APK has not been built, because the GitHub repository isn't connected. Test on at least these:

| Tier | Example | Android | Check |
|---|---|---|---|
| Budget, 2–3 GB RAM | Redmi A-series / Samsung Galaxy A0x | 10–12 | cold start under 5 s on 4G, video on 3G, exam submit with flaky network |
| Mid-range | Samsung A3x/A5x, Redmi Note | 13–14 | screenshot blocked on exam, recording shows black |
| Premium | Pixel / Galaxy S | 15+ | all flows, dark-light contrast, large font setting |
| Oldest supported | any | 8.0 | installs, logs in, video plays |

For each phone, record the model, Android version, pass/fail per row and any crash. Put the results in TESTING_REPORT.md.
