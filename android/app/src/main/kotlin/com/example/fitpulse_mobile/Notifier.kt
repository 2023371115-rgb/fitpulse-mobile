package com.example.fitpulse_mobile

import android.Manifest
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build

/**
 * Notificaciones del sistema (barra de Android) para los avisos de FitPulse:
 * meta cumplida, ritmo cardíaco alto y batería baja.
 * Flutter las pide por el canal "fitpulse/notify" (ver MainActivity).
 */
object Notifier {
    // Canal con importancia alta: Android muestra el aviso flotante (heads-up)
    // además de dejarlo en la barra. La importancia de un canal no se puede
    // cambiar después de crearlo, por eso este canal tiene un id nuevo.
    private const val CHANNEL_ID = "fitpulse_avisos"
    private const val OLD_CHANNEL_ID = "fitpulse_alertas"

    fun show(context: Context, id: Int, title: String, body: String): Boolean {
        if (Build.VERSION.SDK_INT >= 33 &&
            context.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED
        ) {
            return false
        }
        val manager = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        if (Build.VERSION.SDK_INT >= 26) {
            manager.deleteNotificationChannel(OLD_CHANNEL_ID)
            manager.createNotificationChannel(
                NotificationChannel(CHANNEL_ID, "Avisos de FitPulse", NotificationManager.IMPORTANCE_HIGH).apply {
                    description = "Metas cumplidas, ritmo cardíaco alto y batería baja"
                    enableVibration(true)
                }
            )
        }

        // Tocar la notificación abre la app.
        val intent = Intent(context, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
        }
        val pending = PendingIntent.getActivity(
            context, id, intent, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )

        val builder = if (Build.VERSION.SDK_INT >= 26) {
            Notification.Builder(context, CHANNEL_ID)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(context)
                .setPriority(Notification.PRIORITY_HIGH)
                .setDefaults(Notification.DEFAULT_ALL)
        }
        val notification = builder
            .setSmallIcon(context.applicationInfo.icon)
            .setContentTitle(title)
            .setContentText(body)
            .setStyle(Notification.BigTextStyle().bigText(body))
            .setAutoCancel(true)
            .setCategory(Notification.CATEGORY_STATUS)
            .setContentIntent(pending)
            .build()
        manager.notify(id, notification)
        return true
    }
}
