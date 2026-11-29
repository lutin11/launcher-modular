package io.github.lutin11.launchermodular

import android.app.Activity
import android.content.Context
import android.content.Intent
import android.provider.AlarmClock
import android.widget.Toast
import java.util.Calendar

/**
 * Opens the alarm list of the system clock application. This is the same
 * destination as the bell of the Clock page, so the Home widget stays
 * consistent even when the Clock page is not part of the launcher.
 */
fun openAlarmSettings(context: Context) {
    if (context.launchAlarmIntent(Intent(AlarmClock.ACTION_SHOW_ALARMS)))
        return
    if (context.launchAlarmIntent(
            Intent(AlarmClock.ACTION_SET_ALARM)
                .putExtra(AlarmClock.EXTRA_SKIP_UI, false)
        )
    )
        return
    Toast.makeText(context, context.getString(R.string.no_alarm_app), Toast.LENGTH_SHORT).show()
}

/** Opens the system alarm editor with a default time one hour from now. */
fun createAlarm(context: Context) {
    val calendar = Calendar.getInstance().apply {
        add(Calendar.HOUR_OF_DAY, 1)
    }
    val intent = Intent(AlarmClock.ACTION_SET_ALARM)
        .putExtra(AlarmClock.EXTRA_HOUR, calendar.get(Calendar.HOUR_OF_DAY))
        .putExtra(AlarmClock.EXTRA_MINUTES, calendar.get(Calendar.MINUTE))
        .putExtra(AlarmClock.EXTRA_SKIP_UI, false)
    if (!context.launchAlarmIntent(intent))
        Toast.makeText(context, context.getString(R.string.no_alarm_app), Toast.LENGTH_SHORT).show()
}

private fun Context.launchAlarmIntent(intent: Intent): Boolean = try {
    if (this !is Activity)
        intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
    startActivity(intent)
    true
} catch (error: Exception) {
    false
}
