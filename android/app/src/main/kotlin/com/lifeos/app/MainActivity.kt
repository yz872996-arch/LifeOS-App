package com.lifeos.app

import android.bluetooth.BluetoothManager
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.provider.Settings
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "lifeos/device_probe")
            .setMethodCallHandler { call, result ->
                if (call.method == "probe") {
                    result.success(probe())
                } else {
                    result.notImplemented()
                }
            }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "lifeos/app_update")
            .setMethodCallHandler { call, result ->
                if (call.method == "installApk") {
                    val path = call.argument<String>("path").orEmpty()
                    result.success(installApk(path))
                } else {
                    result.notImplemented()
                }
            }
    }

    private fun probe(): Map<String, Any?> {
        return mapOf(
            "platform" to "android",
            "manufacturer" to Build.MANUFACTURER.orEmpty(),
            "model" to Build.MODEL.orEmpty(),
            "os_version" to "Android ${Build.VERSION.RELEASE}",
            "sdk_int" to Build.VERSION.SDK_INT,
            "play_services" to isInstalled("com.google.android.gms"),
            "health_connect" to hasHealthConnect(),
            "honor_health" to isInstalled("com.hihonor.health"),
            "huawei_health" to isInstalled("com.huawei.health"),
            "xiaomi_health" to (
                isInstalled("com.mi.health") || isInstalled("com.xiaomi.hm.health")
                ),
            "bluetooth" to hasBluetooth(),
            "native" to true
        )
    }

    private fun isInstalled(packageName: String): Boolean {
        return try {
            packageManager.getPackageInfo(packageName, 0)
            true
        } catch (_: PackageManager.NameNotFoundException) {
            false
        }
    }

    /**
     * Android 14 起 Health Connect 并入系统，部分国行机型既没有 GMS
     * 也没有健康库；包名和 provider 任一存在就视为可用。
     */
    private fun hasHealthConnect(): Boolean {
        if (isInstalled("com.google.android.apps.healthdata")) return true
        return try {
            val authority = Uri.parse("content://com.google.android.apps.healthdata")
            val client = contentResolver.acquireUnstableContentProviderClient(authority)
            client?.close()
            client != null
        } catch (_: Exception) {
            false
        }
    }

    private fun hasBluetooth(): Boolean {
        val manager = getSystemService(Context.BLUETOOTH_SERVICE) as? BluetoothManager
        return manager?.adapter != null
    }

    private fun installApk(path: String): Map<String, Any?> {
        if (path.isBlank()) {
            return mapOf("status" to "error", "message" to "升级包路径为空")
        }
        val file = File(path)
        if (!file.isFile) {
            return mapOf("status" to "error", "message" to "升级包不存在")
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O &&
            !packageManager.canRequestPackageInstalls()
        ) {
            startActivity(
                Intent(
                    Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                    Uri.parse("package:$packageName"),
                )
            )
            return mapOf(
                "status" to "permission_required",
                "message" to "请在系统设置中允许 LifeOS 安装应用，然后再次点击安装",
            )
        }
        return try {
            val uri = FileProvider.getUriForFile(
                this,
                "$packageName.fileprovider",
                file,
            )
            val intent = Intent(Intent.ACTION_VIEW).apply {
                setDataAndType(uri, "application/vnd.android.package-archive")
                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }
            startActivity(intent)
            mapOf("status" to "opened")
        } catch (error: Exception) {
            mapOf(
                "status" to "error",
                "message" to (error.message ?: "无法打开系统安装器"),
            )
        }
    }
}
