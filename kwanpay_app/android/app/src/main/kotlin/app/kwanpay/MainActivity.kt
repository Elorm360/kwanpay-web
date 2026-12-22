package app.kwanpay

import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Intent
import android.os.Build
import android.os.Bundle
import androidx.core.app.NotificationCompat
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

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

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "app.kwanpay/notifications")
            .setMethodCallHandler { call, result ->
                if (call.method == "show") {
                    showNotification(call)
                    result.success(null)
                } else {
                    result.notImplemented()
                }
            }
    }

    // Firebase shows notifications only while the app is in the background.
    // This shows the same one while it is open.
    private fun showNotification(call: MethodCall) {
        val messageId = call.argument<String>("messageId")
        val tag = call.argument<String>("tag") ?: messageId
        // The extra lets firebase_messaging treat a tap as a tap on its own
        // notification, so the app opens the list.
        val open = Intent(this, MainActivity::class.java)
            .setFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP)
            .putExtra("google.message_id", messageId)
        val onTap = PendingIntent.getActivity(
            this, tag.hashCode(), open,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        val notification = NotificationCompat.Builder(this, "payments")
            .setSmallIcon(R.drawable.ic_notification)
            .setColor(getColor(R.color.splash_background))
            .setContentTitle(call.argument<String>("title"))
            .setContentText(call.argument<String>("body"))
            .setPriority(NotificationCompat.PRIORITY_HIGH)
            .setVisibility(NotificationCompat.VISIBILITY_PRIVATE)
            .setContentIntent(onTap)
            .setAutoCancel(true)
            .build()
        getSystemService(NotificationManager::class.java).notify(tag, 0, notification)
    }
}
