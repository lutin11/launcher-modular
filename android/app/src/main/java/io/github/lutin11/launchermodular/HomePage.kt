package io.github.lutin11.launchermodular

import android.Manifest
import android.graphics.BitmapFactory
import android.content.ActivityNotFoundException
import android.content.Context
import android.content.Intent
import android.content.res.Configuration
import android.net.Uri
import androidx.activity.compose.BackHandler
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.Image
import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.tween
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.collectIsFocusedAsState
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.IntrinsicSize
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material.icons.filled.Check
import androidx.compose.material.icons.filled.Close
import androidx.compose.material.icons.filled.Email
import androidx.compose.material.icons.filled.Info
import androidx.compose.material.icons.filled.Notifications
import androidx.compose.material.icons.filled.Person
import androidx.compose.material.icons.filled.Phone
import androidx.compose.material.icons.filled.Refresh
import androidx.compose.material.icons.filled.Search
import androidx.compose.material.icons.filled.Settings
import androidx.compose.material.icons.filled.Star
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Button
import androidx.compose.material3.Checkbox
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.RadioButton
import androidx.compose.material3.Slider
import androidx.compose.material3.Surface
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.produceState
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.LifecycleEventObserver
import androidx.lifecycle.compose.LocalLifecycleOwner
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.rotate
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusProperties
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.focus.onFocusChanged
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.withContext
import kotlin.math.roundToInt
import java.net.URLEncoder
import java.time.LocalDateTime
import java.time.format.DateTimeFormatter
import java.time.format.FormatStyle
import java.util.Locale

private val BACKGROUND_COLORS = listOf(
    0xFF111111.toInt(),
    0xFF000000.toInt(),
    0xFF1B2A41.toInt(),
    0xFF263238.toInt(),
    0xFF2E1F3A.toInt(),
    0xFF143D2B.toInt(),
    0xFF3A1F1F.toInt(),
    0xFF4A3B2A.toInt(),
    0xFFE95420.toInt(),
    0xFFECEFF1.toInt()
)

@Composable
fun HomePage(
    homeViewModel: HomeViewModel,
    apps: List<AppEntry>,
    onOpenSettings: () -> Unit,
    onRequestPermissions: (Array<String>) -> Unit
) {
    val context = LocalContext.current
    val settings by homeViewModel.settings.collectAsState()
    val weather by homeViewModel.weather.collectAsState()
    val weatherUnavailable by homeViewModel.weatherUnavailable.collectAsState()
    val summaries by homeViewModel.summaries.collectAsState()
    val favoriteContacts by homeViewModel.favoriteContacts.collectAsState()
    val notifications by NotificationFeed.items.collectAsState()
    LaunchedEffect(Unit) { NotificationFeed.ensureLoaded(context) }

    var query by rememberSaveable { mutableStateOf("") }
    var contactResults by remember { mutableStateOf<List<ContactEntry>>(emptyList()) }
    val searchInteraction = remember { MutableInteractionSource() }
    val searchFocused by searchInteraction.collectIsFocusedAsState()
    val searchFocusRequester = remember { FocusRequester() }
    var searchActive by remember { mutableStateOf(false) }

    LaunchedEffect(searchActive) {
        if (searchActive)
            runCatching { searchFocusRequester.requestFocus() }
    }

    LaunchedEffect(query) {
        if (query.length >= 2 && context.hasPermission(Manifest.permission.READ_CONTACTS)) {
            delay(250)
            contactResults = homeViewModel.searchContacts(query)
        } else {
            contactResults = emptyList()
        }
    }

    val matchingApps = remember(apps, query) {
        if (query.isBlank()) emptyList()
        else apps.filter { it.label.contains(query, ignoreCase = true) }.take(6)
    }
    val calculation = remember(query) { Calculator.evaluate(query) }

    Column(modifier = Modifier.fillMaxSize()) {
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .padding(horizontal = 12.dp, vertical = 4.dp),
            verticalAlignment = Alignment.CenterVertically
        ) {
            Box(
                modifier = Modifier
                    .weight(1f)
                    .height(44.dp)
            ) {
                Surface(
                    color = MaterialTheme.colorScheme.surface,
                    shape = RoundedCornerShape(22.dp),
                    border = BorderStroke(
                        1.dp,
                        if (searchFocused) MaterialTheme.colorScheme.primary
                        else MaterialTheme.colorScheme.outline
                    ),
                    modifier = Modifier.fillMaxSize()
                ) {
                    Row(
                        modifier = Modifier
                            .fillMaxSize()
                            .padding(horizontal = 12.dp),
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(8.dp)
                    ) {
                    Icon(
                        imageVector = Icons.Default.Search,
                        contentDescription = null,
                        tint = MaterialTheme.colorScheme.onSurfaceVariant,
                        modifier = Modifier.size(20.dp)
                    )
                        BasicTextField(
                            value = query,
                            onValueChange = { query = it },
                            modifier = Modifier
                                .weight(1f)
                                .focusRequester(searchFocusRequester)
                                .focusProperties { canFocus = searchActive }
                                .onFocusChanged {
                                    if (!it.isFocused)
                                        searchActive = false
                                },
                            singleLine = true,
                            textStyle = MaterialTheme.typography.bodyLarge.copy(
                                color = MaterialTheme.colorScheme.onSurface
                            ),
                            cursorBrush = SolidColor(MaterialTheme.colorScheme.primary),
                            interactionSource = searchInteraction,
                            decorationBox = { innerTextField ->
                                Box(contentAlignment = Alignment.CenterStart) {
                                    if (query.isEmpty()) {
                                        Text(
                                            text = stringResource(R.string.home_search_hint),
                                            color = MaterialTheme.colorScheme.onSurfaceVariant,
                                            maxLines = 1,
                                            overflow = TextOverflow.Ellipsis
                                        )
                                    }
                                    innerTextField()
                                }
                            }
                        )
                        if (query.isNotEmpty()) {
                            Box(
                                modifier = Modifier
                                    .size(24.dp)
                                    .clip(CircleShape)
                                    .clickable { query = "" },
                                contentAlignment = Alignment.Center
                            ) {
                                Icon(
                                    imageVector = Icons.Default.Close,
                                    contentDescription = null,
                                    tint = MaterialTheme.colorScheme.onSurfaceVariant,
                                    modifier = Modifier.size(18.dp)
                                )
                            }
                        }
                    }
                }
                if (!searchActive) {
                    Box(
                        modifier = Modifier
                            .matchParentSize()
                            .clip(RoundedCornerShape(22.dp))
                            .clickable { searchActive = true }
                    )
                }
            }
            IconButton(onClick = onOpenSettings, modifier = Modifier.padding(start = 4.dp)) {
                Icon(
                    imageVector = Icons.Default.Settings,
                    contentDescription = stringResource(R.string.home_settings),
                    tint = MaterialTheme.colorScheme.onBackground
                )
            }
        }

        if (query.isBlank()) {
            HomeContent(
                settings = settings,
                weather = weather,
                weatherUnavailable = weatherUnavailable,
                summaries = summaries,
                notifications = notifications,
                favoriteContacts = favoriteContacts,
                apps = apps,
                onOpenSettings = onOpenSettings,
                onRequestPermissions = onRequestPermissions,
                onToggleClock = {
                    homeViewModel.updateSettings(
                        settings.copy(analogClock = !settings.analogClock),
                        refresh = false
                    )
                }
            )
        } else {
            HomeSearchResults(
                query = query,
                apps = matchingApps,
                contacts = contactResults,
                contactsPermission = context.hasPermission(Manifest.permission.READ_CONTACTS),
                searchEngine = settings.searchEngine,
                calculation = calculation,
                onRequestContacts = {
                    onRequestPermissions(arrayOf(Manifest.permission.READ_CONTACTS))
                }
            )
        }
    }
}

