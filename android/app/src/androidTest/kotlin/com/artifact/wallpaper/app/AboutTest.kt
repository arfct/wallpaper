package com.artifact.wallpaper.app

import androidx.activity.compose.setContent
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.darkColorScheme
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithText
import com.artifact.about.AboutLinks
import com.artifact.about.AboutSheet
import com.artifact.about.PlayStore
import com.google.android.play.core.appupdate.testing.FakeAppUpdateManager
import org.junit.Assert.assertEquals
import org.junit.Rule
import org.junit.Test

class AboutTest {
    @get:Rule val rule = createAndroidComposeRule<MainActivity>()

    /** Google Play's own fake answers in place of the store. */
    @Test fun aNewerBuildOnPlayIsShown() {
        val manager = FakeAppUpdateManager(rule.activity)
        val play = PlayStore(rule.activity, manager)
        rule.runOnUiThread {
            rule.activity.setContent { MaterialTheme(darkColorScheme()) { AboutSheet(AboutLinks("https://wallpaper.fyi", "support@artifact.com", "https://artifact.com/privacy"), {}, play) } }
        }
        rule.onNodeWithText("Google Play").assertExists()
        // Installed by the test, not by Play.
        rule.waitUntil(5_000) { play.state == PlayStore.State.NotFromPlay }

        manager.setUpdateNotAvailable()
        rule.runOnUiThread { play.check(fromPlay = true) }
        rule.waitUntil(5_000) { play.state == PlayStore.State.UpToDate }
        rule.onNodeWithText("Up to date").assertExists()

        manager.setUpdateAvailable(9001)
        rule.runOnUiThread { play.check(fromPlay = true) }
        rule.waitUntil(5_000) { play.state is PlayStore.State.Available }
        assertEquals(PlayStore.State.Available(9001), play.state)
        rule.onNodeWithText("Build 9001 available").assertExists()
    }
}
