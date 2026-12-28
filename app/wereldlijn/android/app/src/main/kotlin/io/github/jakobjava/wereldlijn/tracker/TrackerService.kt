/*
 * What keeps the tracker going while nobody looks: it hands what the phone's
 * sensors say to [Tracker], writes down what that gives, and listens to what it
 * wants to hear next. It decides nothing itself (ADR 3).
 *
 * Everything happens on one thread, which owns all of it.
 */
package io.github.jakobjava.wereldlijn.tracker

import android.Manifest
import android.app.AlarmManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.PackageManager
import android.content.pm.ServiceInfo
import android.hardware.Sensor
import android.hardware.SensorEvent
import android.hardware.SensorEventListener
import android.hardware.SensorManager
import android.hardware.TriggerEvent
import android.hardware.TriggerEventListener
import android.location.Location
import android.location.LocationListener
import android.location.LocationManager
import android.location.LocationRequest
import android.location.altitude.AltitudeConverter
import android.net.ConnectivityManager
import android.net.Network
import android.net.NetworkCapabilities
import android.net.NetworkRequest
import android.net.wifi.WifiInfo
import android.os.BatteryManager
import android.os.Build
import android.os.Handler
import android.os.HandlerThread
import android.os.IBinder
import android.os.PowerManager
import android.os.SystemClock
import android.util.Log
import io.github.jakobjava.wereldlijn.MainActivity
import io.github.jakobjava.wereldlijn.R
import java.io.IOException