@Composable
private fun HomeSearchResults(
    query: String,
    apps: List<AppEntry>,
    contacts: List<ContactEntry>,
    contactsPermission: Boolean,
    searchEngine: String,
    calculation: Double?,
    onRequestContacts: () -> Unit
) {
    val context = LocalContext.current
    LazyColumn(
        modifier = Modifier.fillMaxSize(),
        contentPadding = PaddingValues(horizontal = 12.dp, vertical = 8.dp),
        verticalArrangement = Arrangement.spacedBy(4.dp)
    ) {
        if (calculation != null) {
            item {
                CalculatorResultRow(
                    expression = query,
                    result = Calculator.format(calculation)
                )
            }
        }
        item {
            SearchActionRow(
                title = stringResource(R.string.web_search) + " “" + query + "”",
                icon = Icons.Default.Search
            ) {
                openWebSearch(context, query, searchEngine)
            }
        }
        if (apps.isNotEmpty()) {
            item { SearchSectionTitle(stringResource(R.string.applications)) }
            items(count = apps.size, key = { "app-${apps[it].packageName}" }) { index ->
                val app = apps[index]
                SearchAppRow(app) { launchApp(context, app.packageName) }
            }
        }
        if (contactsPermission) {
            if (contacts.isNotEmpty()) {
                item { SearchSectionTitle(stringResource(R.string.contacts)) }
                items(count = contacts.size, key = { "contact-${contacts[it].number}" }) { index ->
                    val contact = contacts[index]
                    SearchContactRow(contact) { dial(context, contact.number) }
                }
            }
        } else {
            item {
                TextButton(onClick = onRequestContacts) {
                    Text(stringResource(R.string.allow_contacts))
                }
            }
        }
    }
}

@Composable
private fun SearchSectionTitle(text: String) {
    Text(
        text = text,
        color = MaterialTheme.colorScheme.onSurfaceVariant,
        fontSize = 12.sp,
        fontWeight = FontWeight.Medium,
        modifier = Modifier.padding(top = 8.dp, bottom = 2.dp)
    )
}

@Composable
private fun SearchActionRow(
    title: String,
    icon: androidx.compose.ui.graphics.vector.ImageVector,
    onClick: () -> Unit
) {
    Surface(
        color = MaterialTheme.colorScheme.surface,
        shape = RoundedCornerShape(12.dp),
        modifier = Modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(12.dp))
            .clickable { onClick() }
    ) {
        Row(
            modifier = Modifier.padding(horizontal = 16.dp, vertical = 12.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(12.dp)
        ) {
            Icon(icon, contentDescription = null, tint = MaterialTheme.colorScheme.onSurfaceVariant)
            Text(text = title, color = MaterialTheme.colorScheme.onSurface)
        }
    }
}

@Composable
private fun CalculatorResultRow(expression: String, result: String) {
    Surface(
        color = MaterialTheme.colorScheme.surface,
        shape = RoundedCornerShape(12.dp),
        modifier = Modifier.fillMaxWidth()
    ) {
        Row(
            modifier = Modifier.padding(horizontal = 16.dp, vertical = 12.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(12.dp)
        ) {
            Box(
                modifier = Modifier
                    .size(28.dp)
                    .clip(CircleShape)
                    .background(MaterialTheme.colorScheme.primary),
                contentAlignment = Alignment.Center
            ) {
                Text(
                    text = "=",
                    color = MaterialTheme.colorScheme.onPrimary,
                    fontWeight = FontWeight.Bold
                )
            }
            Text(
                text = expression + " = " + result,
                color = MaterialTheme.colorScheme.onSurface,
                fontSize = 16.sp
            )
        }
    }
}

@Composable
private fun SearchAppRow(app: AppEntry, onClick: () -> Unit) {
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(12.dp))
            .clickable { onClick() }
            .padding(horizontal = 12.dp, vertical = 8.dp),
        verticalAlignment = Alignment.CenterVertically
    ) {
        Image(
            bitmap = app.icon,
            contentDescription = null,
            modifier = Modifier.size(40.dp).clip(RoundedCornerShape(10.dp))
        )
        Text(
            text = app.label,
            color = MaterialTheme.colorScheme.onBackground,
            modifier = Modifier.padding(start = 12.dp),
            maxLines = 1,
            overflow = TextOverflow.Ellipsis
        )
    }
}

@Composable
private fun SearchContactRow(contact: ContactEntry, onClick: () -> Unit) {
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(12.dp))
            .clickable { onClick() }
            .padding(horizontal = 12.dp, vertical = 8.dp),
        verticalAlignment = Alignment.CenterVertically
    ) {
        ContactAvatar(contact, size = 40)
        Column(modifier = Modifier.padding(start = 12.dp)) {
            Text(
                text = contact.name,
                color = MaterialTheme.colorScheme.onBackground,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis
            )
            Text(
                text = contact.number,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
                fontSize = 12.sp
            )
        }
    }
}

