package io.github.lutin11.launchermodular

import android.content.Context
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import java.time.LocalDate
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.util.Date
import java.util.Locale
import kotlin.math.max

@Composable
internal fun DayCalendarView(
    events: List<NcEvent>,
    date: LocalDate,
    onEventClick: (NcEvent) -> Unit,
    modifier: Modifier = Modifier
) {
    val zone = remember { ZoneId.systemDefault() }
    val dayEvents = remember(events, date, zone) {
        eventsForDay(events, date, zone)
    }

    if (dayEvents.isEmpty()) {
        Box(modifier = modifier, contentAlignment = Alignment.Center) {
            Text(
                text = stringResource(R.string.no_events_for_day),
                color = MaterialTheme.colorScheme.onSurfaceVariant
            )
        }
        return
    }

    LazyColumn(
        modifier = modifier,
        contentPadding = PaddingValues(vertical = 4.dp),
        verticalArrangement = Arrangement.spacedBy(2.dp)
    ) {
        items(dayEvents) { event ->
            DayEventRow(event = event, onClick = { onEventClick(event) })
        }
    }
}

@Composable
private fun DayEventRow(event: NcEvent, onClick: () -> Unit) {
    val context = LocalContext.current
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(8.dp))
            .clickable { onClick() }
            .padding(horizontal = 8.dp, vertical = 8.dp),
        verticalAlignment = Alignment.Top,
        horizontalArrangement = Arrangement.spacedBy(12.dp)
    ) {
        Text(
            text = if (event.allDay)
                stringResource(R.string.all_day)
            else
                formatNcTime(context, event),
            color = MaterialTheme.colorScheme.primary,
            fontSize = 11.sp,
            fontWeight = FontWeight.Medium,
            modifier = Modifier.width(86.dp)
        )
        Column(modifier = Modifier.weight(1f)) {
            Text(
                text = event.summary.ifBlank { stringResource(R.string.untitled) },
                color = MaterialTheme.colorScheme.onBackground,
                fontSize = 15.sp,
                maxLines = 2,
                overflow = TextOverflow.Ellipsis
            )
            if (event.location.isNotBlank()) {
                Text(
                    text = event.location,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                    fontSize = 11.sp,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis
                )
            }
            Text(
                text = event.calendarName,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
                fontSize = 10.sp,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis
            )
        }
    }
}

@Composable
internal fun WeekCalendarView(
    events: List<NcEvent>,
    date: LocalDate,
    onEventClick: (NcEvent) -> Unit,
    onDayClick: (LocalDate) -> Unit,
    onSlotClick: (LocalDate, Int) -> Unit,
    modifier: Modifier = Modifier
) {
    val zone = remember { ZoneId.systemDefault() }
    val locale = remember { Locale.getDefault() }
    val today = LocalDate.now()
    val weekStart = remember(date) { startOfWeek(date) }
    val days = remember(weekStart) {
        (0..6).map { weekStart.plusDays(it.toLong()) }
    }
    val allDayByDay = remember(events, weekStart, zone) {
        days.map { day -> eventsForDay(events, day, zone).filter { it.allDay } }
    }
    val hasAllDay = allDayByDay.any { it.isNotEmpty() }
    val hourHeight = 48.dp
    val gutter = 44.dp
    val density = LocalDensity.current
    val scroll = rememberScrollState(
        initial = with(density) { (hourHeight * 7f).roundToPx() }
    )

    Column(modifier = modifier) {
        Row(
            modifier = Modifier.fillMaxWidth(),
            verticalAlignment = Alignment.Bottom
        ) {
            Spacer(Modifier.width(gutter))
            days.forEach { day ->
                val selected = day == date
                Column(
                    modifier = Modifier
                        .weight(1f)
                        .clip(RoundedCornerShape(4.dp))
                        .background(
                            if (selected)
                                MaterialTheme.colorScheme.primary.copy(alpha = 0.18f)
                            else
                                Color.Transparent
                        )
                        .clickable { onDayClick(day) }
                        .padding(vertical = 4.dp),
                    horizontalAlignment = Alignment.CenterHorizontally
                ) {
                    Text(
                        text = day.format(
                            DateTimeFormatter.ofPattern("EEE", locale)
                        ),
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                        fontSize = 9.sp,
                        maxLines = 1
                    )
                    Text(
                        text = day.dayOfMonth.toString(),
                        color = if (day == today)
                            MaterialTheme.colorScheme.primary
                        else
                            MaterialTheme.colorScheme.onBackground,
                        fontSize = 13.sp,
                        fontWeight = if (day == today) FontWeight.Bold else FontWeight.Normal
                    )
                }
            }
        }

        if (hasAllDay) {
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(vertical = 2.dp)
            ) {
                Spacer(Modifier.width(gutter))
                days.forEachIndexed { index, _ ->
                    Column(
                        modifier = Modifier
                            .weight(1f)
                            .padding(horizontal = 1.dp)
                    ) {
                        allDayByDay[index].take(2).forEach { event ->
                            Text(
                                text = event.summary.ifBlank {
                                    stringResource(R.string.untitled)
                                },
                                color = MaterialTheme.colorScheme.onBackground,
                                fontSize = 8.sp,
                                maxLines = 1,
                                overflow = TextOverflow.Ellipsis,
                                modifier = Modifier
                                    .fillMaxWidth()
                                    .clip(RoundedCornerShape(2.dp))
                                    .background(
                                        MaterialTheme.colorScheme.primary.copy(alpha = 0.18f)
                                    )
                                    .clickable { onEventClick(event) }
                                    .padding(1.dp)
                            )
                        }
                        if (allDayByDay[index].size > 2) {
                            Text(
                                text = "+${allDayByDay[index].size - 2}",
                                color = MaterialTheme.colorScheme.onSurfaceVariant,
                                fontSize = 8.sp
                            )
                        }
                    }
                }
            }
        }

        Column(
            modifier = Modifier
                .fillMaxWidth()
                .weight(1f)
                .verticalScroll(scroll)
        ) {
            WeekTimeGrid(
                events = events,
                days = days,
                hourHeight = hourHeight,
                gutter = gutter,
                onEventClick = onEventClick,
                onSlotClick = onSlotClick
            )
        }
    }
}

