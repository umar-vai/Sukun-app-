package com.sukunlife.app

import android.content.Intent
import android.net.Uri
import android.os.Build
import android.content.ComponentName
import android.os.PowerManager
import android.provider.Settings
import com.ryanheise.audioservice.AudioServiceActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.util.Locale

/**
 * One explicit user action queues the approved signed APK through Android's
 * DownloadManager. On completion, its size, SHA-256, package identity and
 * monotonically increasing version are verified BEFORE opening the system
 * installer. This app does not silently install anything.
 */
class MainActivity : AudioServiceActivity() {
    private val powerChannel = "sukunlife/power_settings"

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, powerChannel)
            .setMethodCallHandler { call, result ->
                try {
                    when (call.method) {
                        "isIgnoringBatteryOptimizations" ->
                            result.success(isIgnoringBatteryOptimizations())
                        "requestIgnoreBatteryOptimizations" ->
                            result.success(requestIgnoreBatteryOptimizations())
                        "openAutostartSettings" ->
                            result.success(openAutostartSettings())
                        "openAppSettings" -> result.success(openAppSettings())
                        "manufacturer" ->
                            result.success(Build.MANUFACTURER.lowercase(Locale.US))
                        else -> result.notImplemented()
                    }
                } catch (_: Exception) {
                    result.error("POWER_SETTINGS_UNAVAILABLE",
                        "Unable to open the power settings.", null)
                }
            }

    }

    private fun isIgnoringBatteryOptimizations(): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.M) return true
        val power = getSystemService(Context.POWER_SERVICE) as PowerManager
        return power.isIgnoringBatteryOptimizations(packageName)
    }

    /** Shows the system's own one-tap "allow background activity" dialog. */
    private fun requestIgnoreBatteryOptimizations(): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.M) return true
        if (isIgnoringBatteryOptimizations()) return true
        return try {
            startActivity(Intent(
                Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS,
                Uri.parse("package:$packageName")
            ))
            true
        } catch (_: Exception) {
            try {
                startActivity(Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS))
                true
            } catch (_: Exception) {
                openAppSettings()
            }
        }
    }

    private fun openAppSettings(): Boolean = try {
        startActivity(Intent(
            Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
            Uri.parse("package:$packageName")
        ))
        true
    } catch (_: Exception) {
        false
    }

    /**
     * Huawei/Honor "Protected apps", Xiaomi "Autostart", Oppo/Vivo/Samsung
     * background-run managers are vendor screens with no public API. Try the
     * known ones, then fall back to this app's own settings page.
     */
    private fun openAutostartSettings(): Boolean {
        val candidates = listOf(
            // Huawei / Honor (EMUI, Magic UI)
            "com.huawei.systemmanager" to "com.huawei.systemmanager.startupmgr.ui.StartupNormalAppListActivity",
            "com.huawei.systemmanager" to "com.huawei.systemmanager.optimize.process.ProtectActivity",
            "com.huawei.systemmanager" to "com.huawei.systemmanager.appcontrol.activity.StartupAppControlActivity",
            // Xiaomi / Redmi / Poco
            "com.miui.securitycenter" to "com.miui.permcenter.autostart.AutoStartManagementActivity",
            // Oppo / Realme / OnePlus (ColorOS)
            "com.coloros.safecenter" to "com.coloros.safecenter.permission.startup.StartupAppListActivity",
            "com.oppo.safe" to "com.oppo.safe.permission.startup.StartupAppListActivity",
            // Vivo / iQOO
            "com.vivo.permissionmanager" to "com.vivo.permissionmanager.activity.BgStartUpManagerActivity",
            "com.iqoo.secure" to "com.iqoo.secure.ui.phoneoptimize.AddWhiteListActivity",
            // Samsung
            "com.samsung.android.lool" to "com.samsung.android.sm.battery.ui.BatteryActivity",
            // Tecno / Infinix / itel
            "com.transsion.phonemaster" to "com.cyin.himgr.autostart.AutoStartActivity",
        )
        for ((pkg, cls) in candidates) {
            try {
                val intent = Intent().setComponent(ComponentName(pkg, cls))
                if (intent.resolveActivity(packageManager) != null) {
                    startActivity(intent)
                    return true
                }
            } catch (_: Exception) {
                // Try the next vendor screen.
            }
        }
        return openAppSettings()
    }


}
