package io.github.lutin11.launchermodular

import android.app.Activity
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.widget.Toast
import androidx.activity.compose.BackHandler
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawing
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material3.Button
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp

class ReleaseNotesStore(context: Context) {

    private val preferences =
        context.getSharedPreferences("launcher_release_notes", Context.MODE_PRIVATE)

    fun lastSeen(): String? = preferences.getString("last_seen_version", null)

    fun markSeen(version: String) {
        preferences.edit().putString("last_seen_version", version).apply()
    }
}

fun appVersionName(context: Context): String = runCatching {
    context.packageManager
        .getPackageInfo(context.packageName, 0)
        .versionName
        .orEmpty()
}.getOrDefault("")

data class ReleaseNotes(
    val version: String,
    val features: List<Int>,
    val fixes: List<Int>
)

val RELEASE_NOTES = listOf(
    ReleaseNotes(
        version = "0.15.2",
        features = listOf(
            R.string.release_0152_welcome,
            R.string.release_0152_home,
            R.string.release_0152_notes,
            R.string.release_0152_calendar,
            R.string.release_0152_calendar_views,
            R.string.release_0152_calendar_cache,
            R.string.release_0152_home_speed,
            R.string.release_0152_weather,
            R.string.release_0152_clock_fonts,
            R.string.release_0152_default_launcher,
            R.string.release_0152_markdown_help,
            R.string.release_0152_markdown_demo,
            R.string.release_0152_info
        ),
        fixes = listOf(
            R.string.release_0152_duplicate_fix,
            R.string.release_0152_keyboard_fix
        )
    )
)

fun releaseNotesFor(version: String): ReleaseNotes? =
    RELEASE_NOTES.firstOrNull { it.version == version }

private data class ContributorGroup(val labelRes: Int, val names: String)

private val CONTRIBUTOR_GROUPS = listOf(
    ContributorGroup(R.string.contributor_original_author, "Rudi Timmermans"),
    ContributorGroup(R.string.contributor_maintainer, "David Cossé (lutin11)"),
    ContributorGroup(R.string.language_arabic, "Salah Khani"),
    ContributorGroup(R.string.language_dutch, "Sander Klootwijk, Heimen Stoffels"),
    ContributorGroup(R.string.language_french, "Stanwood77, Steve Kueffer, Libermax"),
    ContributorGroup(R.string.language_german, "Daniel Frost"),
    ContributorGroup(R.string.language_portuguese, "Gil"),
    ContributorGroup(R.string.language_russian, "Dema"),
    ContributorGroup(R.string.language_tamil, "தமிழ்நேரம்"),
    ContributorGroup(R.string.language_ukrainian, "Serhii Horichenko")
)

@Composable
fun NewFeaturesScreen(version: String, onClose: () -> Unit) {
    val notes = remember(version) { releaseNotesFor(version) }
    val context = LocalContext.current
    InfoScaffold(
        title = stringResource(R.string.whats_new),
        onBack = onClose,
        bottom = {
            Button(
                onClick = onClose,
                modifier = Modifier
                    .fillMaxWidth()
                    .height(48.dp)
            ) {
                Text(stringResource(R.string.continue_label))
            }
        }
    ) {
        AppHeader()
        Text(
            text = stringResource(R.string.whats_new_version, version.ifBlank { "?" }),
            color = MaterialTheme.colorScheme.onSurfaceVariant,
            fontSize = 14.sp
        )
        Spacer(Modifier.height(18.dp))

        if (notes == null) {
            Text(
                text = stringResource(R.string.whats_new_empty),
                color = MaterialTheme.colorScheme.onSurfaceVariant,
                fontSize = 14.sp
            )
            Spacer(Modifier.height(8.dp))
            InfoLink(
                label = stringResource(R.string.about_github),
                url = GITHUB_RELEASES,
                onClick = { openExternal(context, GITHUB_RELEASES) }
            )
        } else {
            if (notes.features.isNotEmpty()) {
                InfoSectionTitle(stringResource(R.string.whats_new_features))
                BulletList(notes.features)
            }
            if (notes.fixes.isNotEmpty()) {
                Spacer(Modifier.height(10.dp))
                InfoSectionTitle(stringResource(R.string.whats_new_fixes))
                BulletList(notes.fixes)
            }
        }
    }
}