@Composable
private fun HomeContent(
    settings: HomeSettings,
    weather: WeatherInfo?,
    weatherUnavailable: Boolean,
    summaries: HomeSummaries,
    notifications: List<NotificationEntry>,
    favoriteContacts: List<ContactEntry>,
    apps: List<AppEntry>,
    onOpenSettings: () -> Unit,
    onRequestPermissions: (Array<String>) -> Unit,
    onToggleClock: () -> Unit
) {
    val context = LocalContext.current
    var now by remember { mutableStateOf(LocalDateTime.now()) }
    LaunchedEffect(Unit) {
        while (true) {
            delay(1000)
            now = LocalDateTime.now()
        }
    }
    val favoriteApps = remember(apps, settings.favoriteApps) {
        apps.filter { it.packageName in settings.favoriteApps }
    }
    var weatherExpanded by rememberSaveable { mutableStateOf(false) }
    var flippedContact by remember { mutableStateOf<String?>(null) }
    LaunchedEffect(flippedContact) {
        if (flippedContact != null) {
            delay(2500)
            flippedContact = null
        }
    }

    Column(
        modifier = Modifier
            .fillMaxSize()
            .verticalScroll(rememberScrollState())
            .padding(horizontal = 16.dp, vertical = 8.dp),
        verticalArrangement = Arrangement.spacedBy(12.dp)
    ) {
        if (settings.showClock && settings.showWeather) {
            Row(
                modifier = Modifier.fillMaxWidth(),
                horizontalArrangement = Arrangement.spacedBy(12.dp),
                verticalAlignment = if (weatherExpanded)
                    Alignment.Top
                else
                    Alignment.CenterVertically
            ) {
                ClockWidget(
                    modifier = Modifier.weight(1f),
                    analog = settings.analogClock,
                    now = now,
                    onToggle = onToggleClock
                )
                WeatherCard(
                    modifier = Modifier.weight(1f),
                    settings = settings,
                    weather = weather,
                    unavailable = weatherUnavailable,
                    expanded = weatherExpanded,
                    onToggle = { weatherExpanded = !weatherExpanded },
                    onOpenSettings = onOpenSettings
                )
            }
        } else {
            if (settings.showClock) {
                ClockWidget(
                    modifier = Modifier.fillMaxWidth(),
                    analog = settings.analogClock,
                    now = now,
                    onToggle = onToggleClock
                )
            }
            if (settings.showWeather) {
                WeatherCard(
                    modifier = Modifier.fillMaxWidth(),
                    settings = settings,
                    weather = weather,
                    unavailable = weatherUnavailable,
                    expanded = weatherExpanded,
                    onToggle = { weatherExpanded = !weatherExpanded },
                    onOpenSettings = onOpenSettings
                )
            }
        }

        if (settings.showAlarms || settings.showCalls || settings.showMessages || settings.showCalendar) {
            Row(
                modifier = Modifier.fillMaxWidth(),
                horizontalArrangement = Arrangement.spacedBy(12.dp),
                verticalAlignment = Alignment.Top
            ) {
                Column(
                    modifier = Modifier.weight(1f),
                    verticalArrangement = Arrangement.spacedBy(14.dp)
                ) {
                    if (settings.showAlarms) {
                        WidgetSection(
                            title = stringResource(R.string.next_alarm),
                            icon = Icons.Default.Notifications,
                            onClick = { openAlarmSettings(context) }
                        ) {
                            if (summaries.alarms.isEmpty()) {
                                EmptyWidgetText(stringResource(R.string.no_alarm))
                            } else {
                                summaries.alarms.forEach { alarm ->
                                    Text(
                                        text = alarm.title,
                                        color = MaterialTheme.colorScheme.onBackground,
                                        fontSize = 12.sp
                                    )
                                }
                            }
                        }
                    }
                    if (settings.showCalls) {
                        WidgetSection(
                            title = stringResource(R.string.last_calls),
                            icon = Icons.Default.Phone
                        ) {
                            if (!context.hasPermission(Manifest.permission.READ_CALL_LOG)) {
                                InlinePermission(
                                    text = stringResource(R.string.call_log_permission),
                                    onGrant = {
                                        onRequestPermissions(arrayOf(Manifest.permission.READ_CALL_LOG))
                                    }
                                )
                            } else if (summaries.calls.isEmpty()) {
                                EmptyWidgetText(stringResource(R.string.no_recent_calls))
                            } else {
                                summaries.calls.forEach { call -> WidgetEntry(call) }
                            }
                        }
                    }
                    if (settings.showMessages) {
                        WidgetSection(
                            title = stringResource(R.string.last_messages),
                            icon = Icons.Default.Email
                        ) {
                            if (!context.hasPermission(Manifest.permission.READ_SMS)) {
                                InlinePermission(
                                    text = stringResource(R.string.sms_permission),
                                    onGrant = {
                                        onRequestPermissions(arrayOf(Manifest.permission.READ_SMS))
                                    }
                                )
                            } else if (summaries.messages.isEmpty()) {
                                EmptyWidgetText(stringResource(R.string.no_recent_messages))
                            } else {
                                summaries.messages.forEach { message -> WidgetEntry(message) }
                            }
                        }
                    }
                }

                Column(
                    modifier = Modifier.weight(1f),
                    verticalArrangement = Arrangement.spacedBy(14.dp)
                ) {
                    if (settings.showCalendar) {
                        WidgetSection(
                            title = stringResource(R.string.events),
                            icon = Icons.Default.Info
                        ) {
                            if (!context.hasPermission(Manifest.permission.READ_CALENDAR)) {
                                InlinePermission(
                                    text = stringResource(R.string.calendar_permission),
                                    onGrant = {
                                        onRequestPermissions(arrayOf(Manifest.permission.READ_CALENDAR))
                                    }
                                )
                            } else if (summaries.events.isEmpty()) {
                                EmptyWidgetText(stringResource(R.string.no_events))
                            } else {
                                summaries.events.forEach { event -> EventWidgetEntry(event) }
                            }
                        }
                    }
                    if (settings.showNotifications) {
                        WidgetSection(
                            title = stringResource(R.string.notifications),
                            icon = Icons.Default.Notifications
                        ) {
                            if (!NotificationFeed.isAccessGranted(context)) {
                                InlinePermission(
                                    text = stringResource(R.string.notifications_permission),
                                    onGrant = { NotificationFeed.openSettings(context) }
                                )
                            } else if (notifications.isEmpty()) {
                                EmptyWidgetText(stringResource(R.string.no_notifications))
                            } else {
                                notifications
                                    .take(settings.itemsPerWidget)
                                    .forEach { entry -> NotificationWidgetEntry(entry) }
                            }
                        }
                    }
                }
            }
        }

        if (settings.showFavoriteContacts) {
            SectionTitle(stringResource(R.string.favorite_contacts))
            if (!context.hasPermission(Manifest.permission.READ_CONTACTS)) {
                PermissionRow(
                    text = stringResource(R.string.contacts_permission),
                    onGrant = {
                        onRequestPermissions(arrayOf(Manifest.permission.READ_CONTACTS))
                    }
                )
            } else if (favoriteContacts.isEmpty()) {
                Text(
                    text = stringResource(R.string.no_favorite_contacts),
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                    fontSize = 13.sp
                )
            } else {
                Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .horizontalScroll(rememberScrollState()),
                    horizontalArrangement = Arrangement.spacedBy(16.dp)
                ) {
                    favoriteContacts.forEach { contact ->
                        ContactFlipTile(
                            contact = contact,
                            flipped = flippedContact == contact.number,
                            onToggle = {
                                flippedContact =
                                    if (flippedContact == contact.number) null
                                    else contact.number
                            },
                            onCall = {
                                flippedContact = null
                                dial(context, contact.number)
                            },
                            onMessage = {
                                flippedContact = null
                                message(context, contact.number)
                            }
                        )
                    }
                }
            }
        }

        if (settings.showFavoriteApps) {
            Row(
                modifier = Modifier.fillMaxWidth(),
                verticalAlignment = Alignment.CenterVertically
            ) {
                SectionTitle(stringResource(R.string.favorite_apps), Modifier.weight(1f))
                TextButton(onClick = onOpenSettings) {
                    Text(stringResource(R.string.edit))
                }
            }
            if (favoriteApps.isEmpty()) {
                Text(
                    text = stringResource(R.string.no_favorite_apps),
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                    fontSize = 13.sp
                )
            } else {
                Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .horizontalScroll(rememberScrollState()),
                    horizontalArrangement = Arrangement.spacedBy(16.dp)
                ) {
                    favoriteApps.forEach { app ->
                        Column(
                            horizontalAlignment = Alignment.CenterHorizontally,
                            modifier = Modifier
                                .clip(RoundedCornerShape(12.dp))
                                .clickable { launchApp(context, app.packageName) }
                                .padding(4.dp)
                        ) {
                            Image(
                                bitmap = app.icon,
                                contentDescription = app.label,
                                modifier = Modifier.size(48.dp).clip(RoundedCornerShape(12.dp)),
                                contentScale = ContentScale.Fit
                            )
                            Text(
                                text = app.label,
                                color = MaterialTheme.colorScheme.onBackground,
                                fontSize = 12.sp,
                                maxLines = 1,
                                overflow = TextOverflow.Ellipsis,
                                modifier = Modifier.width(64.dp)
                            )
                        }
                    }
                }
            }
        }

        if (settings.showAllApps && apps.isNotEmpty()) {
            SectionTitle(stringResource(R.string.all_applications))
            apps.chunked(4).forEach { rowApps ->
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.spacedBy(4.dp)
                ) {
                    rowApps.forEach { app ->
                        HomeAppTile(app = app, modifier = Modifier.weight(1f))
                    }
                    repeat(4 - rowApps.size) {
                        Spacer(Modifier.weight(1f))
                    }
                }
            }
        }

        Spacer(Modifier.height(16.dp))
    }
}