class TrackerService : Service() {
    private val thread = HandlerThread("tracker")
    private lateinit var handler: Handler
    private lateinit var tracker: Tracker
    private lateinit var diary: Diary
    private lateinit var locations: LocationManager
    private lateinit var sensors: SensorManager
    private lateinit var alarms: AlarmManager
    private var listening = Wants(null, 0, StepWatch.NONE, false, null)
    private var shown: State? = null
    private var savedAt = 0L
    private var learnt = 0
    private var stopped = false

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onCreate() {
        super.onCreate()
        thread.start()
        handler = Handler(thread.looper)
        locations = getSystemService(LocationManager::class.java)
        sensors = getSystemService(SensorManager::class.java)
        alarms = getSystemService(AlarmManager::class.java)
        if (!mayLocate(this)) {
            stopSelf()
            return
        }
        try {
            startForeground(
                NOTIFICATION, notification(State.SEEKING),
                ServiceInfo.FOREGROUND_SERVICE_TYPE_LOCATION,
            )
        } catch (error: RuntimeException) {
            // Not from out of sight without being allowed the place always; it
            // begins again when the app is opened.
            Log.w("wereldlijn", "The tracker may not begin now", error)
            stopSelf()
            return
        }
        running = this
        handler.post(::begin)
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int = START_STICKY

    override fun onDestroy() {
        if (running === this) running = null
        handler.post {
            stopped = true
            listen(Wants(null, 0, StepWatch.NONE, false, null))
            locations.removeUpdates(overheard)
            try {
                getSystemService(ConnectivityManager::class.java).unregisterNetworkCallback(wifi)
            } catch (_: IllegalArgumentException) {
                // It was never listened to: the service ended as it began.
            }
            if (::diary.isInitialized) diary.save()
            thread.quitSafely()
        }
        super.onDestroy()
    }

    // ── On the tracker's own thread ───────────────────────────────────────

    private fun begin() {
        diary = Diary(this)
        tracker = Tracker(KnownWifi(rememberedWifi()))
        learnt = tracker.known.all.size
        tracker.batches = settings(this).getBoolean("batches", true)
        tracker.ahead = System.currentTimeMillis() - now()
        // Cut short by the system, not by the phone being off: a stay goes on.
        val memory = settings(this)
        val boot = android.provider.Settings.Global.getInt(
            contentResolver, android.provider.Settings.Global.BOOT_COUNT, 0,
        )
        if (memory.getInt("boot", -1) == boot) {
            diary.lastRest()?.let { tracker.resume(it, now()) }
        }
        memory.edit().putInt("boot", boot).apply()
        overhear()
        getSystemService(ConnectivityManager::class.java).registerNetworkCallback(
            NetworkRequest.Builder().addTransportType(NetworkCapabilities.TRANSPORT_WIFI).build(),
            wifi, handler,
        )
        hand(Event.Start(now()))
        hand(Event.Watched(now(), watching != null))
    }

    private fun now() = SystemClock.elapsedRealtime()

    /** Whether the phone was still thought to hand over what it saves up. */
    private var batched = true

    private fun hand(event: Event) {
        if (stopped) return
        val records = tracker.on(battery()) + tracker.on(event)
        if (records.isNotEmpty()) {
            try {
                val lines = diary.write(records)
                watching?.invoke(lines)
            } catch (error: IOException) {
                Log.e("wereldlijn", "The journal can't be written", error)
            }
        }
        val changed = tracker.state != shown
        if (changed) {
            shown = tracker.state
            state = tracker.state
            getSystemService(NotificationManager::class.java)
                .notify(NOTIFICATION, notification(tracker.state))
            noteBattery()
            watching?.invoke(listOf("s ${tracker.state.name.lowercase()}"))
        }
        val settled = changed && (tracker.state == State.STILL || tracker.state == State.LOST)
        if (settled || now() - savedAt > SAVE_EVERY) save()
        if (tracker.known.all.size != learnt) rememberWifi()
        if (batched && !tracker.batches) {
            batched = false
            settings(this).edit().putBoolean("batches", false).apply()
        }
        listen(tracker.wants)
    }

    private fun save() {
        savedAt = now()
        noteBattery()
        diary.save()
    }

    /** Listens to what the tracker [wants], where that is something else. */
    private fun listen(wants: Wants) {
        val before = listening
        listening = wants
        if (wants.every != before.every || wants.batch != before.batch) satellites(wants, before)
        if (wants.steps != before.steps) steps(wants.steps)
        if (wants.motion != before.motion || (wants.motion && !motionSet)) motion(wants.motion)
        if (wants.tickAt != before.tickAt) wake(wants.tickAt)
    }

    @Suppress("MissingPermission") // Looked at as the service starts.
    private fun satellites(wants: Wants, before: Wants) {
        val every = wants.every
        try {
            if (every == null) {
                locations.removeUpdates(measured)
                return
            }
            if (Build.VERSION.SDK_INT >= 31) {
                if (before.every != null && before.batch > wants.batch) {
                    locations.requestFlush(LocationManager.GPS_PROVIDER, measured, 0)
                }
                locations.requestLocationUpdates(
                    LocationManager.GPS_PROVIDER,
                    LocationRequest.Builder(every)
                        .setQuality(LocationRequest.QUALITY_HIGH_ACCURACY)
                        .setMinUpdateIntervalMillis(every)
                        .setMaxUpdateDelayMillis(wants.batch)
                        .build(),
                    handler::post, measured,
                )
            } else {
                locations.requestLocationUpdates(
                    LocationManager.GPS_PROVIDER, every, 0f, measured, thread.looper,
                )
            }
        } catch (error: SecurityException) {
            // Taken away meanwhile; the app says so when it is opened.
            Log.w("wereldlijn", "The phone's place may not be asked for", error)
        }
    }

    private val measured = object : LocationListener {
        override fun onLocationChanged(location: Location) = onLocationChanged(listOf(location))

        override fun onLocationChanged(places: List<Location>) =
            hand(Event.Fixes(now(), places.map(::fix)))

        // Called on Android 11, where they have no body of their own.
        override fun onProviderDisabled(provider: String) = Unit
        override fun onProviderEnabled(provider: String) = Unit
    }

    private val overheard = object : LocationListener {
        override fun onLocationChanged(location: Location) {
            // Its own come back to it here as well.
            if (listening.every == null) hand(Event.Overheard(now(), fix(location)))
        }

        override fun onProviderDisabled(provider: String) = Unit
        override fun onProviderEnabled(provider: String) = Unit
    }

    private fun overhear() {
        try {
            locations.requestLocationUpdates(
                LocationManager.PASSIVE_PROVIDER, 5_000, 0f, overheard, thread.looper,
            )
        } catch (error: SecurityException) {
            Log.w("wereldlijn", "The phone's place may not be asked for", error)
        }
    }

    private fun fix(place: Location): Fix = Fix(
        at = place.elapsedRealtimeNanos / 1_000_000,
        time = place.time,
        lat = place.latitude,
        lon = place.longitude,
        near = if (place.hasAccuracy()) place.accuracy else 1_000f,
        height = heightOf(place),
        speed = if (place.hasSpeed()) place.speed else null,
        heading = if (place.hasBearing()) place.bearing else null,
    )

    private val heights: AltitudeConverter? =
        if (Build.VERSION.SDK_INT >= 34) AltitudeConverter() else null

    /**
     * How high above the sea. The satellites give how high above an ellipsoid,
     * some 45 m off here, and only from Android 14 on can that be put right.
     */
    private fun heightOf(place: Location): Double? {
        if (Build.VERSION.SDK_INT < 34 || !place.hasAltitude()) return null
        if (!place.hasMslAltitude()) {
            try {
                heights?.addMslAltitudeToLocation(this, place)
            } catch (_: IOException) {
                return null
            } catch (_: IllegalArgumentException) {
                return null
            }
        }
        return if (place.hasMslAltitude()) place.mslAltitudeMeters else null
    }

    private fun steps(how: StepWatch) {
        sensors.unregisterListener(counted)
        if (how == StepWatch.NONE) return
        val waking = how == StepWatch.WAKING
        val sensor = sensors.getDefaultSensor(Sensor.TYPE_STEP_COUNTER, waking)
            ?: sensors.getDefaultSensor(Sensor.TYPE_STEP_COUNTER)
            ?: return
        sensors.registerListener(
            counted, sensor, SensorManager.SENSOR_DELAY_NORMAL,
            if (waking) 10_000_000 else 60_000_000, handler,
        )
    }

    private val counted = object : SensorEventListener {
        override fun onSensorChanged(event: SensorEvent) =
            hand(Event.Steps(now(), event.values[0].toLong()))

        override fun onAccuracyChanged(sensor: Sensor?, accuracy: Int) = Unit
    }

    private var motionSet = false

    private fun motion(on: Boolean) {
        val sensor = sensors.getDefaultSensor(Sensor.TYPE_SIGNIFICANT_MOTION) ?: return
        if (on) {
            motionSet = sensors.requestTriggerSensor(moved, sensor)
        } else if (motionSet) {
            sensors.cancelTriggerSensor(moved, sensor)
            motionSet = false
        }
    }

    private val moved = object : TriggerEventListener() {
        override fun onTrigger(event: TriggerEvent?) {
            awake()
            handler.post {
                // It goes off once, and has to be set again.
                motionSet = false
                hand(Event.Motion(now()))
            }
        }
    }

    private val wifi =
        if (Build.VERSION.SDK_INT >= 31) {
            object : ConnectivityManager.NetworkCallback(FLAG_INCLUDE_LOCATION_INFO) {
                override fun onCapabilitiesChanged(network: Network, can: NetworkCapabilities) =
                    onWifi(can)

                override fun onLost(network: Network) = hand(Event.Wifi(now(), null))
            }
        } else {
            object : ConnectivityManager.NetworkCallback() {
                override fun onCapabilitiesChanged(network: Network, can: NetworkCapabilities) =
                    onWifi(can)

                override fun onLost(network: Network) = hand(Event.Wifi(now(), null))
            }
        }

    private var point: String? = null

    private fun onWifi(can: NetworkCapabilities) {
        val now = (can.transportInfo as? WifiInfo)?.bssid?.takeIf { it != HIDDEN } ?: return
        // It also comes for every change of the signal.
        if (now == point && listening.motion.not()) return
        point = now
        hand(Event.Wifi(now(), now))
    }

    private val tick = Runnable { hand(Event.Tick(now())) }

    private fun wake(at: Long?) {
        val intent = PendingIntent.getBroadcast(
            this, 0, Intent(this, WakeReceiver::class.java), PendingIntent.FLAG_IMMUTABLE,
        )
        handler.removeCallbacks(tick)
        if (at == null) {
            alarms.cancel(intent)
            return
        }
        // While the phone is awake anyway this one is on time, and costs nothing.
        handler.postDelayed(tick, maxOf(0, at - now()))
        // Exact ones are for apps that needn't save battery, which this one asks
        // to be; else Android wakes it somewhat later.
        if (Build.VERSION.SDK_INT < 31 || alarms.canScheduleExactAlarms()) {
            alarms.setExactAndAllowWhileIdle(AlarmManager.ELAPSED_REALTIME_WAKEUP, at, intent)
        } else {
            alarms.setAndAllowWhileIdle(AlarmManager.ELAPSED_REALTIME_WAKEUP, at, intent)
        }
    }

    /** Keeps the phone awake for the moment it takes to begin. */
    private fun awake() = getSystemService(PowerManager::class.java)
        .newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "wereldlijn:begin")
        .acquire(5_000)

