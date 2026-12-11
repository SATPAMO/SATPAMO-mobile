package com.sama.mobile.sama_mobile

import android.os.Build
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/**
 * Menyediakan penanda keamanan perangkat untuk mencegah presensi memakai
 * lokasi tiruan. Hasilnya berupa Map yang dikirim ke Dart sebagai deviceFlags.
 */
class MainActivity : FlutterActivity() {
    private val channelName = "satpamo/security"

    private val knownMockPackages = listOf(
        "com.lexa.fakegps",
        "com.lexa.fakegpsnoroot",
        "com.incorporateapps.fakegps",
        "com.incorporateapps.fakegps.fre",
        "com.theappninjas.fakegpsjoystick",
        "com.theappninjas.fakegpsjoystickpro",
        "com.fly.gps",
        "com.rosteam.gpsemulator",
        "ru.gavrikov.mocklocations",
        "com.blogspot.newapphorizons.fakegps",
        "com.divisie.fakegps",
    )

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "collectFlags" -> result.success(collectFlags())
                    else -> result.notImplemented()
                }
            }
    }

    private fun collectFlags(): Map<String, Any> {
        // ALLOW_MOCK_LOCATION sudah tidak dipakai sejak targetSdk 23, jadi
        // penanda yang dipakai adalah aplikasi mock yang dipilih di opsi
        // pengembang (Settings.Secure "mock_location") plus paket Fake GPS
        // yang terpasang.
        val mockLocationApp = try {
            Settings.Secure.getString(contentResolver, "mock_location")
        } catch (_: Exception) {
            null
        }
        val mockLocationEnabled =
            !mockLocationApp.isNullOrBlank() && mockLocationApp != "0"

        val installedMockPackages = knownMockPackages.filter { packageName ->
            try {
                packageManager.getPackageInfo(packageName, 0)
                true
            } catch (_: Exception) {
                false
            }
        }

        val isEmulator = Build.FINGERPRINT.startsWith("generic") ||
            Build.FINGERPRINT.contains("vbox") ||
            Build.FINGERPRINT.contains("emulator") ||
            Build.MODEL.contains("google_sdk") ||
            Build.MODEL.contains("Emulator") ||
            Build.MODEL.contains("Android SDK built for") ||
            Build.MANUFACTURER.contains("Genymotion") ||
            (Build.BRAND.startsWith("generic") && Build.DEVICE.startsWith("generic")) ||
            Build.PRODUCT == "google_sdk" ||
            Build.TAGS?.contains("test-keys") == true

        return mapOf(
            "mockLocationEnabled" to mockLocationEnabled,
            "mockLocationApp" to (mockLocationApp ?: ""),
            "mockPackages" to installedMockPackages,
            "isEmulator" to isEmulator,
            "sdkInt" to Build.VERSION.SDK_INT,
        )
    }
}