@OptIn(ExperimentalFoundationApi::class)
@Composable
private fun HomeAppTile(app: AppEntry, modifier: Modifier = Modifier) {
    val context = LocalContext.current
    Column(
        modifier = modifier
            .clip(RoundedCornerShape(12.dp))
            .combinedClickable(
                onClick = { launchApp(context, app.packageName) },
                onLongClick = { openAppInfo(context, app.packageName) }
            )
            .padding(vertical = 6.dp, horizontal = 2.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(4.dp)
    ) {
        Image(
            bitmap = app.icon,
            contentDescription = app.label,
            modifier = Modifier
                .size(52.dp)
                .clip(RoundedCornerShape(14.dp)),
            contentScale = ContentScale.Fit
        )
        Text(
            text = app.label,
            color = MaterialTheme.colorScheme.onBackground,
            fontSize = 11.sp,
            lineHeight = 13.sp,
            maxLines = 2,
            overflow = TextOverflow.Ellipsis,
            textAlign = TextAlign.Center,
            modifier = Modifier.fillMaxWidth()
        )
    }
}

@Composable
private fun SectionTitle(text: String, modifier: Modifier = Modifier) {
    Text(
        text = text,
        color = MaterialTheme.colorScheme.onSurfaceVariant,
        fontSize = 12.sp,
        fontWeight = FontWeight.Medium,
        modifier = modifier.padding(top = 4.dp)
    )
}

@Composable
private fun ClockWidget(
    modifier: Modifier,
    analog: Boolean,
    now: LocalDateTime,
    onToggle: () -> Unit
) {
    val time = DateTimeFormatter.ofLocalizedTime(FormatStyle.SHORT).format(now)
    val date = DateTimeFormatter.ofLocalizedDate(FormatStyle.FULL).format(now)
    Column(
        modifier = modifier
            .clip(RoundedCornerShape(16.dp))
            .clickable { onToggle() }
            .padding(8.dp),
        horizontalAlignment = Alignment.CenterHorizontally
    ) {
        if (analog) {
            // A square filling the widget works in portrait, but in landscape
            // the home row is as wide as the screen: the dial then became
            // taller than the screen. Cap it to a share of the screen height
            // there so it stays a widget instead of a full-screen circle.
            val configuration = LocalConfiguration.current
            val maxDiameter = (configuration.screenHeightDp * 0.45f).dp
            BoxWithConstraints(
                modifier = Modifier.fillMaxWidth(),
                contentAlignment = Alignment.Center
            ) {
                val diameter =
                    if (configuration.orientation == Configuration.ORIENTATION_LANDSCAPE)
                        minOf(maxWidth, maxDiameter)
                    else
                        maxWidth
                Box(
                    modifier = Modifier
                        .size(diameter)
                        .padding(6.dp)
                ) {
                    AnalogClock(now)
                }
            }
        } else {
            Text(
                text = time,
                fontSize = 40.sp,
                fontWeight = FontWeight.Light,
                color = MaterialTheme.colorScheme.onBackground
            )
        }
        Text(
            text = date,
            fontSize = 11.sp,
            color = MaterialTheme.colorScheme.onSurfaceVariant,
            textAlign = androidx.compose.ui.text.style.TextAlign.Center,
            maxLines = 2,
            overflow = TextOverflow.Ellipsis
        )
    }
}

@Composable
private fun AnalogClock(now: LocalDateTime) {
    val hands = MaterialTheme.colorScheme.onBackground
    val accent = MaterialTheme.colorScheme.primary
    val ring = MaterialTheme.colorScheme.onSurfaceVariant
    Canvas(modifier = Modifier.fillMaxSize()) {
        val radius = size.minDimension / 2f - 2.dp.toPx()
        val center = Offset(size.width / 2f, size.height / 2f)
        drawCircle(
            color = ring,
            radius = radius,
            center = center,
            style = Stroke(width = 1.5.dp.toPx())
        )
        val hourAngle = ((now.hour % 12) + now.minute / 60f) * 30f
        val minuteAngle = (now.minute + now.second / 60f) * 6f
        val secondAngle = now.second * 6f
        rotate(hourAngle, pivot = center) {
            drawLine(
                color = hands,
                start = center,
                end = Offset(center.x, center.y - radius * 0.48f),
                strokeWidth = 5.dp.toPx(),
                cap = StrokeCap.Round
            )
        }
        rotate(minuteAngle, pivot = center) {
            drawLine(
                color = hands,
                start = center,
                end = Offset(center.x, center.y - radius * 0.72f),
                strokeWidth = 3.dp.toPx(),
                cap = StrokeCap.Round
            )
        }
        rotate(secondAngle, pivot = center) {
            drawLine(
                color = accent,
                start = center,
                end = Offset(center.x, center.y - radius * 0.80f),
                strokeWidth = 1.5.dp.toPx(),
                cap = StrokeCap.Round
            )
        }
        drawCircle(color = accent, radius = 3.dp.toPx(), center = center)
    }
}

@Composable
private fun WeatherCard(
    modifier: Modifier = Modifier,
    settings: HomeSettings,
    weather: WeatherInfo?,
    unavailable: Boolean,
    expanded: Boolean,
    onToggle: () -> Unit,
    onOpenSettings: () -> Unit
) {
    val configured = settings.weatherApiKey.isNotBlank() && settings.weatherCity.isNotBlank()
    BoxWithConstraints(
        modifier = modifier
            .clip(RoundedCornerShape(16.dp))
            .clickable {
                if (configured) onToggle() else onOpenSettings()
            }
            .padding(horizontal = 8.dp, vertical = 4.dp),
        contentAlignment = Alignment.Center
    ) {
        // The icon follows the width of the weather column: it stays
        // proportional to the analog clock and a little smaller when the
        // Home page uses the digital clock.
        val iconSize = if (settings.analogClock)
            (maxWidth.value * 0.30f).coerceIn(44f, 72f)
        else
            (maxWidth.value * 0.22f).coerceIn(36f, 54f)

        Column(
            modifier = Modifier.fillMaxWidth(),
            horizontalAlignment = Alignment.CenterHorizontally
        ) {
            when {
                !configured -> Column(
                    horizontalAlignment = Alignment.CenterHorizontally
                ) {
                    Text(
                        text = stringResource(R.string.weather_not_configured),
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                        fontSize = 11.sp,
                        textAlign = androidx.compose.ui.text.style.TextAlign.Center
                    )
                    TextButton(onClick = onOpenSettings) {
                        Text(stringResource(R.string.configure), fontSize = 11.sp)
                    }
                }
                weather != null -> Column(
                    horizontalAlignment = Alignment.CenterHorizontally
                ) {
                    Text(
                        text = weatherEmoji(weather.iconCode),
                        fontSize = iconSize.sp
                    )
                    Text(
                        text = weather.temperature,
                        color = MaterialTheme.colorScheme.onBackground,
                        fontSize = 22.sp,
                        fontWeight = FontWeight.Medium
                    )
                    Text(
                        text = weather.city,
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                        fontSize = 11.sp,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis
                    )
                    Text(
                        text = weather.description,
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                        fontSize = 10.sp,
                        maxLines = 2,
                        overflow = TextOverflow.Ellipsis,
                        textAlign = androidx.compose.ui.text.style.TextAlign.Center
                    )
                    if (expanded) {
                        Spacer(Modifier.height(8.dp))
                        WeatherDetail(stringResource(R.string.feels_like), weather.feelsLike)
                        WeatherDetail(stringResource(R.string.humidity), weather.humidity)
                        if (weather.wind.isNotEmpty())
                            WeatherDetail(stringResource(R.string.wind), weather.wind)
                        WeatherDetail(stringResource(R.string.pressure), weather.pressure)
                    }
                }
                else -> Text(
                    text = stringResource(
                        if (unavailable) R.string.weather_unavailable
                        else R.string.weather_loading
                    ),
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                    fontSize = 11.sp,
                    modifier = Modifier.padding(vertical = 8.dp)
                )
            }
        }
    }
}

@Composable
private fun WeatherDetail(label: String, value: String) {
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .padding(vertical = 1.dp),
        horizontalArrangement = Arrangement.SpaceBetween
    ) {
        Text(
            text = label,
            color = MaterialTheme.colorScheme.onSurfaceVariant,
            fontSize = 9.sp
        )
        Text(
            text = value,
            color = MaterialTheme.colorScheme.onBackground,
            fontSize = 9.sp
        )
    }
}

