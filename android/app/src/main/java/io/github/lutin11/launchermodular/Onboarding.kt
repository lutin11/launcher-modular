package io.github.lutin11.launchermodular

import android.content.Context
import androidx.activity.compose.BackHandler
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawing
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Check
import androidx.compose.material.icons.filled.Notifications
import androidx.compose.material.icons.filled.Search
import androidx.compose.material.icons.filled.Settings
import androidx.compose.material.icons.filled.Star
import androidx.compose.material3.Button
import androidx.compose.material3.Checkbox
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.listSaver
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.PasswordVisualTransformation
import androidx.compose.ui.text.input.VisualTransformation
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp

class OnboardingStore(context: Context) {

    private val preferences =
        context.getSharedPreferences("launcher_onboarding", Context.MODE_PRIVATE)

    fun isCompleted(): Boolean = preferences.getBoolean("completed", false)

    fun complete() {
        preferences.edit().putBoolean("completed", true).apply()
    }
}

private val PageType.needsNextcloud: Boolean
    get() = this == PageType.NOTES ||
        this == PageType.NEXTCLOUD_FOLDERS ||
        this == PageType.NEXTCLOUD_CALENDAR

@Composable
fun OnboardingScreen(
    initialSelected: Set<PageType>,
    initialAccount: NextcloudAccount,
    onFinish: (Set<PageType>, NextcloudAccount?) -> Unit,
    onSkip: () -> Unit
) {
    var step by rememberSaveable { mutableStateOf(0) }
    var selected by rememberSaveable(
        stateSaver = listSaver<Set<PageType>, String>(
            save = { pages -> pages.map { it.key } },
            restore = { keys -> keys.mapNotNull { PageType.fromKey(it) }.toSet() }
        )
    ) { mutableStateOf(initialSelected - PageType.HOME) }
    var url by rememberSaveable { mutableStateOf(initialAccount.url) }
    var user by rememberSaveable { mutableStateOf(initialAccount.user) }
    var password by remember { mutableStateOf(initialAccount.password) }
    var showPassword by remember { mutableStateOf(false) }
    var error by remember { mutableStateOf<String?>(null) }

    val incompleteAccountError = stringResource(R.string.onboarding_incomplete_account)
    val invalidUrlError = stringResource(R.string.onboarding_invalid_url)
    val nextcloudNeeded = selected.any { it.needsNextcloud }

    fun finish() {
        val anyAccountField = url.isNotBlank() || user.isNotBlank() || password.isNotBlank()
        val completeAccount = url.isNotBlank() && user.isNotBlank() && password.isNotBlank()
        if (anyAccountField && !completeAccount) {
            error = incompleteAccountError
            return
        }
        if (completeAccount &&
            !url.trim().startsWith("http://") &&
            !url.trim().startsWith("https://")
        ) {
            error = invalidUrlError
            return
        }
        val account = if (completeAccount)
            NextcloudAccount(
                url = url.trim().trimEnd('/'),
                user = user.trim(),
                password = password
            )
        else
            null
        error = null
        onFinish(selected, account)
    }

    BackHandler {
        if (step > 0) {
            step--
            error = null
        }
    }

    Column(
        modifier = Modifier
            .fillMaxSize()
            .background(MaterialTheme.colorScheme.background)
            .windowInsetsPadding(WindowInsets.safeDrawing)
            .imePadding()
    ) {
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .padding(horizontal = 20.dp, vertical = 12.dp),
            verticalAlignment = Alignment.CenterVertically
        ) {
            Image(
                painter = painterResource(R.drawable.ic_launcher_logo),
                contentDescription = null,
                modifier = Modifier.size(36.dp)
            )
            Text(
                text = stringResource(R.string.app_name),
                style = MaterialTheme.typography.titleMedium,
                color = MaterialTheme.colorScheme.onBackground,
                modifier = Modifier
                    .weight(1f)
                    .padding(start = 10.dp)
            )
            if (step < 2) {
                TextButton(onClick = onSkip) {
                    Text(stringResource(R.string.onboarding_skip))
                }
            }
        }

        Column(
            modifier = Modifier
                .weight(1f)
                .verticalScroll(rememberScrollState())
                .padding(horizontal = 24.dp)
        ) {
            StepDots(step = step)
            Spacer(Modifier.height(20.dp))
            when (step) {
                0 -> WelcomeStep()
                1 -> HomeStep()
                else -> PagesStep(
                    selected = selected,
                    onToggle = { type ->
                        selected = if (type in selected)
                            selected - type
                        else
                            selected + type
                        error = null
                    },
                    showNextcloud = nextcloudNeeded,
                    url = url,
                    user = user,
                    password = password,
                    showPassword = showPassword,
                    onUrlChange = { url = it; error = null },
                    onUserChange = { user = it; error = null },
                    onPasswordChange = { password = it; error = null },
                    onTogglePassword = { showPassword = !showPassword }
                )
            }
            Spacer(Modifier.height(24.dp))
        }

        error?.let {
            Text(
                text = it,
                color = MaterialTheme.colorScheme.error,
                fontSize = 12.sp,
                modifier = Modifier.padding(horizontal = 24.dp, vertical = 4.dp)
            )
        }

        Row(
            modifier = Modifier
                .fillMaxWidth()
                .padding(horizontal = 20.dp, vertical = 12.dp),
            horizontalArrangement = Arrangement.spacedBy(12.dp)
        ) {
            if (step > 0) {
                OutlinedButton(
                    onClick = {
                        step--
                        error = null
                    },
                    modifier = Modifier
                        .weight(1f)
                        .height(48.dp)
                ) {
                    Text(stringResource(R.string.onboarding_back))
                }
            }
            Button(
                onClick = {
                    if (step < 2) {
                        step++
                        error = null
                    } else {
                        finish()
                    }
                },
                modifier = Modifier
                    .weight(1f)
                    .height(48.dp)
            ) {
                if (step < 2) {
                    Text(stringResource(R.string.onboarding_next))
                } else {
                    Icon(
                        imageVector = Icons.Default.Check,
                        contentDescription = null,
                        modifier = Modifier.size(18.dp)
                    )
                    Spacer(Modifier.size(8.dp))
                    Text(stringResource(R.string.onboarding_finish))
                }
            }
        }
    }
}

