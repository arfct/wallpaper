package com.artifact.wallpaper

import androidx.compose.foundation.Image
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.Text
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalUriHandler
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.unit.dp
import androidx.core.graphics.drawable.toBitmap

/** The app's icon, name and version, as Android has them, and the links in [about]. */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
internal fun AboutSheet(about: OwnWallpaper.About, onDismiss: () -> Unit) =
    ModalBottomSheet(onDismiss, sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true)) {
        val context = LocalContext.current
        val packages = context.packageManager
        val app = remember { packages.getPackageInfo(context.packageName, 0) }
        val icon = remember { packages.getApplicationIcon(context.packageName).toBitmap(288, 288).asImageBitmap() }
        val name = remember { context.applicationInfo.loadLabel(packages).toString() }
        Column(Modifier.fillMaxWidth().verticalScroll(rememberScrollState()).padding(bottom = 16.dp).testTag("about"), horizontalAlignment = Alignment.CenterHorizontally) {
            Image(icon, contentDescription = null, modifier = Modifier.size(72.dp))
            Text(name, Modifier.padding(top = 12.dp), style = MaterialTheme.typography.titleLarge)
            Text("Version ${app.versionName} (${app.longVersionCode})", Modifier.padding(top = 4.dp, bottom = 16.dp), color = MaterialTheme.colorScheme.onSurfaceVariant, style = MaterialTheme.typography.bodyMedium)
            LinkRow("Website", about.site.substringAfter("://"), about.site)
            LinkRow("Support", about.support, "mailto:${about.support}")
            LinkRow("Privacy Policy", "", about.privacy)
        }
    }

@Composable
private fun LinkRow(title: String, value: String, address: String) {
    val links = LocalUriHandler.current
    // A phone may have no browser or mail app, which openUri throws for.
    Row(
        Modifier.fillMaxWidth().clickable { runCatching { links.openUri(address) } }.heightIn(min = 56.dp).padding(horizontal = 24.dp),
        horizontalArrangement = Arrangement.SpaceBetween,
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Text(title, style = MaterialTheme.typography.bodyLarge)
        Text(value, color = MaterialTheme.colorScheme.onSurfaceVariant, style = MaterialTheme.typography.bodyMedium)
    }
}
