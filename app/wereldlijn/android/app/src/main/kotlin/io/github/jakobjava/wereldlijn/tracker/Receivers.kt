/* What calls the tracker from outside: the phone's clock, its starting, and
 * what looks after it. */
package io.github.jakobjava.wereldlijn.tracker

import android.Manifest
import android.app.job.JobInfo
import android.app.job.JobParameters
import android.app.job.JobScheduler
import android.app.job.JobService
import android.content.BroadcastReceiver
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager

class WakeReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        TrackerService.ensure(context)
        // The phone stays awake until it is finished.
        val pending = goAsync()
        TrackerService.tick(pending::finish)
    }
}

class StartReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        // From here Android lets it start only if it may always know the place.
        val always = context.checkSelfPermission(Manifest.permission.ACCESS_BACKGROUND_LOCATION)
        if (always == PackageManager.PERMISSION_GRANTED) TrackerService.ensure(context)
    }
}

/**
 * Looks every quarter of an hour whether the tracker still runs, and begins it again
 * if not: the phone's list of active apps can end it, and Android itself when it is
 * short of memory. It never wakes the phone, but comes along when that is awake.
 */
class Watchman : JobService() {
    override fun onStartJob(params: JobParameters): Boolean {
        TrackerService.ensure(this)
        return false
    }

    override fun onStopJob(params: JobParameters) = false

    companion object {
        private const val JOB = 1

        fun post(context: Context) {
            val jobs = context.getSystemService(JobScheduler::class.java)
            // Set anew each time, it would never come round.
            if (jobs.getPendingJob(JOB) != null) return
            jobs.schedule(
                JobInfo.Builder(JOB, ComponentName(context, Watchman::class.java))
                    .setPeriodic(15 * 60_000L)
                    .setPersisted(true)
                    .build(),
            )
        }

        fun dismiss(context: Context) =
            context.getSystemService(JobScheduler::class.java).cancel(JOB)
    }
}
