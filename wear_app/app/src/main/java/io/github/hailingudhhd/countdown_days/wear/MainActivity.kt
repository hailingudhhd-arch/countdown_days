package io.github.hailingudhhd.countdown_days.wear

import android.Manifest
import android.content.pm.PackageManager
import android.os.Build
import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.result.contract.ActivityResultContracts
import androidx.core.content.ContextCompat
import androidx.core.view.WindowCompat
import androidx.lifecycle.DefaultLifecycleObserver
import androidx.lifecycle.LifecycleOwner
import io.github.hailingudhhd.countdown_days.wear.data.SharedPreferencesWearStore
import io.github.hailingudhhd.countdown_days.wear.data.WearCacheStore
import io.github.hailingudhhd.countdown_days.wear.data.WearRepository
import io.github.hailingudhhd.countdown_days.wear.notify.WearNotificationController
import io.github.hailingudhhd.countdown_days.wear.sync.WearSyncClient
import io.github.hailingudhhd.countdown_days.wear.ui.WearRoot
import io.github.hailingudhhd.countdown_days.wear.ui.WearTheme
import io.github.hailingudhhd.countdown_days.wear.worker.WearRefreshWorker

class MainActivity : ComponentActivity() {
    private lateinit var repository: WearRepository
    private lateinit var syncClient: WearSyncClient

    private val notificationPermission = registerForActivityResult(
        ActivityResultContracts.RequestPermission(),
    ) { /* denial simply suppresses notifications; cache UI is unaffected */ }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        WindowCompat.setDecorFitsSystemWindows(window, false)
        repository = WearRepository(
            WearCacheStore(SharedPreferencesWearStore(applicationContext)),
        )
        syncClient = WearSyncClient(applicationContext, repository)
        WearNotificationController.ensureChannel(this)
        WearRefreshWorker.schedule(this)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU &&
            ContextCompat.checkSelfPermission(this, Manifest.permission.POST_NOTIFICATIONS) !=
            PackageManager.PERMISSION_GRANTED
        ) {
            notificationPermission.launch(Manifest.permission.POST_NOTIFICATIONS)
        }
        setContent {
            WearTheme {
                WearRoot(repository = repository, onRequestSync = syncClient::requestSync)
            }
        }
        lifecycle.addObserver(
            object : DefaultLifecycleObserver {
                override fun onStart(owner: LifecycleOwner) {
                    syncClient.start()
                }

                override fun onStop(owner: LifecycleOwner) {
                    syncClient.stop()
                }
            },
        )
    }

    override fun onDestroy() {
        syncClient.stop()
        super.onDestroy()
    }
}
