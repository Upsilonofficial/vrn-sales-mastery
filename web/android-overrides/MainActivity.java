package com.vrnlifestyle.salesmastery;

import android.os.Bundle;
import android.view.WindowManager;
import com.getcapacitor.BridgeActivity;

/**
 * FLAG_SECURE on the whole app window: Android blocks standard screenshots and screen recording,
 * and hides the app's content in the recent-apps switcher. This covers every confidential screen
 * (videos, exams, login, reports, dashboards) because the whole app is one window.
 *
 * Limits (documented, not hidden): an external camera, rooted devices and modified Android builds
 * can bypass this. The app adds a per-user watermark on videos and exams as a deterrent.
 */
public class MainActivity extends BridgeActivity {
    @Override
    public void onCreate(Bundle savedInstanceState) {
        getWindow().setFlags(WindowManager.LayoutParams.FLAG_SECURE, WindowManager.LayoutParams.FLAG_SECURE);
        super.onCreate(savedInstanceState);
    }
}