@Composable
private fun WidgetSection(
    title: String,
    icon: androidx.compose.ui.graphics.vector.ImageVector,
    onClick: (() -> Unit)? = null,
    content: @Composable ColumnScope.() -> Unit
) {
    Column(
        modifier = Modifier
            .fillMaxWidth()
            .then(
                if (onClick != null)
                    Modifier
                        .clip(RoundedCornerShape(8.dp))
                        .clickable { onClick() }
                else
                    Modifier
            )
    ) {
        Row(
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(6.dp)
        ) {
            Icon(
                imageVector = icon,
                contentDescription = null,
                tint = MaterialTheme.colorScheme.onSurfaceVariant,
                modifier = Modifier.size(18.dp)
            )
            Text(
                text = title,
                color = MaterialTheme.colorScheme.onBackground,
                fontSize = 13.sp,
                fontWeight = FontWeight.Medium,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis
            )
        }
        Spacer(Modifier.height(2.dp))
        content()
    }
}

@Composable
private fun WidgetEntry(entry: SummaryEntry) {
    val context = LocalContext.current
    val actionModifier = if (entry.action != null && entry.address.isNotEmpty()) {
        Modifier.clickable {
            when (entry.action) {
                SummaryAction.CALL -> dial(context, entry.address)
                SummaryAction.MESSAGE -> message(context, entry.address)
            }
        }
    } else {
        Modifier
    }
    Column(
        modifier = Modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(8.dp))
            .then(actionModifier)
            .padding(vertical = 2.dp),
        verticalArrangement = Arrangement.spacedBy(1.dp)
    ) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            entry.direction?.let { direction ->
                Text(
                    text = if (direction == CallDirection.INCOMING) "↙" else "↗",
                    color = if (direction == CallDirection.INCOMING)
                        CallIncomingColor else CallOutgoingColor,
                    fontSize = 13.sp,
                    fontWeight = FontWeight.Medium,
                    modifier = Modifier.padding(end = 4.dp)
                )
            }
            Text(
                text = entry.title,
                color = MaterialTheme.colorScheme.onBackground,
                fontSize = 12.sp,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
                modifier = Modifier.weight(1f)
            )
            if (entry.meta.isNotEmpty()) {
                Text(
                    text = entry.meta,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                    fontSize = 9.sp,
                    maxLines = 1
                )
            }
        }
        if (entry.subtitle.isNotEmpty()) {
            Text(
                text = entry.subtitle,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
                fontSize = 10.sp,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis
            )
        }
    }
}

@Composable
private fun EventWidgetEntry(entry: SummaryEntry) {
    val context = LocalContext.current
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(8.dp))
            .clickable {
                openCalendarEvent(context, entry.eventId, entry.eventBegin)
            }
            .height(IntrinsicSize.Min)
            .padding(vertical = 2.dp),
        horizontalArrangement = Arrangement.spacedBy(5.dp)
    ) {
        Text(
            text = entry.meta,
            color = MaterialTheme.colorScheme.onSurfaceVariant,
            fontSize = 9.sp,
            textAlign = androidx.compose.ui.text.style.TextAlign.End,
            maxLines = 1,
            modifier = Modifier.width(34.dp)
        )
        Box(
            modifier = Modifier
                .width(2.dp)
                .fillMaxHeight()
                .background(MaterialTheme.colorScheme.primary)
        )
        Column(modifier = Modifier.weight(1f)) {
            Text(
                text = entry.title,
                color = MaterialTheme.colorScheme.onBackground,
                fontSize = 12.sp,
                maxLines = 2,
                overflow = TextOverflow.Ellipsis
            )
            Text(
                text = entry.subtitle,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
                fontSize = 10.sp,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis
            )
        }
    }
}

@Composable
private fun NotificationWidgetEntry(entry: NotificationEntry) {
    val context = LocalContext.current
    Column(
        modifier = Modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(8.dp))
            .clickable { openNotificationApp(context, entry.packageName) }
            .padding(vertical = 2.dp),
        verticalArrangement = Arrangement.spacedBy(1.dp)
    ) {
        Text(
            text = entry.appLabel,
            color = MaterialTheme.colorScheme.onSurfaceVariant,
            fontSize = 9.sp,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis
        )
        Text(
            text = entry.title,
            color = MaterialTheme.colorScheme.onBackground,
            fontSize = 12.sp,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis
        )
        if (entry.text.isNotBlank()) {
            Text(
                text = entry.text,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
                fontSize = 10.sp,
                maxLines = 2,
                overflow = TextOverflow.Ellipsis
            )
        }
    }
}

private fun openNotificationApp(context: android.content.Context, packageName: String) {
    if (packageName.isBlank())
        return
    val intent = context.packageManager.getLaunchIntentForPackage(packageName) ?: return
    runCatching {
        context.startActivity(
            intent.addFlags(android.content.Intent.FLAG_ACTIVITY_NEW_TASK)
        )
    }
}

@Composable
private fun EmptyWidgetText(text: String) {
    Text(
        text = text,
        color = MaterialTheme.colorScheme.onSurfaceVariant,
        fontSize = 11.sp,
        maxLines = 1,
        overflow = TextOverflow.Ellipsis
    )
}

@Composable
private fun InlinePermission(text: String, onGrant: () -> Unit) {
    Column(modifier = Modifier.fillMaxWidth()) {
        Text(
            text = text,
            color = MaterialTheme.colorScheme.onSurfaceVariant,
            fontSize = 10.sp,
            maxLines = 2,
            overflow = TextOverflow.Ellipsis
        )
        Text(
            text = stringResource(R.string.grant),
            color = MaterialTheme.colorScheme.primary,
            fontSize = 11.sp,
            modifier = Modifier
                .clickable { onGrant() }
                .padding(vertical = 4.dp)
        )
    }
}

@Composable
private fun PermissionRow(text: String, onGrant: () -> Unit) {
    Surface(
        color = MaterialTheme.colorScheme.surface,
        shape = RoundedCornerShape(12.dp),
        modifier = Modifier.fillMaxWidth()
    ) {
        Row(
            modifier = Modifier.padding(horizontal = 16.dp, vertical = 8.dp),
            verticalAlignment = Alignment.CenterVertically
        ) {
            Text(
                text = text,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
                fontSize = 13.sp,
                modifier = Modifier.weight(1f)
            )
            TextButton(onClick = onGrant) {
                Text(stringResource(R.string.grant))
            }
        }
    }
}