    private fun battery(): Event.Battery {
        val state = registerReceiver(null, IntentFilter(Intent.ACTION_BATTERY_CHANGED))
        val level = state?.getIntExtra(BatteryManager.EXTRA_LEVEL, 100) ?: 100
        val scale = state?.getIntExtra(BatteryManager.EXTRA_SCALE, 100) ?: 100
        val plugged = state?.getIntExtra(BatteryManager.EXTRA_PLUGGED, 0) ?: 0
        return Event.Battery(now(), 100 * level / maxOf(scale, 1), plugged != 0)
    }

    /** What the battery's log was told last, and when. */
    private var noted = ""
    private var notedAt = 0L

    private fun noteBattery() {
        val battery = battery()
        val charge = getSystemService(BatteryManager::class.java)
            .getLongProperty(BatteryManager.BATTERY_PROPERTY_CHARGE_COUNTER)
        val screen = getSystemService(PowerManager::class.java).isInteractive
        val told = "${tracker.state.name.lowercase()},${battery.percent}," +
            "${if (charge > 0) charge else ""},${battery.charging},$screen"
        if (told == noted && now() - notedAt < 60_000) return
        noted = told
        notedAt = now()
        try {
            diary.battery(told, System.currentTimeMillis())
        } catch (error: IOException) {
            Log.w("wereldlijn", "The battery's log can't be written", error)
        }
    }