@Composable
fun AboutScreen(onBack: () -> Unit) {
    val context = LocalContext.current
    val version = remember { appVersionName(context) }
    InfoScaffold(title = stringResource(R.string.about), onBack = onBack) {
        AppHeader()
        Text(
            text = stringResource(R.string.about_version, version.ifBlank { "?" }),
            color = MaterialTheme.colorScheme.onSurfaceVariant,
            fontSize = 14.sp
        )
        Spacer(Modifier.height(8.dp))
        Text(
            text = stringResource(R.string.about_app_description),
            color = MaterialTheme.colorScheme.onBackground,
            fontSize = 14.sp
        )
        Text(
            text = stringResource(R.string.about_maintainer, "David Cossé (lutin11)"),
            color = MaterialTheme.colorScheme.onSurfaceVariant,
            fontSize = 13.sp,
            modifier = Modifier.padding(top = 4.dp)
        )

        Spacer(Modifier.height(18.dp))
        InfoSectionTitle(stringResource(R.string.about_license))
        Text(
            text = stringResource(R.string.about_license_gpl),
            color = MaterialTheme.colorScheme.onBackground,
            fontWeight = FontWeight.Medium
        )
        Text(
            text = stringResource(R.string.about_license_body),
            color = MaterialTheme.colorScheme.onSurfaceVariant,
            fontSize = 13.sp,
            modifier = Modifier.padding(top = 4.dp)
        )
        InfoLink(
            label = stringResource(R.string.about_web_license),
            url = GPL_URL,
            onClick = { openExternal(context, GPL_URL) }
        )

        Spacer(Modifier.height(10.dp))
        InfoSectionTitle(stringResource(R.string.about_source))
        InfoLink(
            label = stringResource(R.string.about_github),
            url = GITHUB_URL,
            onClick = { openExternal(context, GITHUB_URL) }
        )
        InfoLink(
            label = stringResource(R.string.about_issues),
            url = GITHUB_ISSUES,
            onClick = { openExternal(context, GITHUB_ISSUES) }
        )
        InfoLink(
            label = stringResource(R.string.about_original_project),
            url = ORIGINAL_URL,
            onClick = { openExternal(context, ORIGINAL_URL) }
        )
        Spacer(Modifier.height(20.dp))
    }
}

@Composable
fun ContributorsScreen(onBack: () -> Unit) {
    val context = LocalContext.current
    InfoScaffold(title = stringResource(R.string.contributors), onBack = onBack) {
        Text(
            text = stringResource(R.string.contributors_intro),
            color = MaterialTheme.colorScheme.onBackground,
            fontSize = 14.sp
        )
        Spacer(Modifier.height(14.dp))

        CONTRIBUTOR_GROUPS.forEach { group ->
            Text(
                text = stringResource(group.labelRes),
                color = MaterialTheme.colorScheme.primary,
                fontSize = 12.sp,
                fontWeight = FontWeight.Medium,
                modifier = Modifier.padding(top = 8.dp)
            )
            Text(
                text = group.names,
                color = MaterialTheme.colorScheme.onBackground,
                fontSize = 15.sp
            )
        }

        Spacer(Modifier.height(16.dp))
        Text(
            text = stringResource(R.string.contributors_history_note),
            color = MaterialTheme.colorScheme.onSurfaceVariant,
            fontSize = 12.sp
        )
        InfoLink(
            label = stringResource(R.string.contributors_weblate),
            url = WEBLATE_URL,
            onClick = { openExternal(context, WEBLATE_URL) }
        )
        Spacer(Modifier.height(20.dp))
    }
}