@Composable
private fun ContactFlipTile(
    contact: ContactEntry,
    flipped: Boolean,
    onToggle: () -> Unit,
    onCall: () -> Unit,
    onMessage: () -> Unit
) {
    val rotation by animateFloatAsState(
        targetValue = if (flipped) 180f else 0f,
        animationSpec = tween(durationMillis = 450),
        label = "contact flip"
    )
    Column(
        horizontalAlignment = Alignment.CenterHorizontally,
        modifier = Modifier
            .clip(RoundedCornerShape(12.dp))
            .clickable { onToggle() }
            .padding(4.dp)
    ) {
        Box(
            modifier = Modifier
                .size(64.dp)
                .graphicsLayer {
                    rotationY = rotation
                    cameraDistance = 12f * density
                },
            contentAlignment = Alignment.Center
        ) {
            if (rotation <= 90f) {
                ContactAvatar(contact, size = 48)
            } else {
                Row(
                    modifier = Modifier
                        .fillMaxSize()
                        .graphicsLayer { rotationY = 180f }
                        .clip(CircleShape)
                        .background(MaterialTheme.colorScheme.surfaceVariant),
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    Box(
                        modifier = Modifier
                            .weight(1f)
                            .fillMaxHeight()
                            .clickable { onCall() },
                        contentAlignment = Alignment.Center
                    ) {
                        Icon(
                            imageVector = Icons.Default.Phone,
                            contentDescription = stringResource(R.string.call),
                            tint = CallIncomingColor,
                            modifier = Modifier.size(24.dp)
                        )
                    }
                    Box(
                        modifier = Modifier
                            .weight(1f)
                            .fillMaxHeight()
                            .clickable { onMessage() },
                        contentAlignment = Alignment.Center
                    ) {
                        Icon(
                            imageVector = Icons.Default.Email,
                            contentDescription = stringResource(R.string.message),
                            tint = MaterialTheme.colorScheme.primary,
                            modifier = Modifier.size(24.dp)
                        )
                    }
                }
            }
        }
        Text(
            text = contact.name.substringBefore(' '),
            color = MaterialTheme.colorScheme.onBackground,
            fontSize = 12.sp,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
            textAlign = TextAlign.Center,
            modifier = Modifier.width(72.dp)
        )
    }
}

private object ContactPhotoCache {

    private val photos = mutableMapOf<String, ImageBitmap>()

    fun get(uri: String?): ImageBitmap? = uri?.let { photos[it] }

    fun put(uri: String, bitmap: ImageBitmap) {
        if (photos.size >= 64)
            photos.clear()
        photos[uri] = bitmap
    }
}

@Composable
private fun ContactAvatar(contact: ContactEntry, size: Int) {
    val context = LocalContext.current
    val cached = remember(contact.photoUri) { ContactPhotoCache.get(contact.photoUri) }
    val photo by produceState<ImageBitmap?>(initialValue = cached, contact.photoUri) {
        if (value != null)
            return@produceState
        val loaded = withContext(Dispatchers.IO) {
            contact.photoUri?.let { uri ->
                runCatching {
                    context.contentResolver.openInputStream(Uri.parse(uri))?.use { stream ->
                        BitmapFactory.decodeStream(stream)?.asImageBitmap()
                    }
                }.getOrNull()
            }
        }
        if (loaded != null && contact.photoUri != null)
            ContactPhotoCache.put(contact.photoUri, loaded)
        value = loaded
    }
    val bitmap = photo
    if (bitmap != null) {
        Image(
            bitmap = bitmap,
            contentDescription = contact.name,
            modifier = Modifier
                .size(size.dp)
                .clip(CircleShape),
            contentScale = ContentScale.Crop
        )
    } else {
        InitialAvatar(contact.name, size)
    }
}

@Composable
private fun InitialAvatar(name: String, size: Int) {
    Box(
        modifier = Modifier
            .size(size.dp)
            .clip(CircleShape)
            .background(MaterialTheme.colorScheme.primary),
        contentAlignment = Alignment.Center
    ) {
        Text(
            text = name.trim().take(1).uppercase(Locale.getDefault()),
            color = MaterialTheme.colorScheme.onPrimary,
            fontWeight = FontWeight.Medium
        )
    }
}

private fun weatherEmoji(iconCode: String): String = when {
    iconCode.startsWith("01") -> "☀️"
    iconCode.startsWith("02") || iconCode.startsWith("03") -> "⛅"
    iconCode.startsWith("04") -> "☁️"
    iconCode.startsWith("09") || iconCode.startsWith("10") -> "🌧️"
    iconCode.startsWith("11") -> "⛈️"
    iconCode.startsWith("13") -> "❄️"
    iconCode.startsWith("50") -> "🌫️"
    else -> "🌡️"
}

private fun openWebSearch(context: Context, query: String, searchEngine: String) {
    val target = if (query.startsWith("http://") || query.startsWith("https://")) {
        query
    } else {
        searchEngine + URLEncoder.encode(query, "UTF-8")
    }
    try {
        context.startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(target)))
    } catch (error: ActivityNotFoundException) {
        // No browser installed.
    }
}

private fun dial(context: Context, number: String) {
    try {
        context.startActivity(
            Intent(Intent.ACTION_DIAL, Uri.parse("tel:" + Uri.encode(number)))
        )
    } catch (error: ActivityNotFoundException) {
        // No dialer.
    }
}

private fun message(context: Context, number: String) {
    try {
        context.startActivity(
            Intent(Intent.ACTION_VIEW, Uri.fromParts("sms", number, null))
        )
    } catch (error: ActivityNotFoundException) {
        try {
            context.startActivity(
                Intent(Intent.ACTION_SENDTO, Uri.fromParts("smsto", number, null))
            )
        } catch (fallbackError: ActivityNotFoundException) {
            // No messaging application.
        }
    }
}

