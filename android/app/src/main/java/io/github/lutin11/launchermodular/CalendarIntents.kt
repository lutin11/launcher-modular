package io.github.lutin11.launchermodular

import android.app.Activity
import android.content.ContentUris
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.provider.CalendarContract
import android.widget.Toast

/**
 * Opens the calendar application on the selected event. Calendar providers
 * expose the event identifier in the Instances projection; when it is not
 * usable, fall back to the calendar view of the event start time.
 */
fun openCalendarEvent(context: Context, eventId: Long, begin: Long) {
    if (eventId > 0L) {
        val uri = ContentUris.withAppendedId(CalendarContract.Events.CONTENT_URI, eventId)
        if (context.launchCalendarIntent(Intent(Intent.ACTION_VIEW).setData(uri)))
            return
    }

    val time = if (begin > 0L) begin else System.currentTimeMillis()
    val timeUri: Uri = CalendarContract.CONTENT_URI.buildUpon()
        .appendPath("time")
        .appendPath(time.toString())
        .build()
    if (context.launchCalendarIntent(Intent(Intent.ACTION_VIEW).setData(timeUri)))
        return
    if (context.launchCalendarIntent(Intent(Intent.ACTION_VIEW).setData(CalendarContract.CONTENT_URI)))
        return

    Toast.makeText(context, context.getString(R.string.calendar_open_failed), Toast.LENGTH_SHORT).show()
}

private fun Context.launchCalendarIntent(intent: Intent): Boolean = try {
    if (this !is Activity)
        intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
    startActivity(intent)
    true
} catch (error: Exception) {
    false
}
