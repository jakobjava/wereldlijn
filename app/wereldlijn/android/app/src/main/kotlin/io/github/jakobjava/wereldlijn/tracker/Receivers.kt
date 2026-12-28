/* What calls the tracker from outside: the phone's clock, its starting, and
 * the notification's *Stop*. */
package io.github.jakobjava.wereldlijn.tracker

import android.Manifest
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager

class WakeReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action == TrackerService.STOP) {
            TrackerService.stop(context)
            return
        }
        // The phone stays awake until it is finished.
        val pending = goAsync()
        TrackerService.tick(pending::finish)
    }
}

class StartReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        // From here Android lets it start only if it may always know the place.
        val always = context.checkSelfPermission(Manifest.permission.ACCESS_BACKGROUND_LOCATION)
        if (TrackerService.recording(context) && always == PackageManager.PERMISSION_GRANTED) {
            TrackerService.start(context)
        }
    }
}