@Composable
fun HomeSettingsScreen(
    homeViewModel: HomeViewModel,
    apps: List<AppEntry>,
    wallpaper: ImageBitmap?,
    background: BackgroundSettings,
    onChooseWallpaper: () -> Unit,
    onRemoveWallpaper: () -> Unit,
    onColorSelected: (Int) -> Unit,
    onOverlayChange: (Float) -> Unit,
    onBlurChange: (Float) -> Unit,
    onResetBackground: () -> Unit,
    onBack: () -> Unit,
    onReplayOnboarding: () -> Unit,
    onRequestPermissions: (Array<String>) -> Unit
) {
    val context = LocalContext.current
    val settings by homeViewModel.settings.collectAsState()
    var city by remember(settings.weatherCity) { mutableStateOf(settings.weatherCity) }
    var apiKey by remember(settings.weatherApiKey) { mutableStateOf(settings.weatherApiKey) }
    var showFavoriteApps by remember { mutableStateOf(false) }
    var infoPage by rememberSaveable { mutableStateOf<String?>(null) }
    val version = remember { appVersionName(context) }
    val settingsScroll = rememberScrollState()
    var defaultLauncher by remember { mutableStateOf(isDefaultLauncher(context)) }
    val lifecycleOwner = LocalLifecycleOwner.current

    DisposableEffect(lifecycleOwner) {
        val observer = LifecycleEventObserver { _, event ->
            if (event == Lifecycle.Event.ON_RESUME)
                defaultLauncher = isDefaultLauncher(context)
        }
        lifecycleOwner.lifecycle.addObserver(observer)
        onDispose { lifecycleOwner.lifecycle.removeObserver(observer) }
    }

    BackHandler {
        if (infoPage != null)
            infoPage = null
        else
            onBack()
    }

    if (infoPage != null) {
        when (infoPage) {
            "new" -> NewFeaturesScreen(version = version, onClose = { infoPage = null })
            "about" -> AboutScreen(onBack = { infoPage = null })
            "contributors" -> ContributorsScreen(onBack = { infoPage = null })
        }
        return
    }

    Column(
        modifier = Modifier
            .fillMaxSize()
            .statusBarsPadding()
            .navigationBarsPadding()
            .imePadding()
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
                text = stringResource(R.string.home_settings),
                style = MaterialTheme.typography.titleLarge,
                color = MaterialTheme.colorScheme.onBackground
            )
        }

        Column(
            modifier = Modifier
                .fillMaxSize()
                .verticalScroll(settingsScroll)
                .padding(horizontal = 16.dp, vertical = 8.dp),
            verticalArrangement = Arrangement.spacedBy(10.dp)
        ) {
            SettingsSectionTitle(stringResource(R.string.background))
            Row(
                modifier = Modifier.fillMaxWidth(),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(12.dp)
            ) {
                if (background.mode == BackgroundMode.IMAGE && wallpaper != null) {
                    Image(
                        bitmap = wallpaper,
                        contentDescription = null,
                        contentScale = ContentScale.Crop,
                        modifier = Modifier
                            .size(width = 48.dp, height = 80.dp)
                            .clip(RoundedCornerShape(8.dp))
                    )
                } else {
                    Box(
                        modifier = Modifier
                            .size(width = 48.dp, height = 80.dp)
                            .clip(RoundedCornerShape(8.dp))
                            .background(
                                if (background.mode == BackgroundMode.COLOR)
                                    Color(background.color)
                                else
                                    MaterialTheme.colorScheme.surfaceVariant
                            )
                    )
                }
                Column(modifier = Modifier.weight(1f)) {
                    Text(
                        text = stringResource(R.string.background_hint),
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                        fontSize = 12.sp
                    )
                    Row {
                        TextButton(onClick = onChooseWallpaper) {
                            Text(stringResource(R.string.choose_wallpaper))
                        }
                        if (background.imageUri != null) {
                            TextButton(onClick = onRemoveWallpaper) {
                                Text(stringResource(R.string.remove_wallpaper))
                            }
                        }
                    }
                }
            }

            Text(
                text = stringResource(R.string.background_color),
                color = MaterialTheme.colorScheme.onSurfaceVariant,
                fontSize = 12.sp
            )
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .horizontalScroll(rememberScrollState()),
                horizontalArrangement = Arrangement.spacedBy(8.dp)
            ) {
                BACKGROUND_COLORS.forEach { color ->
                    val selected = background.mode == BackgroundMode.COLOR &&
                        background.color == color
                    Box(
                        modifier = Modifier
                            .size(34.dp)
                            .clip(CircleShape)
                            .background(Color(color))
                            .border(
                                width = if (selected) 2.dp else 1.dp,
                                color = if (selected)
                                    MaterialTheme.colorScheme.primary
                                else
                                    MaterialTheme.colorScheme.outline,
                                shape = CircleShape
                            )
                            .clickable { onColorSelected(color) }
                    )
                }
            }

            Text(
                text = stringResource(
                    R.string.background_opacity,
                    (background.overlay * 100).roundToInt()
                ),
                color = MaterialTheme.colorScheme.onBackground,
                fontSize = 13.sp,
                modifier = Modifier.padding(top = 4.dp)
            )
            Slider(
                value = background.overlay,
                onValueChange = onOverlayChange,
                valueRange = 0f..BackgroundSettings.MAX_OVERLAY
            )

            Text(
                text = stringResource(
                    R.string.background_blur,
                    background.blur.roundToInt()
                ),
                color = MaterialTheme.colorScheme.onBackground,
                fontSize = 13.sp
            )
            Slider(
                value = background.blur,
                onValueChange = onBlurChange,
                valueRange = 0f..BackgroundSettings.MAX_BLUR
            )

            TextButton(onClick = onResetBackground) {
                Text(stringResource(R.string.reset_defaults))
            }

            SettingsSectionTitle(stringResource(R.string.search))
            SEARCH_ENGINES.forEach { engine ->
                Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .clickable {
                            homeViewModel.updateSettings(settings.copy(searchEngine = engine.url))
                        },
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    RadioButton(
                        selected = settings.searchEngine == engine.url,
                        onClick = {
                            homeViewModel.updateSettings(settings.copy(searchEngine = engine.url))
                        }
                    )
                    Text(text = engine.label, color = MaterialTheme.colorScheme.onBackground)
                }
            }

            SettingsSectionTitle(stringResource(R.string.widgets))
            SettingsSwitch(stringResource(R.string.show_clock), settings.showClock) {
                homeViewModel.updateSettings(settings.copy(showClock = it))
            }
            SettingsSwitch(stringResource(R.string.analog_clock), settings.analogClock) {
                homeViewModel.updateSettings(
                    settings.copy(analogClock = it),
                    refresh = false
                )
            }
            SettingsSwitch(stringResource(R.string.show_weather), settings.showWeather) {
                homeViewModel.updateSettings(settings.copy(showWeather = it))
            }
            SettingsSwitch(stringResource(R.string.show_alarms), settings.showAlarms) {
                homeViewModel.updateSettings(settings.copy(showAlarms = it))
            }
            SettingsSwitch(stringResource(R.string.show_calls), settings.showCalls) {
                homeViewModel.updateSettings(settings.copy(showCalls = it))
            }
            SettingsSwitch(stringResource(R.string.show_messages), settings.showMessages) {
                homeViewModel.updateSettings(settings.copy(showMessages = it))
            }
            SettingsSwitch(stringResource(R.string.show_calendar), settings.showCalendar) {
                homeViewModel.updateSettings(settings.copy(showCalendar = it))
            }
            SettingsSwitch(stringResource(R.string.show_notifications), settings.showNotifications) {
                homeViewModel.updateSettings(settings.copy(showNotifications = it))
            }
            SettingsSwitch(
                stringResource(R.string.show_favorite_contacts),
                settings.showFavoriteContacts
            ) {
                homeViewModel.updateSettings(settings.copy(showFavoriteContacts = it))
            }
            SettingsSwitch(stringResource(R.string.show_favorite_apps), settings.showFavoriteApps) {
                homeViewModel.updateSettings(settings.copy(showFavoriteApps = it))
            }
            SettingsSwitch(stringResource(R.string.show_all_apps), settings.showAllApps) {
                homeViewModel.updateSettings(settings.copy(showAllApps = it), refresh = false)
            }
            Text(
                text = stringResource(R.string.items_per_widget),
                color = MaterialTheme.colorScheme.onBackground,
                fontSize = 13.sp,
                modifier = Modifier.padding(top = 4.dp)
            )
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .horizontalScroll(rememberScrollState()),
                verticalAlignment = Alignment.CenterVertically
            ) {
                (1..5).forEach { count ->
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        RadioButton(
                            selected = settings.itemsPerWidget == count,
                            onClick = {
                                homeViewModel.updateSettings(settings.copy(itemsPerWidget = count))
                            }
                        )
                        Text(
                            text = count.toString(),
                            color = MaterialTheme.colorScheme.onBackground
                        )
                    }
                }
            }

            SettingsSectionTitle(stringResource(R.string.weather))
            OutlinedTextField(
                value = city,
                onValueChange = { city = it },
                label = { Text(stringResource(R.string.weather_city)) },
                singleLine = true,
                modifier = Modifier.fillMaxWidth()
            )
            OutlinedTextField(
                value = apiKey,
                onValueChange = { apiKey = it },
                label = { Text(stringResource(R.string.weather_api_key)) },
                singleLine = true,
                modifier = Modifier.fillMaxWidth()
            )
            SettingsSwitch(stringResource(R.string.use_fahrenheit), settings.imperialUnits) {
                homeViewModel.updateSettings(
                    settings.copy(weatherCity = city, weatherApiKey = apiKey, imperialUnits = it)
                )
            }
            Button(
                onClick = {
                    homeViewModel.updateSettings(
                        settings.copy(weatherCity = city, weatherApiKey = apiKey)
                    )
                }
            ) {
                Text(stringResource(R.string.save_weather))
            }

            SettingsSectionTitle(stringResource(R.string.favorites))
            Button(onClick = { showFavoriteApps = true }) {
                Text(stringResource(R.string.edit_favorite_apps))
            }

            SettingsSectionTitle(stringResource(R.string.permissions))
            PermissionSetting(
                label = stringResource(R.string.contacts_permission),
                permission = Manifest.permission.READ_CONTACTS,
                onRequestPermissions = onRequestPermissions
            )
            PermissionSetting(
                label = stringResource(R.string.calendar_permission),
                permission = Manifest.permission.READ_CALENDAR,
                onRequestPermissions = onRequestPermissions
            )
            PermissionSetting(
                label = stringResource(R.string.call_log_permission),
                permission = Manifest.permission.READ_CALL_LOG,
                onRequestPermissions = onRequestPermissions
            )
            PermissionSetting(
                label = stringResource(R.string.sms_permission),
                permission = Manifest.permission.READ_SMS,
                onRequestPermissions = onRequestPermissions
            )
            SettingsActionRow(
                icon = Icons.Default.Notifications,
                title = stringResource(R.string.notifications_permission),
                subtitle = if (NotificationFeed.isAccessGranted(context))
                    stringResource(R.string.granted)
                else
                    stringResource(R.string.grant),
                onClick = { NotificationFeed.openSettings(context) }
            )

            SettingsSectionTitle(stringResource(R.string.launcher))
            SettingsActionRow(
                icon = if (defaultLauncher) Icons.Default.Check else Icons.Default.Settings,
                title = stringResource(R.string.default_launcher),
                subtitle = if (defaultLauncher)
                    stringResource(R.string.default_launcher_active)
                else
                    stringResource(R.string.default_launcher_set),
                onClick = {
                    if (!defaultLauncher)
                        requestDefaultLauncher(context)
                }
            )

            SettingsSectionTitle(stringResource(R.string.help_and_information))
            SettingsActionRow(
                icon = Icons.Default.Refresh,
                title = stringResource(R.string.help),
                subtitle = stringResource(R.string.replay_welcome),
                onClick = onReplayOnboarding
            )
            SettingsActionRow(
                icon = Icons.Default.Star,
                title = stringResource(R.string.whats_new),
                onClick = { infoPage = "new" }
            )
            SettingsActionRow(
                icon = Icons.Default.Info,
                title = stringResource(R.string.about),
                onClick = { infoPage = "about" }
            )
            SettingsActionRow(
                icon = Icons.Default.Person,
                title = stringResource(R.string.contributors),
                onClick = { infoPage = "contributors" }
            )

            Spacer(Modifier.height(16.dp))
        }
    }

    if (showFavoriteApps) {
        FavoriteAppsDialog(
            apps = apps,
            selected = settings.favoriteApps,
            onSave = { selected ->
                homeViewModel.updateSettings(settings.copy(favoriteApps = selected))
                showFavoriteApps = false
            },
            onDismiss = { showFavoriteApps = false }
        )
    }
}