@Composable
private fun StepDots(step: Int) {
    Row(
        modifier = Modifier.padding(top = 8.dp),
        horizontalArrangement = Arrangement.spacedBy(6.dp)
    ) {
        repeat(3) { index ->
            Box(
                modifier = Modifier
                    .size(6.dp)
                    .clip(CircleShape)
                    .background(
                        if (index == step)
                            MaterialTheme.colorScheme.primary
                        else
                            MaterialTheme.colorScheme.outline.copy(alpha = 0.4f)
                    )
            )
        }
    }
}

@Composable
private fun WelcomeStep() {
    Text(
        text = stringResource(R.string.onboarding_welcome_title),
        style = MaterialTheme.typography.headlineMedium,
        color = MaterialTheme.colorScheme.onBackground
    )
    Spacer(Modifier.height(8.dp))
    Text(
        text = stringResource(R.string.onboarding_welcome_body),
        color = MaterialTheme.colorScheme.onSurfaceVariant,
        fontSize = 14.sp
    )
    Spacer(Modifier.height(20.dp))
    ConceptRow(
        title = stringResource(R.string.onboarding_concept_pages_title),
        body = stringResource(R.string.onboarding_concept_pages_body),
        iconRes = R.drawable.ic_page_home
    )
    ConceptRow(
        title = stringResource(R.string.onboarding_concept_widgets_title),
        body = stringResource(R.string.onboarding_concept_widgets_body),
        icon = Icons.Default.Notifications
    )
    ConceptRow(
        title = stringResource(R.string.onboarding_concept_nextcloud_title),
        body = stringResource(R.string.onboarding_concept_nextcloud_body),
        iconRes = R.drawable.ic_page_nextcloud_folders
    )
}

