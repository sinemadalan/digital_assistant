package com.example.accessibility_service.deviceapps

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import androidx.core.content.ContextCompat

class DeviceAppsPackageReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        when (intent.action) {
            Intent.ACTION_PACKAGE_ADDED -> Unit
            Intent.ACTION_PACKAGE_REMOVED -> {
                if (intent.getBooleanExtra(Intent.EXTRA_REPLACING, false)) return
            }
            else -> return
        }

        val operation = DeviceAppsSyncWorker.enqueueUpdate(context)
        val pending = goAsync()
        operation.result.addListener(pending::finish, ContextCompat.getMainExecutor(context))
    }
}
