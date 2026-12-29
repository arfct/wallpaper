package com.artifact.about

import android.content.Context
import android.content.Intent
import android.net.Uri
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import com.google.android.play.core.appupdate.AppUpdateManager
import com.google.android.play.core.appupdate.AppUpdateManagerFactory
import com.google.android.play.core.install.model.UpdateAvailability

/**
 * Whether Google Play has a newer build than this one, and the app's page
 * there. Play answers for the tracks this phone's account tests. The Play
 * Store app makes the request, so the app needs no network permission.
 */
class PlayStore(context: Context, private val manager: AppUpdateManager = AppUpdateManagerFactory.create(context.applicationContext)) {
    sealed interface State {
        data object Checking : State
        data object UpToDate : State
        data class Available(val build: Int) : State
        data object Updating : State
        /** This copy came from somewhere else, so Play doesn't update it. */
        data object NotFromPlay : State
        data object Failed : State
    }

    private val context = context.applicationContext
    var state: State by mutableStateOf(State.Checking)
        private set

    private val fromPlay get() = runCatching { context.packageManager.getInstallSourceInfo(context.packageName).installingPackageName == PLAY }.getOrDefault(false)

    fun check(fromPlay: Boolean = this.fromPlay) {
        if (!fromPlay) { state = State.NotFromPlay; return }
        state = State.Checking
        manager.appUpdateInfo
            .addOnSuccessListener { found ->
                state = when (found.updateAvailability()) {
                    UpdateAvailability.UPDATE_AVAILABLE -> State.Available(found.availableVersionCode())
                    UpdateAvailability.UPDATE_NOT_AVAILABLE -> State.UpToDate
                    UpdateAvailability.DEVELOPER_TRIGGERED_UPDATE_IN_PROGRESS -> State.Updating
                    else -> State.Failed
                }
            }
            .addOnFailureListener { state = State.Failed }
    }

    /** The app's page. */
    val page = "https://play.google.com/store/apps/details?id=${context.packageName}"

    /** Opens [page], in the Play Store app where there is one. */
    fun open() {
        val view = Intent(Intent.ACTION_VIEW, Uri.parse(page)).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        runCatching { context.startActivity(Intent(view).setPackage(PLAY)) }.onFailure { runCatching { context.startActivity(view) } }
    }

    private companion object { const val PLAY = "com.android.vending" }
}