@Composable
private fun InfoScaffold(
    title: String,
    onBack: () -> Unit,
    bottom: (@Composable () -> Unit)? = null,
    content: @Composable ColumnScope.() -> Unit
) {
    BackHandler(onBack = onBack)
    Column(
        modifier = Modifier
            .fillMaxSize()
            .background(MaterialTheme.colorScheme.background)
            .windowInsetsPadding(WindowInsets.safeDrawing)
    ) {
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .padding(horizontal = 8.dp, vertical = 8.dp),
            verticalAlignment = Alignment.CenterVertically
        ) {
            IconButton(onClick = onBack) {
                Icon(
                    imageVector = Icons.AutoMirrored.Filled.ArrowBack,
                    contentDescription = stringResource(R.string.back),
                    tint = MaterialTheme.colorScheme.onBackground
                )
            }
            Text(
                text = title,
                style = MaterialTheme.typography.titleLarge,
                color = MaterialTheme.colorScheme.onBackground,
                modifier = Modifier.weight(1f)
            )
        }
        Column(
            modifier = Modifier
                .weight(1f)
                .verticalScroll(rememberScrollState())
                .padding(horizontal = 20.dp, vertical = 8.dp),
            content = content
        )
        if (bottom != null) {
            Box(
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(horizontal = 20.dp, vertical = 12.dp)
            ) {
                bottom()
            }
        }
    }
}

@Composable
private fun AppHeader() {
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .padding(vertical = 4.dp),
        verticalAlignment = Alignment.CenterVertically
    ) {
        Image(
            painter = painterResource(R.drawable.ic_launcher_logo),
            contentDescription = null,
            modifier = Modifier.size(56.dp)
        )
        Column(modifier = Modifier.padding(start = 12.dp)) {
            Text(
                text = stringResource(R.string.app_name),
                style = MaterialTheme.typography.headlineSmall,
                color = MaterialTheme.colorScheme.onBackground
            )
        }
    }
}

@Composable
private fun InfoSectionTitle(text: String) {
    Text(
        text = text,
        color = MaterialTheme.colorScheme.onSurfaceVariant,
        fontSize = 12.sp,
        fontWeight = FontWeight.Medium,
        modifier = Modifier.padding(top = 8.dp, bottom = 4.dp)
    )
}

@Composable
private fun BulletList(items: List<Int>) {
    items.forEach { textRes ->
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .padding(vertical = 3.dp),
            verticalAlignment = Alignment.Top
        ) {
            Text(
                text = "•",
                color = MaterialTheme.colorScheme.primary,
                fontSize = 14.sp,
                modifier = Modifier.padding(end = 8.dp)
            )
            Text(
                text = stringResource(textRes),
                color = MaterialTheme.colorScheme.onBackground,
                fontSize = 14.sp,
                modifier = Modifier.weight(1f)
            )
        }
    }
}

@Composable
private fun InfoLink(label: String, url: String, onClick: () -> Unit) {
    Column(
        modifier = Modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(10.dp))
            .clickable { onClick() }
            .padding(vertical = 8.dp)
    ) {
        Text(
            text = label,
            color = MaterialTheme.colorScheme.onBackground,
            fontWeight = FontWeight.Medium
        )
        Text(
            text = url,
            color = MaterialTheme.colorScheme.primary,
            fontSize = 12.sp,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
            modifier = Modifier.padding(top = 2.dp)
        )
    }
}

private fun openExternal(context: Context, url: String) {
    try {
        val intent = Intent(Intent.ACTION_VIEW, Uri.parse(url))
        if (context !is Activity)
            intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        context.startActivity(intent)
    } catch (error: Exception) {
        Toast.makeText(context, context.getString(R.string.open_link_failed), Toast.LENGTH_SHORT)
            .show()
    }
}

private const val GPL_URL = "https://www.gnu.org/licenses/gpl-3.0.en.html"
private const val GITHUB_URL = "https://github.com/lutin11/launcher-modular"
private const val GITHUB_ISSUES = "https://github.com/lutin11/launcher-modular/issues"
private const val GITHUB_RELEASES = "https://github.com/lutin11/launcher-modular/releases"
private const val ORIGINAL_URL = "https://github.com/ruditimmermans/launcher-modular"
private const val WEBLATE_URL = "https://hosted.weblate.org/projects/ubports/launcher-modular/"
