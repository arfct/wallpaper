package com.artifact.about

import android.content.Context
import android.content.Intent
import android.content.pm.LabeledIntent
import android.graphics.Bitmap
import android.graphics.Canvas
import android.net.Uri
import androidx.compose.foundation.Image
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.Text
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalUriHandler
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.unit.dp

/** What an app's About links to: its [site] and [privacy] policy, as addresses, and the email address for [support]. */
class AboutLinks(val site: String, val support: String, val privacy: String)

/**
 * An app's icon, name, version and build, as Android has them, and its
 * [links]. The site's row shares it, or opens it in the browser. [play] says
 * whether Google Play has a newer build, and its page is what the button at
 * the top shares; it is null for an app that isn't there. It takes its colors
 * from the theme around it.
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun AboutSheet(links: AboutLinks, onDismiss: () -> Unit, play: PlayStore? = LocalContext.current.let { remember { PlayStore(it) } }) =
    ModalBottomSheet(onDismiss, sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true)) {
        val context = LocalContext.current
        val open = LocalUriHandler.current
        val packages = context.packageManager
        val app = remember { packages.getPackageInfo(context.packageName, 0) }
        val icon = remember {
            Bitmap.createBitmap(288, 288, Bitmap.Config.ARGB_8888).also { packages.getApplicationIcon(context.packageName).apply { setBounds(0, 0, 288, 288) }.draw(Canvas(it)) }.asImageBitmap()
        }
        val name = remember { context.applicationInfo.loadLabel(packages).toString() }
        LaunchedEffect(play) { play?.check() }
        Box {
            Column(Modifier.fillMaxWidth().verticalScroll(rememberScrollState()).padding(bottom = 16.dp).testTag("about"), horizontalAlignment = Alignment.CenterHorizontally) {
                Image(icon, contentDescription = null, modifier = Modifier.size(72.dp))
                Text(name, Modifier.padding(top = 12.dp), style = MaterialTheme.typography.titleLarge)
                Text("Version ${app.versionName} · Build ${app.longVersionCode}", Modifier.padding(top = 4.dp, bottom = 16.dp), color = MaterialTheme.colorScheme.onSurfaceVariant, style = MaterialTheme.typography.bodyMedium)
                play?.let { AboutRow("Google Play", it.state.words, strong = it.state is PlayStore.State.Available) { it.open() } }
                AboutRow("Website", links.site.substringAfter("://")) { context.share(links.site, name, browser = true) }
                AboutRow("Support", links.support) { open.openUri("mailto:${links.support}") }
                AboutRow("Privacy Policy") { open.openUri(links.privacy) }
            }
            play?.let {
                IconButton({ context.share(it.page, name) }, Modifier.align(Alignment.TopEnd).padding(end = 12.dp)) {
                    Icon(painterResource(R.drawable.about_ic_share), contentDescription = "Share $name")
                }
            }
        }
    }

/** Android's share sheet for [address], with the [browser] as one of its choices. */
private fun Context.share(address: String, title: String, browser: Boolean = false) {
    val send = Intent(Intent.ACTION_SEND).setType("text/plain").putExtra(Intent.EXTRA_TEXT, address).putExtra(Intent.EXTRA_TITLE, title)
    val sheet = Intent.createChooser(send, null)
    if (browser) sheet.putExtra(Intent.EXTRA_INITIAL_INTENTS, arrayOf(LabeledIntent(Intent(Intent.ACTION_VIEW, Uri.parse(address)), packageName, "Open in Browser", 0)))
    startActivity(sheet)
}

private val PlayStore.State.words get() = when (this) {
    PlayStore.State.Checking -> "Checking…"
    PlayStore.State.UpToDate -> "Up to date"
    is PlayStore.State.Available -> "Build $build available"
    PlayStore.State.Updating -> "Updating…"
    PlayStore.State.NotFromPlay -> ""
    PlayStore.State.Failed -> "Couldn't check"
}

/** A row that opens something. A phone may have no app for it, which throws. */
@Composable
private fun AboutRow(title: String, value: String = "", strong: Boolean = false, open: () -> Unit) = Row(
    Modifier.fillMaxWidth().clickable { runCatching(open) }.heightIn(min = 56.dp).padding(horizontal = 24.dp),
    horizontalArrangement = Arrangement.SpaceBetween,
    verticalAlignment = Alignment.CenterVertically,
) {
    Text(title, style = MaterialTheme.typography.bodyLarge)
    Text(value, color = MaterialTheme.colorScheme.run { if (strong) primary else onSurfaceVariant }, style = MaterialTheme.typography.bodyMedium)
}