@Composable
private fun HomeStep() {
    Text(
        text = stringResource(R.string.onboarding_home_title),
        style = MaterialTheme.typography.headlineMedium,
        color = MaterialTheme.colorScheme.onBackground
    )
    Spacer(Modifier.height(8.dp))
    Text(
        text = stringResource(R.string.onboarding_home_body),
        color = MaterialTheme.colorScheme.onSurfaceVariant,
        fontSize = 14.sp
    )
    Spacer(Modifier.height(20.dp))
    FeatureRow(
        title = stringResource(R.string.onboarding_home_search_title),
        body = stringResource(R.string.onboarding_home_search_body),
        icon = Icons.Default.Search
    )
    FeatureRow(
        title = stringResource(R.string.onboarding_home_widgets_title),
        body = stringResource(R.string.onboarding_home_widgets_body),
        icon = Icons.Default.Notifications
    )
    FeatureRow(
        title = stringResource(R.string.onboarding_home_favorites_title),
        body = stringResource(R.string.onboarding_home_favorites_body),
        icon = Icons.Default.Star
    )
    FeatureRow(
        title = stringResource(R.string.onboarding_home_wallpaper_title),
        body = stringResource(R.string.onboarding_home_wallpaper_body),
        icon = Icons.Default.Settings
    )
}

@Composable
private fun PagesStep(
    selected: Set<PageType>,
    onToggle: (PageType) -> Unit,
    showNextcloud: Boolean,
    url: String,
    user: String,
    password: String,
    showPassword: Boolean,
    onUrlChange: (String) -> Unit,
    onUserChange: (String) -> Unit,
    onPasswordChange: (String) -> Unit,
    onTogglePassword: () -> Unit
) {
    Text(
        text = stringResource(R.string.onboarding_pages_title),
        style = MaterialTheme.typography.headlineMedium,
        color = MaterialTheme.colorScheme.onBackground
    )
    Spacer(Modifier.height(8.dp))
    Text(
        text = stringResource(R.string.onboarding_pages_body),
        color = MaterialTheme.colorScheme.onSurfaceVariant,
        fontSize = 14.sp
    )
    Spacer(Modifier.height(12.dp))

    HomeSelectionRow()
    PageType.values().filter { it != PageType.HOME }.forEach { type ->
        PageSelectionRow(
            type = type,
            selected = type in selected,
            onToggle = { onToggle(type) }
        )
    }

    if (showNextcloud) {
        Spacer(Modifier.height(20.dp))
        Text(
            text = stringResource(R.string.onboarding_nextcloud_optional),
            style = MaterialTheme.typography.titleMedium,
            color = MaterialTheme.colorScheme.onBackground
        )
        Spacer(Modifier.height(4.dp))
        Text(
            text = stringResource(R.string.onboarding_nextcloud_body),
            color = MaterialTheme.colorScheme.onSurfaceVariant,
            fontSize = 13.sp
        )
        Spacer(Modifier.height(10.dp))
        OutlinedTextField(
            value = url,
            onValueChange = onUrlChange,
            label = { Text(stringResource(R.string.nextcloud_url)) },
            singleLine = true,
            modifier = Modifier.fillMaxWidth()
        )
        Spacer(Modifier.height(8.dp))
        OutlinedTextField(
            value = user,
            onValueChange = onUserChange,
            label = { Text(stringResource(R.string.nextcloud_user)) },
            singleLine = true,
            modifier = Modifier.fillMaxWidth()
        )
        Spacer(Modifier.height(8.dp))
        OutlinedTextField(
            value = password,
            onValueChange = onPasswordChange,
            label = { Text(stringResource(R.string.nextcloud_password)) },
            singleLine = true,
            visualTransformation = if (showPassword)
                VisualTransformation.None
            else
                PasswordVisualTransformation(),
            trailingIcon = {
                TextButton(onClick = onTogglePassword) {
                    Text(
                        stringResource(
                            if (showPassword)
                                R.string.hide_password
                            else
                                R.string.show_password
                        )
                    )
                }
            },
            modifier = Modifier.fillMaxWidth()
        )
        if (PageType.NEXTCLOUD_CALENDAR in selected) {
            Spacer(Modifier.height(8.dp))
            Text(
                text = stringResource(R.string.onboarding_nextcloud_calendar_hint),
                color = MaterialTheme.colorScheme.onSurfaceVariant,
                fontSize = 12.sp
            )
        }
    }
}

@Composable
private fun HomeSelectionRow() {
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .padding(vertical = 6.dp),
        verticalAlignment = Alignment.CenterVertically
    ) {
        Checkbox(checked = true, onCheckedChange = null, enabled = false)
        Icon(
            painter = painterResource(pageIconRes(PageType.HOME)),
            contentDescription = null,
            tint = MaterialTheme.colorScheme.primary,
            modifier = Modifier.size(22.dp)
        )
        Column(
            modifier = Modifier
                .weight(1f)
                .padding(start = 10.dp)
        ) {
            Text(
                text = pageTypeLabel(PageType.HOME),
                color = MaterialTheme.colorScheme.onBackground,
                fontWeight = FontWeight.Medium
            )
            Text(
                text = stringResource(R.string.onboarding_home_always),
                color = MaterialTheme.colorScheme.onSurfaceVariant,
                fontSize = 12.sp
            )
        }
    }
}

