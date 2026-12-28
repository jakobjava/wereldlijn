/*
 * The app's one window, and what only the phone's system can do for it: the
 * tracker, and asking for what that needs. Its other half is
 * lib/src/phone/phone.dart.
 */
package io.github.jakobjava.wereldlijn

import android.Manifest
import android.annotation.SuppressLint
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.os.PowerManager
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.github.jakobjava.wereldlijn.tracker.Diary
import io.github.jakobjava.wereldlijn.tracker.TrackerService

class MainActivity : FlutterActivity() {
    private var lines: EventChannel.EventSink? = null
    private var asked: MethodChannel.Result? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger
        MethodChannel(messenger, "wereldlijn/phone").setMethodCallHandler(::answer)
        EventChannel(messenger, "wereldlijn/lines").setStreamHandler(
            object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, sink: EventChannel.EventSink) {
                    lines = sink
                    watch()
                }

                override fun onCancel(arguments: Any?) {
                    lines = null
                    TrackerService.watch(null)
                }
            },
        )
    }

    /** Whether the app is on the screen. */
    private var seen = false

    /** Goes along with the tracker, if there is anyone to see it. */
    private fun watch() {
        val sink = lines ?: return
        if (!seen) return
        TrackerService.watch { lines -> runOnUiThread { sink.success(lines) } }
    }

    override fun onStart() {
        super.onStart()
        seen = true
        TrackerService.ensure(this)
        watch()
    }

    override fun onStop() {
        seen = false
        // Nobody looks: places may be saved up again.
        TrackerService.watch(null)
        super.onStop()
    }

    private fun answer(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "status" -> result.success(status())
            "record" -> {
                if (call.arguments as Boolean) TrackerService.start(this)
                else TrackerService.stop(this)
                result.success(null)
            }
            "save" -> TrackerService.save { runOnUiThread { result.success(null) } }
            "ask" -> ask(call.arguments as String, result)
            else -> result.notImplemented()
        }
    }

    private fun status(): Map<String, Any?> = mapOf(
        "folder" to Diary.folder.path,
        "own" to filesDir.path,
        "recording" to TrackerService.recording(this),
        "state" to TrackerService.state?.name?.lowercase(),
        "location" to has(Manifest.permission.ACCESS_FINE_LOCATION),
        "always" to has(Manifest.permission.ACCESS_BACKGROUND_LOCATION),
        "steps" to has(Manifest.permission.ACTIVITY_RECOGNITION),
        "notify" to
            (Build.VERSION.SDK_INT < 33 || has(Manifest.permission.POST_NOTIFICATIONS)),
        "unhindered" to getSystemService(PowerManager::class.java)
            .isIgnoringBatteryOptimizations(packageName),
        "files" to Environment.isExternalStorageManager(),
    )

    private fun has(permission: String) =
        checkSelfPermission(permission) == PackageManager.PERMISSION_GRANTED

    /** Asks for [what]; the answer comes once the user has given theirs. */
    @SuppressLint("BatteryLife") // Tracking is what the app is for.
    private fun ask(what: String, result: MethodChannel.Result) {
        when (what) {
            "location" -> permit(
                result, Manifest.permission.ACCESS_FINE_LOCATION,
                Manifest.permission.ACCESS_COARSE_LOCATION,
            )
            "always" -> permit(result, Manifest.permission.ACCESS_BACKGROUND_LOCATION)
            "steps" -> permit(result, Manifest.permission.ACTIVITY_RECOGNITION)
            "notify" ->
                if (Build.VERSION.SDK_INT >= 33) {
                    permit(result, Manifest.permission.POST_NOTIFICATIONS)
                } else {
                    result.success(null)
                }
            "unhindered" -> open(result, Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS)
            "files" -> open(result, Settings.ACTION_MANAGE_APP_ALL_FILES_ACCESS_PERMISSION)
            // What was refused for good is only given in the phone's own settings.
            "settings" -> open(result, Settings.ACTION_APPLICATION_DETAILS_SETTINGS)
            else -> result.notImplemented()
        }
    }

    private fun permit(result: MethodChannel.Result, vararg permissions: String) {
        asked?.success(null)
        asked = result
        requestPermissions(permissions, 1)
    }

    private fun open(result: MethodChannel.Result, page: String) {
        startActivity(Intent(page, Uri.fromParts("package", packageName, null)))
        result.success(null)
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        asked?.success(null)
        asked = null
    }
}