@Composable
private fun SettingsSectionTitle(text: String) {
    Text(
        text = text,
        color = MaterialTheme.colorScheme.onSurfaceVariant,
        fontSize = 12.sp,
        fontWeight = FontWeight.Medium,
        modifier = Modifier.padding(top = 8.dp)
    )
}

@Composable
private fun SettingsActionRow(
    icon: androidx.compose.ui.graphics.vector.ImageVector,
    title: String,
    subtitle: String? = null,
    onClick: () -> Unit
) {
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(10.dp))
            .clickable { onClick() }
            .padding(vertical = 8.dp),
        verticalAlignment = Alignment.CenterVertically
    ) {
        Icon(
            imageVector = icon,
            contentDescription = null,
            tint = MaterialTheme.colorScheme.primary,
            modifier = Modifier.size(22.dp)
        )
        Column(
            modifier = Modifier
                .weight(1f)
                .padding(start = 12.dp)
        ) {
            Text(
                text = title,
                color = MaterialTheme.colorScheme.onBackground
            )
            if (subtitle != null) {
                Text(
                    text = subtitle,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                    fontSize = 12.sp
                )
            }
        }
    }
}

@Composable
private fun SettingsSwitch(label: String, checked: Boolean, onCheckedChange: (Boolean) -> Unit) {
    Row(
        modifier = Modifier.fillMaxWidth(),
        verticalAlignment = Alignment.CenterVertically
    ) {
        Text(
            text = label,
            color = MaterialTheme.colorScheme.onBackground,
            modifier = Modifier.weight(1f)
        )
        Switch(checked = checked, onCheckedChange = onCheckedChange)
    }
}

@Composable
private fun PermissionSetting(
    label: String,
    permission: String,
    onRequestPermissions: (Array<String>) -> Unit
) {
    val context = LocalContext.current
    val granted = context.hasPermission(permission)
    Row(
        modifier = Modifier.fillMaxWidth(),
        verticalAlignment = Alignment.CenterVertically
    ) {
        Text(
            text = label,
            color = MaterialTheme.colorScheme.onBackground,
            modifier = Modifier.weight(1f)
        )
        if (granted) {
            Icon(
                imageVector = Icons.Default.Check,
                contentDescription = stringResource(R.string.granted),
                tint = MaterialTheme.colorScheme.primary
            )
        } else {
            TextButton(onClick = { onRequestPermissions(arrayOf(permission)) }) {
                Text(stringResource(R.string.grant))
            }
        }
    }
}

@Composable
private fun FavoriteAppsDialog(
    apps: List<AppEntry>,
    selected: Set<String>,
    onSave: (Set<String>) -> Unit,
    onDismiss: () -> Unit
) {
    var chosen by remember(selected) { mutableStateOf(selected) }
    var query by remember { mutableStateOf("") }
    val filtered = remember(apps, query) {
        if (query.isBlank()) apps
        else apps.filter { it.label.contains(query, ignoreCase = true) }
    }
    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text(stringResource(R.string.edit_favorite_apps)) },
        text = {
            Column {
                OutlinedTextField(
                    value = query,
                    onValueChange = { query = it },
                    singleLine = true,
                    placeholder = { Text(stringResource(R.string.search_apps)) },
                    leadingIcon = {
                        Icon(
                            Icons.Default.Search,
                            contentDescription = null,
                            tint = MaterialTheme.colorScheme.onSurfaceVariant
                        )
                    },
                    modifier = Modifier.fillMaxWidth()
                )
                LazyColumn(
                    modifier = Modifier
                        .fillMaxWidth()
                        .height(280.dp)
                        .padding(top = 8.dp)
                ) {
                    items(count = filtered.size, key = { filtered[it].packageName }) { index ->
                        val app = filtered[index]
                        Row(
                            modifier = Modifier
                                .fillMaxWidth()
                                .clickable {
                                    chosen = if (app.packageName in chosen)
                                        chosen - app.packageName
                                    else
                                        chosen + app.packageName
                                }
                                .padding(vertical = 4.dp),
                            verticalAlignment = Alignment.CenterVertically
                        ) {
                            Checkbox(
                                checked = app.packageName in chosen,
                                onCheckedChange = { checked ->
                                    chosen = if (checked)
                                        chosen + app.packageName
                                    else
                                        chosen - app.packageName
                                }
                            )
                            Image(
                                bitmap = app.icon,
                                contentDescription = null,
                                modifier = Modifier
                                    .size(32.dp)
                                    .clip(RoundedCornerShape(8.dp))
                            )
                            Text(
                                text = app.label,
                                color = MaterialTheme.colorScheme.onSurface,
                                modifier = Modifier.padding(start = 8.dp),
                                maxLines = 1,
                                overflow = TextOverflow.Ellipsis
                            )
                        }
                    }
                }
            }
        },
        confirmButton = {
            TextButton(onClick = { onSave(chosen) }) {
                Text(stringResource(R.string.save))
            }
        },
        dismissButton = {
            TextButton(onClick = onDismiss) {
                Text(stringResource(R.string.cancel))
            }
        }
    )
}
