package io.github.hailingudhhd.countdown_days

import android.Manifest
import android.app.Activity
import android.app.AlarmManager
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private companion object {
        const val STORAGE_CHANNEL = "countdown_days/storage"
        const val ALARM_CHANNEL = "countdown_days/android_alarm"
        const val EXPORT_CHANNEL = "countdown_days/export"
        const val NOTIFICATION_PERMISSION_REQUEST = 41027
        const val EXPORT_DOCUMENT_REQUEST = 41028
    }

    private var notificationPermissionResult: MethodChannel.Result? = null
    private var exportResult: MethodChannel.Result? = null
    private var exportBytes: ByteArray? = null
    private var previewAudioController: AndroidPreviewAudioController? = null
    private var wearSyncBridge: WearPhoneSyncBridge? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            STORAGE_CHANNEL,
        ).setMethodCallHandler { call, result ->
            if (call.method == "getApplicationSupportDirectory") {
                result.success(filesDir.absolutePath)
            } else {
                result.notImplemented()
            }
        }

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            EXPORT_CHANNEL,
        ).setMethodCallHandler { call, result ->
            if (call.method == "saveFile") {
                startSaveDocument(call, result)
            } else {
                result.notImplemented()
            }
        }

        CountdownNotification.ensureChannels(this)
        previewAudioController?.dispose()
        previewAudioController = AndroidPreviewAudioController(
            this,
            flutterEngine.dartExecutor.binaryMessenger,
        )
        wearSyncBridge?.stop()
        wearSyncBridge = WearPhoneSyncBridge(
            this,
            flutterEngine.dartExecutor.binaryMessenger,
        ).also { it.start() }
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            ALARM_CHANNEL,
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "syncAlarms" -> {
                    try {
                        val rawPayloads = call.argument<List<Any?>>("alarms").orEmpty()
                        val payloads = rawPayloads.mapNotNull(CountdownAlarmPayload::fromChannel)
                        val syncResult = CountdownAlarmScheduler.sync(this, payloads)
                        result.success(
                            mapOf(
                                "scheduledCount" to syncResult.scheduledCount,
                                "exactAlarmAllowed" to syncResult.exactAlarmAllowed,
                                "notificationAllowed" to hasNotificationPermission(),
                            ),
                        )
                    } catch (error: Throwable) {
                        result.error(
                            "alarm_sync_failed",
                            error.message ?: "Android alarm synchronization failed",
                            null,
                        )
                    }
                }

                "requestNotificationPermission" -> requestNotificationPermission(result)
                "canScheduleExactAlarms" -> result.success(canScheduleExactAlarms())
                "openExactAlarmSettings" -> {
                    openExactAlarmSettings()
                    result.success(null)
                }

                "stopAlarmSound" -> {
                    stopService(Intent(this, CountdownSoundService::class.java))
                    CountdownNotification.cancelAllActive(this)
                    result.success(null)
                }

                else -> result.notImplemented()
            }
        }
    }

    private fun startSaveDocument(call: MethodCall, result: MethodChannel.Result) {
        if (exportResult != null) {
            result.error(
                "export_active",
                "Another export is already waiting for a save location",
                null,
            )
            return
        }
        val suggestedName = call.argument<String>("suggestedName")?.trim().orEmpty()
        val bytes = call.argument<ByteArray>("bytes")
        if (bytes == null) {
            result.error("invalid_arguments", "suggestedName and bytes are required", null)
            return
        }
        if (suggestedName.isEmpty() ||
            suggestedName.contains('/') ||
            suggestedName.contains('\\') ||
            suggestedName.contains('\u0000')
        ) {
            result.error("invalid_arguments", "suggestedName and bytes are required", null)
            return
        }
        val mimeType = call.argument<String>("mimeType")
            ?.trim()
            .takeUnless { it.isNullOrEmpty() }
            ?: "application/octet-stream"
        try {
            val intent = Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
                addCategory(Intent.CATEGORY_OPENABLE)
                type = mimeType
                putExtra(Intent.EXTRA_TITLE, suggestedName)
            }
            exportBytes = bytes
            exportResult = result
            startActivityForResult(intent, EXPORT_DOCUMENT_REQUEST)
        } catch (error: Throwable) {
            clearExportRequest()
            result.error(
                "export_failed",
                error.message ?: "Unable to open the system save dialog",
                null,
            )
        }
    }

    private fun clearExportRequest() {
        exportResult = null
        exportBytes = null
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (requestCode != EXPORT_DOCUMENT_REQUEST) {
            super.onActivityResult(requestCode, resultCode, data)
            return
        }
        val result = exportResult
        val bytes = exportBytes
        clearExportRequest()
        if (result == null) {
            return
        }
        if (resultCode != Activity.RESULT_OK) {
            result.success(null)
            return
        }
        val uri = data?.data
        if (uri == null) {
            result.success(null)
            return
        }
        try {
            val output = contentResolver.openOutputStream(uri)
                ?: throw IllegalStateException("Unable to open the selected destination")
            output.use { stream ->
                stream.write(bytes ?: ByteArray(0))
                stream.flush()
            }
            result.success(uri.toString())
        } catch (error: Throwable) {
            result.error(
                "export_failed",
                error.message ?: "Unable to write the exported file",
                null,
            )
        }
    }

    private fun hasNotificationPermission(): Boolean {
        return Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU ||
            checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) == PackageManager.PERMISSION_GRANTED
    }

    private fun requestNotificationPermission(result: MethodChannel.Result) {
        if (hasNotificationPermission()) {
            result.success(true)
            return
        }
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU) {
            result.success(true)
            return
        }
        if (notificationPermissionResult != null) {
            result.error("permission_request_active", "Notification permission is already being requested", null)
            return
        }
        notificationPermissionResult = result
        requestPermissions(
            arrayOf(Manifest.permission.POST_NOTIFICATIONS),
            NOTIFICATION_PERMISSION_REQUEST,
        )
    }

    private fun canScheduleExactAlarms(): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S) {
            return true
        }
        return (getSystemService(ALARM_SERVICE) as AlarmManager).canScheduleExactAlarms()
    }

    private fun openExactAlarmSettings() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S) {
            return
        }
        val intent = Intent(
            Settings.ACTION_REQUEST_SCHEDULE_EXACT_ALARM,
            Uri.parse("package:$packageName"),
        ).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        try {
            startActivity(intent)
        } catch (_: Throwable) {
            startActivity(
                Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS)
                    .setData(Uri.parse("package:$packageName"))
                    .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
            )
        }
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode != NOTIFICATION_PERMISSION_REQUEST) {
            return
        }
        notificationPermissionResult?.success(
            grantResults.firstOrNull() == PackageManager.PERMISSION_GRANTED,
        )
        notificationPermissionResult = null
    }

    override fun onDestroy() {
        wearSyncBridge?.stop()
        wearSyncBridge = null
        previewAudioController?.dispose()
        previewAudioController = null
        notificationPermissionResult?.error(
            "activity_destroyed",
            "The permission request was interrupted",
            null,
        )
        notificationPermissionResult = null
        exportResult?.error(
            "activity_destroyed",
            "The export save dialog was interrupted",
            null,
        )
        clearExportRequest()
        super.onDestroy()
    }
}
