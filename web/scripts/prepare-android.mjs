// Regenerates nothing by hand: run after `npx cap add android` to apply VRN's Android hardening.
// - FLAG_SECURE MainActivity, minSdk 26 (Android 8.0), release signing from env, no cloud backup of app data.
import { readFileSync, writeFileSync, copyFileSync } from 'node:fs'
const A = 'android'
const edit = (p, fn) => { const s = readFileSync(p, 'utf8'); const t = fn(s); if (t === s) console.warn('unchanged:', p); writeFileSync(p, t) }
copyFileSync('android-overrides/MainActivity.java', `${A}/app/src/main/java/com/vrnlifestyle/salesmastery/MainActivity.java`)
edit(`${A}/variables.gradle`, s => s.replace(/minSdkVersion = \d+/, 'minSdkVersion = 26'))
edit(`${A}/app/src/main/AndroidManifest.xml`, s => s.replace('android:allowBackup="true"', 'android:allowBackup="false"'))
edit(`${A}/app/build.gradle`, s => s.includes('VRN_KEYSTORE_PATH') ? s : s.replace(/buildTypes \{\s*release \{/, `signingConfigs {
        release {
            if (System.getenv("VRN_KEYSTORE_PATH")) {
                storeFile file(System.getenv("VRN_KEYSTORE_PATH"))
                storePassword System.getenv("VRN_KEYSTORE_PASSWORD")
                keyAlias System.getenv("VRN_KEY_ALIAS")
                keyPassword System.getenv("VRN_KEY_PASSWORD")
            }
        }
    }
    buildTypes {
        release {
            if (System.getenv("VRN_KEYSTORE_PATH")) { signingConfig signingConfigs.release }`))
console.log('Android hardening applied')