@Composable
private fun WeekTimeGrid(
    events: List<NcEvent>,
    days: List<LocalDate>,
    hourHeight: Dp,
    gutter: Dp,
    onEventClick: (NcEvent) -> Unit,
    onSlotClick: (LocalDate, Int) -> Unit
) {
    val context = LocalContext.current
    val zone = remember { ZoneId.systemDefault() }
    val outline = MaterialTheme.colorScheme.outline
    val primary = MaterialTheme.colorScheme.primary
    val onBackground = MaterialTheme.colorScheme.onBackground

    BoxWithConstraints(
        modifier = Modifier
            .fillMaxWidth()
            .height(hourHeight * 24f)
    ) {
        val dayWidth = (maxWidth - gutter) / 7f
        val firstDay = days.firstOrNull() ?: LocalDate.now()

        repeat(24) { hour ->
            val y = hourHeight * hour.toFloat()
            Box(
                modifier = Modifier
                    .offset(y = y)
                    .fillMaxWidth()
                    .height(1.dp)
                    .background(outline.copy(alpha = 0.35f))
            )
            Text(
                text = formatHour(context, firstDay, hour),
                color = MaterialTheme.colorScheme.onSurfaceVariant.copy(alpha = 0.75f),
                fontSize = 8.sp,
                textAlign = TextAlign.End,
                maxLines = 1,
                modifier = Modifier
                    .offset(y = y - 6.dp)
                    .width(gutter)
                    .padding(end = 4.dp)
            )
        }

        repeat(8) { index ->
            Box(
                modifier = Modifier
                    .offset(x = gutter + dayWidth * index.toFloat())
                    .width(1.dp)
                    .fillMaxHeight()
                    .background(outline.copy(alpha = 0.35f))
            )
        }

        days.forEachIndexed { dayIndex, day ->
            Column(
                modifier = Modifier
                    .offset(x = gutter + dayWidth * dayIndex.toFloat())
                    .width(dayWidth)
                    .fillMaxHeight()
            ) {
                repeat(48) { slot ->
                    Box(
                        modifier = Modifier
                            .fillMaxWidth()
                            .height(hourHeight / 2)
                            .clickable { onSlotClick(day, slot * 30) }
                    )
                }
            }
        }

        days.forEachIndexed { dayIndex, day ->
            val dayStartMillis = dayStart(day, zone)
            val nextDayMillis = dayStart(day.plusDays(1), zone)
            eventsForDay(events, day, zone)
                .filter { !it.allDay }
                .forEach { event ->
                    val from = max(event.start, dayStartMillis)
                    val to = minOf(event.end, nextDayMillis)
                    if (to <= from)
                        return@forEach
                    val startMinutes = (from - dayStartMillis) / 60000f
                    val durationMinutes = max((to - from) / 60000f, 20f)
                    Box(
                        modifier = Modifier
                            .offset(
                                x = gutter + dayWidth * dayIndex.toFloat() + 1.dp,
                                y = hourHeight * (startMinutes / 60f) + 1.dp
                            )
                            .width((dayWidth - 2.dp).coerceAtLeast(1.dp))
                            .height(
                                (hourHeight * (durationMinutes / 60f))
                                    .coerceAtLeast(18.dp)
                            )
                            .clip(RoundedCornerShape(4.dp))
                            .background(primary.copy(alpha = 0.25f))
                            .border(
                                width = 1.dp,
                                color = primary.copy(alpha = 0.55f),
                                shape = RoundedCornerShape(4.dp)
                            )
                            .clickable { onEventClick(event) }
                            .padding(2.dp)
                    ) {
                        Text(
                            text = event.summary.ifBlank {
                                stringResource(R.string.untitled)
                            },
                            color = onBackground,
                            fontSize = 8.sp,
                            maxLines = 2,
                            overflow = TextOverflow.Ellipsis
                        )
                    }
                }
        }
    }
}

