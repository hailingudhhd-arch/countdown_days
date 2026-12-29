package io.github.hailingudhhd.countdown_days.wear.worker

import android.content.Context
import androidx.work.Constraints
import androidx.work.CoroutineWorker
import androidx.work.ExistingPeriodicWorkPolicy
import androidx.work.PeriodicWorkRequestBuilder
import androidx.work.WorkManager
import androidx.work.WorkerParameters
import io.github.hailingudhhd.countdown_days.wear.data.SharedPreferencesWearStore
import io.github.hailingudhhd.countdown_days.wear.data.WearCacheStore
import io.github.hailingudhhd.countdown_days.wear.notify.WearNotificationController
import java.util.concurrent.TimeUnit

/**
 * Battery-conscious background refresh: WorkManager batches a 30-minute
 * cache check when the battery is not low. The wrist still renders from the
 * offline cache immediately at launch; live sync happens only when visible.
 */
class WearRefreshWorker(
    context: Context,
    params: WorkerParameters,
) : CoroutineWorker(context, params) {
    override suspend fun doWork(): Result {
        val snapshot = WearCacheStore(SharedPreferencesWearStore(applicationContext))
            .load().snapshot
        WearNotificationController.showIfNeeded(applicationContext, snapshot)
        return Result.success()
    }

    companion object {
        private const val WORK_NAME = "countdown_wear_refresh_30m"

        fun schedule(context: Context) {
            val constraints = Constraints.Builder()
                .setRequiresBatteryNotLow(true)
                .build()
            val request = PeriodicWorkRequestBuilder<WearRefreshWorker>(
                30, TimeUnit.MINUTES,
            ).setConstraints(constraints).build()
            WorkManager.getInstance(context).enqueueUniquePeriodicWork(
                WORK_NAME,
                ExistingPeriodicWorkPolicy.KEEP,
                request,
            )
        }
    }
}
