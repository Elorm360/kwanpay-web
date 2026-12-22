package app.kwanpay

import android.app.NotificationChannel
import android.app.NotificationManager
import android.os.Build
import android.os.Bundle
import io.flutter.embedding.android.FlutterFragmentActivity

// FlutterFragmentActivity: fingerprint and face unlock (local_auth) need it.
class MainActivity : FlutterFragmentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        // The channel payment notifications arrive on (Android 8 and up).
        // Its name shows in the phone's notification settings for KwanPay.
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val channel = NotificationChannel("payments", "Payments", NotificationManager.IMPORTANCE_HIGH)
            channel.description = "When you pay or get paid"
            getSystemService(NotificationManager::class.java).createNotificationChannel(channel)
        }
    }
}
