package com.zed.delivery

import android.os.Bundle
import com.onesignal.OneSignal
import io.flutter.embedding.android.FlutterActivity

class MainActivity : FlutterActivity() {

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)

        // ✅ تهيئة OneSignal
        OneSignal.initWithContext(this)
    }
}