@Composable
internal fun MonthCalendarView(
    events: List<NcEvent>,
    date: LocalDate,
    onDayClick: (LocalDate) -> Unit,
    modifier: Modifier = Modifier
) {
    val zone = remember { ZoneId.systemDefault() }
    val locale = remember { Locale.getDefault() }
    val today = LocalDate.now()
    val firstOfMonth = remember(date) { date.withDayOfMonth(1) }
    val gridStart = remember(firstOfMonth) { startOfWeek(firstOfMonth) }
    val days = remember(gridStart) {
        (0..41).map { gridStart.plusDays(it.toLong()) }
    }
    val weekdayNames = remember(locale) {
        (0..6).map { offset ->
            startOfWeek(today)
                .plusDays(offset.toLong())
                .format(DateTimeFormatter.ofPattern("EEE", locale))
        }
    }

    Column(
        modifier = modifier
            .verticalScroll(rememberScrollState())
    ) {
        Row(modifier = Modifier.fillMaxWidth()) {
            weekdayNames.forEach { name ->
                Text(
                    text = name,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                    fontSize = 9.sp,
                    textAlign = TextAlign.Center,
                    maxLines = 1,
                    modifier = Modifier
                        .weight(1f)
                        .padding(vertical = 4.dp)
                )
            }
        }

        days.chunked(7).forEach { week ->
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .height(68.dp)
            ) {
                week.forEach { day ->
                    val inMonth = day.year == date.year && day.month == date.month
                    val dayEvents = eventsForDay(events, day, zone)
                    val selected = day == date
                    Column(
                        modifier = Modifier
                            .weight(1f)
                            .fillMaxHeight()
                            .background(
                                when {
                                    selected -> MaterialTheme.colorScheme.primary.copy(alpha = 0.20f)
                                    day == today -> MaterialTheme.colorScheme.primary.copy(alpha = 0.10f)
                                    else -> Color.Transparent
                                }
                            )
                            .border(
                                width = 0.5.dp,
                                color = MaterialTheme.colorScheme.outline.copy(alpha = 0.35f)
                            )
                            .clickable { onDayClick(day) }
                            .padding(2.dp)
                    ) {
                        Text(
                            text = day.dayOfMonth.toString(),
                            color = if (inMonth)
                                MaterialTheme.colorScheme.onBackground
                            else
                                MaterialTheme.colorScheme.onSurfaceVariant.copy(alpha = 0.5f),
                            fontSize = 10.sp,
                            fontWeight = if (day == today) FontWeight.Bold else FontWeight.Normal,
                            textAlign = TextAlign.End,
                            modifier = Modifier.fillMaxWidth()
                        )
                        dayEvents.take(2).forEach { event ->
                            Text(
                                text = event.summary.ifBlank {
                                    stringResource(R.string.untitled)
                                },
                                color = if (inMonth)
                                    MaterialTheme.colorScheme.primary
                                else
                                    MaterialTheme.colorScheme.primary.copy(alpha = 0.5f),
                                fontSize = 8.sp,
                                maxLines = 1,
                                overflow = TextOverflow.Ellipsis
                            )
                        }
                        if (dayEvents.size > 2) {
                            Text(
                                text = "+${dayEvents.size - 2}",
                                color = MaterialTheme.colorScheme.onSurfaceVariant,
                                fontSize = 8.sp
                            )
                        }
                    }
                }
            }
        }
    }
}

private fun formatHour(context: Context, day: LocalDate, hour: Int): String {
    val millis = dayStart(day, ZoneId.systemDefault()) + hour * 60L * 60L * 1000L
    return android.text.format.DateFormat.getTimeFormat(context).format(Date(millis))
}