    // ── What is learnt of access points ───────────────────────────────────

    private fun rememberedWifi(): Map<String, Spot> =
        settings(this).getString("wifi", "").orEmpty().lines().mapNotNull { line ->
            val parts = line.split(' ')
            val lat = parts.getOrNull(1)?.toDoubleOrNull()
            val lon = parts.getOrNull(2)?.toDoubleOrNull()
            if (lat == null || lon == null) null else parts[0] to Spot(lat, lon)
        }.toMap()

    private fun rememberWifi() {
        learnt = tracker.known.all.size
        settings(this).edit().putString(
            "wifi",
            tracker.known.all.entries.joinToString("\n") { (point, spot) ->
                "$point ${spot.lat} ${spot.lon}"
            },
        ).apply()
    }

    // ── The notification ──────────────────────────────────────────────────

    private fun notification(state: State): Notification {
        getSystemService(NotificationManager::class.java).createNotificationChannel(
            NotificationChannel(CHANNEL, "Running", NotificationManager.IMPORTANCE_LOW)
                .apply { setShowBadge(false) },
        )
        val open = PendingIntent.getActivity(
            this, 0, Intent(this, MainActivity::class.java), PendingIntent.FLAG_IMMUTABLE,
        )
        return Notification.Builder(this, CHANNEL)
            .setSmallIcon(R.drawable.ic_line)
            .setColor(getColor(R.color.blue))
            .setContentTitle("Recording your line")
            .setContentText(
                when (state) {
                    State.SEEKING -> "Looking for satellites …"
                    State.MOVING -> "Moving"
                    State.LOST -> "No satellites here"
                    State.STILL -> "Still · the satellites are off"
                },
            )
            // Nothing here stops it: that is easily done by mistake (ADR 7).
            .setContentIntent(open)
            .setOngoing(true)
            .setShowWhen(false)
            .build()
    }

    companion object {
        private const val CHANNEL = "running"
        private const val NOTIFICATION = 1
        private const val SAVE_EVERY = 10 * 60_000L
        private const val HIDDEN = "02:00:00:00:00:00"

        /** The service, while there is one. */
        @Volatile
        private var running: TrackerService? = null

        /** What it is doing, as last known. */
        @Volatile
        var state: State? = null
            get() = if (running == null) null else field
            private set

        /** Who looks at the map: is given each line as it is written. */
        @Volatile
        private var watching: ((List<String>) -> Unit)? = null

        fun settings(context: Context) =
            context.getSharedPreferences("tracker", Context.MODE_PRIVATE)!!

        /** Whether the user wants to be tracked. */
        fun recording(context: Context) = settings(context).getBoolean("recording", false)

        fun mayLocate(context: Context) =
            context.checkSelfPermission(Manifest.permission.ACCESS_FINE_LOCATION) ==
                PackageManager.PERMISSION_GRANTED

        fun start(context: Context) {
            settings(context).edit().putBoolean("recording", true).apply()
            ensure(context)
        }

        /** Begins it if the user wants to be tracked, and it isn't running. */
        fun ensure(context: Context) {
            if (!recording(context)) return
            Watchman.post(context)
            if (running != null || !mayLocate(context)) return
            try {
                context.startForegroundService(Intent(context, TrackerService::class.java))
            } catch (error: IllegalStateException) {
                // Not from out of sight if Android may still save battery on it.
                Log.w("wereldlijn", "The tracker may not begin now", error)
            }
        }

        fun stop(context: Context) {
            settings(context).edit().putBoolean("recording", false).apply()
            Watchman.dismiss(context)
            context.stopService(Intent(context, TrackerService::class.java))
        }

        /** Has [watcher] told what is written from now on; null for nobody. */
        fun watch(watcher: ((List<String>) -> Unit)?) {
            watching = watcher
            running?.run {
                handler.post { hand(Event.Watched(now(), watcher != null)) }
            }
        }

        /** Saves all there is, and then calls [done], on the tracker's thread. */
        fun save(done: () -> Unit) {
            val service = running ?: return done()
            service.handler.post {
                if (!service.stopped) service.save()
                done()
            }
        }

        /** Wakes the tracker, and calls [done] when it has seen to it. */
        fun tick(done: () -> Unit) {
            val service = running ?: return done()
            service.handler.post {
                service.hand(Event.Tick(service.now()))
                done()
            }
        }
    }
}