@Composable
private fun PageSelectionRow(
    type: PageType,
    selected: Boolean,
    onToggle: () -> Unit
) {
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(10.dp))
            .clickable { onToggle() }
            .padding(vertical = 6.dp),
        verticalAlignment = Alignment.CenterVertically
    ) {
        Checkbox(checked = selected, onCheckedChange = { onToggle() })
        Icon(
            painter = painterResource(pageIconRes(type)),
            contentDescription = null,
            tint = if (selected)
                MaterialTheme.colorScheme.primary
            else
                MaterialTheme.colorScheme.onSurfaceVariant,
            modifier = Modifier.size(22.dp)
        )
        Column(
            modifier = Modifier
                .weight(1f)
                .padding(start = 10.dp)
        ) {
            Text(
                text = pageTypeLabel(type),
                color = MaterialTheme.colorScheme.onBackground,
                fontWeight = FontWeight.Medium
            )
            Text(
                text = pageDescription(type),
                color = MaterialTheme.colorScheme.onSurfaceVariant,
                fontSize = 12.sp
            )
        }
    }
}

@Composable
private fun pageDescription(type: PageType): String = stringResource(
    when (type) {
        PageType.HOME -> R.string.onboarding_home_always
        PageType.CLOCK -> R.string.onboarding_page_clock
        PageType.NOTES -> R.string.onboarding_page_notes
        PageType.NEXTCLOUD_FOLDERS -> R.string.onboarding_page_nextcloud_folders
        PageType.TODO -> R.string.onboarding_page_todo
        PageType.CALENDAR -> R.string.onboarding_page_calendar
        PageType.VIDEOS -> R.string.onboarding_page_videos
        PageType.PICTURE -> R.string.onboarding_page_picture
        PageType.MUSIC -> R.string.onboarding_page_music
        PageType.RSS -> R.string.onboarding_page_rss
        PageType.FOLDERS -> R.string.onboarding_page_folders
        PageType.NEXTCLOUD_CALENDAR -> R.string.onboarding_page_nextcloud_calendar
        PageType.TV_GUIDE -> R.string.onboarding_page_tv_guide
        PageType.KODI -> R.string.onboarding_page_kodi
        PageType.TVHEADEND -> R.string.onboarding_page_tvheadend
    }
)

@Composable
private fun ConceptRow(
    title: String,
    body: String,
    icon: ImageVector? = null,
    iconRes: Int? = null
) {
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .padding(vertical = 8.dp),
        verticalAlignment = Alignment.Top
    ) {
        FeatureIcon(icon = icon, iconRes = iconRes)
        Column(
            modifier = Modifier
                .weight(1f)
                .padding(start = 12.dp)
        ) {
            Text(
                text = title,
                color = MaterialTheme.colorScheme.onBackground,
                fontWeight = FontWeight.Medium
            )
            Spacer(Modifier.height(2.dp))
            Text(
                text = body,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
                fontSize = 13.sp
            )
        }
    }
}

@Composable
private fun FeatureRow(
    title: String,
    body: String,
    icon: ImageVector? = null,
    iconRes: Int? = null
) {
    ConceptRow(title = title, body = body, icon = icon, iconRes = iconRes)
}

@Composable
private fun FeatureIcon(icon: ImageVector?, iconRes: Int?) {
    Box(
        modifier = Modifier
            .size(38.dp)
            .clip(CircleShape)
            .background(MaterialTheme.colorScheme.primary.copy(alpha = 0.12f)),
        contentAlignment = Alignment.Center
    ) {
        when {
            iconRes != null -> Icon(
                painter = painterResource(iconRes),
                contentDescription = null,
                tint = MaterialTheme.colorScheme.primary,
                modifier = Modifier.size(21.dp)
            )
            icon != null -> Icon(
                imageVector = icon,
                contentDescription = null,
                tint = MaterialTheme.colorScheme.primary,
                modifier = Modifier.size(21.dp)
            )
        }
    }
}
