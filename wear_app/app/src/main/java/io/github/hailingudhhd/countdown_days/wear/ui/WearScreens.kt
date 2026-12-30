package io.github.hailingudhhd.countdown_days.wear.ui

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.focusable
import androidx.compose.foundation.gestures.animateScrollBy
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.input.key.Key
import androidx.compose.ui.input.key.KeyEventType
import androidx.compose.ui.input.key.key
import androidx.compose.ui.input.key.onPreviewKeyEvent
import androidx.compose.ui.input.key.type
import androidx.compose.ui.input.rotary.onRotaryScrollEvent
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import io.github.hailingudhhd.countdown_days.wear.data.WearRepository
import io.github.hailingudhhd.countdown_days.wear.model.MilestoneEntry
import io.github.hailingudhhd.countdown_days.wear.model.TodayCountdown
import io.github.hailingudhhd.countdown_days.wear.model.WearCacheSnapshot
import io.github.hailingudhhd.countdown_days.wear.model.WearConflict
import io.github.hailingudhhd.countdown_days.wear.model.WearEvent
import io.github.hailingudhhd.countdown_days.wear.model.WearHomePlanner
import io.github.hailingudhhd.countdown_days.wear.model.WearQuickSwitch
import io.github.hailingudhhd.countdown_days.wear.model.WearHomeSnapshot
import io.github.hailingudhhd.countdown_days.wear.model.WearSyncStatus
import kotlinx.coroutines.launch
import java.time.Instant
import java.time.ZoneId
import java.time.format.DateTimeFormatter

private enum class WearScreen { HOME, DETAIL, ADVANCED }

@Composable
fun WearRoot(repository: WearRepository, onRequestSync: () -> Unit) {
    val snapshot by repository.snapshot.collectAsState()
    var screen by remember { mutableStateOf(WearScreen.HOME) }
    var selected by remember { mutableStateOf<WearEvent?>(null) }
    BackHandler(enabled = screen != WearScreen.HOME) {
        screen = WearScreen.HOME
        selected = null
    }
    val configuration = LocalConfiguration.current
    val density = LocalDensity.current.density
    val metrics = remember(
        configuration.screenWidthDp,
        configuration.screenHeightDp,
        density,
        configuration.isScreenRound,
    ) {
        WearLayoutPolicy.compute(
            widthDp = configuration.screenWidthDp,
            heightDp = configuration.screenHeightDp,
            density = density,
            isRound = configuration.isScreenRound,
        )
    }
    WearTheme {
        when (screen) {
            WearScreen.HOME -> WearHomeScreen(
                snapshot = snapshot,
                metrics = metrics,
                onEventClick = {
                    selected = it
                    screen = WearScreen.DETAIL
                },
                onAdvanced = { screen = WearScreen.ADVANCED },
                onRequestSync = onRequestSync,
            )
            WearScreen.DETAIL -> WearEventDetailScreen(
                event = selected,
                metrics = metrics,
                onBack = {
                    selected = null
                    screen = WearScreen.HOME
                },
            )
            WearScreen.ADVANCED -> WearAdvancedScreen(
                snapshot = snapshot,
                metrics = metrics,
                onBack = { screen = WearScreen.HOME },
                onRequestSync = onRequestSync,
                onResolveConflict = repository::resolveConflict,
            )
        }
    }
}

@Composable
fun WearHomeScreen(
    snapshot: WearCacheSnapshot,
    metrics: WearLayoutMetrics,
    onEventClick: (WearEvent) -> Unit,
    onAdvanced: () -> Unit,
    onRequestSync: () -> Unit,
) {
    val home = remember(snapshot.events) {
        WearHomePlanner.build(snapshot.events, Instant.now(), ZoneId.systemDefault())
    }
    var quickIndex by remember(snapshot.events) { mutableStateOf<Int?>(null) }
    val shownToday = WearQuickSwitch.resolve(home.today, home.recent, quickIndex)
    val listState = rememberLazyListState()
    val scope = rememberCoroutineScope()
    val focusRequester = remember { FocusRequester() }
    LaunchedEffect(Unit) { focusRequester.requestFocus() }
    val shape = RoundedCornerShape(metrics.cornerRadiusDp.dp)
    Box(
        modifier = Modifier
            .fillMaxSize()
            .background(WearColors.Background)
            .focusRequester(focusRequester)
            .focusable()
            .onRotaryScrollEvent { event ->
                scope.launch { listState.animateScrollBy(event.verticalScrollPixels) }
                true
            }
            .onPreviewKeyEvent { event ->
                if (event.type != KeyEventType.KeyDown) return@onPreviewKeyEvent false
                when (event.key) {
                    Key.DirectionDown -> {
                        scope.launch { listState.animateScrollBy(120f) }
                        true
                    }
                    Key.DirectionUp -> {
                        scope.launch { listState.animateScrollBy(-120f) }
                        true
                    }
                    Key.DirectionCenter -> {
                        snapshot.events.firstOrNull()?.let(onEventClick)
                        true
                    }
                    Key.DirectionRight -> {
                        onAdvanced()
                        true
                    }
                    else -> false
                }
            },
    ) {
        LazyColumn(
            state = listState,
            modifier = Modifier.fillMaxSize(),
            contentPadding = PaddingValues(
                start = metrics.horizontalPaddingDp.dp,
                end = metrics.horizontalPaddingDp.dp,
                top = metrics.topPaddingDp.dp,
                bottom = metrics.bottomPaddingDp.dp,
            ),
            verticalArrangement = Arrangement.spacedBy(8.dp),
            horizontalAlignment = if (metrics.shape == WearDisplayShape.ROUND) {
                Alignment.CenterHorizontally
            } else {
                Alignment.Start
            },
        ) {
            item {
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.SpaceBetween,
                ) {
                    Text(
                        "倒数日",
                        color = WearColors.Mint,
                        fontSize = metrics.titleSizeSp.sp,
                        fontWeight = FontWeight.Bold,
                        maxLines = 1,
                    )
                    Text(
                        snapshot.status.label,
                        color = statusColor(snapshot.status),
                        fontSize = (metrics.bodySizeSp - 2f).sp,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                    )
                }
            }
            item { TodayCard(shownToday, metrics, shape) }
            if (home.recent.size > 1) {
                item {
                    QuickSwitchRow(
                        recent = home.recent,
                        selectedIndex = quickIndex,
                        metrics = metrics,
                        onSelect = { index -> quickIndex = index },
                    )
                }
            }
            item {
                QuickActions(metrics, onAdvanced, onRequestSync, snapshot)
            }
            item {
                SectionLabel("最近事件", metrics)
            }
            if (home.recent.isEmpty()) {
                item { EmptyCard("暂无事件", metrics, shape) }
            } else {
                items(home.recent.size, key = { home.recent[it].first.id }) { index ->
                    val (event, days) = home.recent[index]
                    EventRow(event, days, metrics, shape, onClick = { onEventClick(event) })
                }
            }
            if (home.milestones.isNotEmpty()) {
                item { SectionLabel("重要里程碑", metrics) }
                items(home.milestones.size, key = { "milestone-${home.milestones[it].milestone.label}" }) { index ->
                    MilestoneRow(home.milestones[index], metrics, shape)
                }
            }
        }
    }
}

@Composable
private fun QuickSwitchRow(
    recent: List<Pair<WearEvent, Long?>>,
    selectedIndex: Int?,
    metrics: WearLayoutMetrics,
    onSelect: (Int?) -> Unit,
) {
    Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
        SectionLabel("快速切换", metrics)
        LazyRow(
            horizontalArrangement = Arrangement.spacedBy(6.dp),
            modifier = Modifier.fillMaxWidth(),
        ) {
            item(key = "quick-today") {
                val selected = selectedIndex == null
                Box(
                    modifier = Modifier
                        .background(
                            if (selected) WearColors.Mint else WearColors.Surface,
                            RoundedCornerShape(16.dp),
                        )
                        .clickable { onSelect(null) }
                        .padding(horizontal = 10.dp, vertical = 7.dp),
                ) {
                    Text(
                        "今日",
                        color = if (selected) WearColors.Background else WearColors.TextPrimary,
                        fontSize = (metrics.bodySizeSp - 1f).sp,
                        fontWeight = FontWeight.SemiBold,
                        maxLines = 1,
                    )
                }
            }
            items(recent.size, key = { "quick-${recent[it].first.id}" }) { index ->
                val event = recent[index].first
                val selected = selectedIndex == index
                Box(
                    modifier = Modifier
                        .background(
                            if (selected) WearColors.Mint else WearColors.Surface,
                            RoundedCornerShape(16.dp),
                        )
                        .clickable { onSelect(index) }
                        .padding(horizontal = 10.dp, vertical = 7.dp),
                ) {
                    Text(
                        "${event.emoji} ${event.title}",
                        color = if (selected) WearColors.Background else WearColors.TextPrimary,
                        fontSize = (metrics.bodySizeSp - 1f).sp,
                        fontWeight = FontWeight.SemiBold,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                    )
                }
            }
        }
    }
}

@Composable
private fun TodayCard(today: TodayCountdown, metrics: WearLayoutMetrics, shape: RoundedCornerShape) {
    val centered = metrics.shape == WearDisplayShape.ROUND
    Column(
        modifier = Modifier
            .fillMaxWidth()
            .background(WearColors.Surface, shape)
            .border(1.dp, WearColors.Mint.copy(alpha = 0.55f), shape)
            .padding(horizontal = 10.dp, vertical = 10.dp),
        horizontalAlignment = if (centered) Alignment.CenterHorizontally else Alignment.Start,
    ) {
        Text(
            today.event?.emoji ?: "⌛",
            fontSize = if (metrics.compact) 22.sp else 26.sp,
        )
        Text(
            today.headline,
            color = WearColors.TextPrimary,
            fontSize = if (metrics.compact) 20.sp else 24.sp,
            fontWeight = FontWeight.ExtraBold,
            textAlign = if (centered) TextAlign.Center else TextAlign.Start,
            maxLines = 2,
            overflow = TextOverflow.Ellipsis,
        )
        Text(
            today.subline,
            color = WearColors.TextMuted,
            fontSize = metrics.bodySizeSp.sp,
            textAlign = if (centered) TextAlign.Center else TextAlign.Start,
            maxLines = 2,
            overflow = TextOverflow.Ellipsis,
        )
    }
}

@Composable
private fun QuickActions(
    metrics: WearLayoutMetrics,
    onAdvanced: () -> Unit,
    onRequestSync: () -> Unit,
    snapshot: WearCacheSnapshot,
) {
    val compact = metrics.compact
    if (compact) {
        Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
            PrimaryAction("同步${snapshot.pendingOps.size.coerceAtLeast(0).let { if (it > 0) " ($it)" else "" }}", metrics, onRequestSync)
            SecondaryAction("复杂功能", metrics, onAdvanced)
        }
    } else {
        Row(
            modifier = Modifier.fillMaxWidth(),
            horizontalArrangement = Arrangement.spacedBy(6.dp),
        ) {
            Box(Modifier.weight(1f)) {
                PrimaryAction("同步", metrics, onRequestSync)
            }
            Box(Modifier.weight(1f)) {
                SecondaryAction("复杂功能", metrics, onAdvanced)
            }
        }
    }
}

@Composable
private fun PrimaryAction(label: String, metrics: WearLayoutMetrics, onClick: () -> Unit) {
    Box(
        modifier = Modifier
            .fillMaxWidth()
            .background(WearColors.Mint, RoundedCornerShape(18.dp))
            .clickable(onClick = onClick)
            .padding(horizontal = 8.dp, vertical = 9.dp),
        contentAlignment = Alignment.Center,
    ) {
        Text(
            label,
            color = WearColors.Background,
            fontSize = metrics.bodySizeSp.sp,
            fontWeight = FontWeight.Bold,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
        )
    }
}

@Composable
private fun SecondaryAction(label: String, metrics: WearLayoutMetrics, onClick: () -> Unit) {
    Box(
        modifier = Modifier
            .fillMaxWidth()
            .background(WearColors.SurfaceRaised, RoundedCornerShape(18.dp))
            .border(1.dp, WearColors.Divider, RoundedCornerShape(18.dp))
            .clickable(onClick = onClick)
            .padding(horizontal = 8.dp, vertical = 9.dp),
        contentAlignment = Alignment.Center,
    ) {
        Text(
            label,
            color = WearColors.TextPrimary,
            fontSize = metrics.bodySizeSp.sp,
            fontWeight = FontWeight.SemiBold,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
        )
    }
}

@Composable
private fun SectionLabel(label: String, metrics: WearLayoutMetrics) {
    Text(
        label,
        color = WearColors.TextMuted,
        fontSize = (metrics.bodySizeSp - 1f).sp,
        fontWeight = FontWeight.Bold,
        modifier = Modifier.padding(top = 4.dp),
    )
}

@Composable
private fun EventRow(
    event: WearEvent,
    days: Long?,
    metrics: WearLayoutMetrics,
    shape: RoundedCornerShape,
    onClick: () -> Unit,
) {
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .background(WearColors.Surface, shape)
            .clickable(onClick = onClick)
            .padding(horizontal = 10.dp, vertical = 8.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Text(event.emoji, fontSize = 18.sp)
        Spacer(Modifier.width(7.dp))
        Column(Modifier.weight(1f)) {
            Text(
                event.title,
                color = WearColors.TextPrimary,
                fontSize = metrics.bodySizeSp.sp,
                fontWeight = FontWeight.SemiBold,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
            )
            val dayLabel = when {
                days == null -> "日期待定"
                days == 0L -> "今天"
                days > 0L -> "还有 $days 天"
                else -> "已过 ${-days} 天"
            }
            Text(
                dayLabel,
                color = if (days == 0L) WearColors.Amber else WearColors.TextMuted,
                fontSize = (metrics.bodySizeSp - 2f).sp,
                maxLines = 1,
            )
        }
    }
}

@Composable
private fun MilestoneRow(entry: MilestoneEntry, metrics: WearLayoutMetrics, shape: RoundedCornerShape) {
    Column(
        modifier = Modifier
            .fillMaxWidth()
            .background(WearColors.Surface, shape)
            .padding(horizontal = 10.dp, vertical = 8.dp),
    ) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Text("⚑", color = WearColors.Amber, fontSize = 14.sp)
            Spacer(Modifier.width(6.dp))
            Text(
                entry.milestone.label,
                color = WearColors.TextPrimary,
                fontSize = metrics.bodySizeSp.sp,
                fontWeight = FontWeight.SemiBold,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
            )
        }
        Text(
            "${entry.eventTitle} · ${entry.days?.let { if (it >= 0) "还有 $it 天" else "已过 ${-it} 天" } ?: ""}",
            color = WearColors.TextMuted,
            fontSize = (metrics.bodySizeSp - 2f).sp,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
        )
    }
}

@Composable
private fun EmptyCard(label: String, metrics: WearLayoutMetrics, shape: RoundedCornerShape) {
    Box(
        modifier = Modifier
            .fillMaxWidth()
            .background(WearColors.Surface, shape)
            .padding(12.dp),
    ) {
        Text(label, color = WearColors.TextMuted, fontSize = metrics.bodySizeSp.sp)
    }
}

@Composable
private fun WearEventDetailScreen(
    event: WearEvent?,
    metrics: WearLayoutMetrics,
    onBack: () -> Unit,
) {
    val listState = rememberLazyListState()
    val scope = rememberCoroutineScope()
    val focusRequester = remember { FocusRequester() }
    LaunchedEffect(Unit) { focusRequester.requestFocus() }
    Box(
        modifier = Modifier
            .fillMaxSize()
            .background(WearColors.Background)
            .focusRequester(focusRequester)
            .focusable()
            .onRotaryScrollEvent { scroll ->
                scope.launch { listState.animateScrollBy(scroll.verticalScrollPixels) }
                true
            }
            .onPreviewKeyEvent { key ->
                if (key.type == KeyEventType.KeyDown && key.key == Key.Back) {
                    onBack()
                    true
                } else false
            },
    ) {
        if (event == null) {
            Text("没有选中事件", color = WearColors.TextMuted, modifier = Modifier.padding(20.dp))
        } else {
        val zone = ZoneId.systemDefault()
        LazyColumn(
            state = listState,
            contentPadding = PaddingValues(
                start = metrics.horizontalPaddingDp.dp,
                end = metrics.horizontalPaddingDp.dp,
                top = metrics.topPaddingDp.dp,
                bottom = metrics.bottomPaddingDp.dp,
            ),
            verticalArrangement = Arrangement.spacedBy(8.dp),
        ) {
            item {
                Text(event.emoji, fontSize = 30.sp)
            }
            item {
                Text(
                    event.title,
                    color = WearColors.TextPrimary,
                    fontSize = (metrics.titleSizeSp + 2f).sp,
                    fontWeight = FontWeight.ExtraBold,
                    lineHeight = (metrics.titleSizeSp + 5f).sp,
                    maxLines = 4,
                    overflow = TextOverflow.Ellipsis,
                )
            }
            item {
                val target = WearHomePlanner.build(listOf(event))
                Text(
                    target.today.headline,
                    color = WearColors.Amber,
                    fontSize = metrics.titleSizeSp.sp,
                    fontWeight = FontWeight.Bold,
                )
            }
            item {
                Text(
                    "目标日期：${formatTarget(event.targetAt, zone)}",
                    color = WearColors.TextMuted,
                    fontSize = metrics.bodySizeSp.sp,
                )
            }
            if (event.note.isNotEmpty()) {
                item {
                    Text(
                        event.note,
                        color = WearColors.TextPrimary,
                        fontSize = metrics.bodySizeSp.sp,
                        maxLines = 8,
                        overflow = TextOverflow.Ellipsis,
                    )
                }
            }
            if (event.milestones.isNotEmpty()) {
                item { SectionLabel("里程碑", metrics) }
                items(event.milestones.size, key = { "detail-milestone-$it" }) { index ->
                    val milestone = event.milestones[index]
                    EmptyCard("${milestone.label} · ${formatTarget(milestone.targetAt, zone)}", metrics, RoundedCornerShape(metrics.cornerRadiusDp.dp))
                }
            }
            item {
                SecondaryAction("返回首页", metrics, onBack)
            }
        }
        }
    }
}

@Composable
private fun WearAdvancedScreen(
    snapshot: WearCacheSnapshot,
    metrics: WearLayoutMetrics,
    onBack: () -> Unit,
    onRequestSync: () -> Unit,
    onResolveConflict: (String, String) -> Unit,
) {
    val listState = rememberLazyListState()
    val focusRequester = remember { FocusRequester() }
    LaunchedEffect(Unit) { focusRequester.requestFocus() }
    Box(
        modifier = Modifier
            .fillMaxSize()
            .background(WearColors.Background)
            .focusRequester(focusRequester)
            .focusable()
            .onPreviewKeyEvent { key ->
                if (key.type == KeyEventType.KeyDown && key.key == Key.Back) {
                    onBack()
                    true
                } else false
            },
    ) {
        LazyColumn(
            state = listState,
            contentPadding = PaddingValues(
                start = metrics.horizontalPaddingDp.dp,
                end = metrics.horizontalPaddingDp.dp,
                top = metrics.topPaddingDp.dp,
                bottom = metrics.bottomPaddingDp.dp,
            ),
            verticalArrangement = Arrangement.spacedBy(7.dp),
        ) {
            item { SectionLabel("复杂功能 · 同步", metrics) }
            item {
                InfoCard(
                    title = "同步状态",
                    value = snapshot.status.label,
                    metrics = metrics,
                    accent = statusColor(snapshot.status),
                )
            }
            item {
                InfoCard(
                    title = "本地版本",
                    value = "rev ${snapshot.revision} · ${snapshot.events.size} 条",
                    metrics = metrics,
                )
            }
            item {
                InfoCard(
                    title = "待上传操作",
                    value = "${snapshot.pendingOps.size} 项",
                    metrics = metrics,
                )
            }
            item {
                InfoCard(
                    title = "资源校验",
                    value = "${snapshot.resourceDigests.size} 个已校验资源",
                    metrics = metrics,
                )
            }
            item {
                InfoCard(
                    title = "离线缓存",
                    value = snapshot.cachedAt.ifEmpty { "尚未同步" },
                    metrics = metrics,
                )
            }
            if (snapshot.conflicts.isNotEmpty()) {
                item { SectionLabel("冲突 (${snapshot.conflicts.size})", metrics) }
                items(snapshot.conflicts.size, key = { "conflict-$it" }) { index ->
                    val conflict: WearConflict = snapshot.conflicts[index]
                    Column(
                        modifier = Modifier
                            .fillMaxWidth()
                            .background(WearColors.Surface, RoundedCornerShape(metrics.cornerRadiusDp.dp))
                            .padding(10.dp),
                    ) {
                        Text(
                            conflict.eventId.ifEmpty { conflict.conflictId },
                            color = WearColors.TextPrimary,
                            fontSize = metrics.bodySizeSp.sp,
                            fontWeight = FontWeight.Bold,
                            maxLines = 2,
                            overflow = TextOverflow.Ellipsis,
                        )
                        Text(
                            "手机 rev ${conflict.remoteRevision} · 本地 rev ${conflict.localRevision}",
                            color = WearColors.TextMuted,
                            fontSize = (metrics.bodySizeSp - 2f).sp,
                        )
                        Spacer(Modifier.height(5.dp))
                        Row(horizontalArrangement = Arrangement.spacedBy(5.dp)) {
                            Box(Modifier.weight(1f)) {
                                SecondaryAction("保留本地", metrics) {
                                    onResolveConflict(conflict.conflictId, "keepLocal")
                                }
                            }
                            Box(Modifier.weight(1f)) {
                                PrimaryAction("采用手机", metrics) {
                                    onResolveConflict(conflict.conflictId, "keepRemote")
                                }
                            }
                        }
                    }
                }
            }
            item { PrimaryAction("立即同步", metrics, onRequestSync) }
            item { SecondaryAction("返回首页", metrics, onBack) }
        }
    }
}

@Composable
private fun InfoCard(
    title: String,
    value: String,
    metrics: WearLayoutMetrics,
    accent: Color = WearColors.TextPrimary,
) {
    Column(
        modifier = Modifier
            .fillMaxWidth()
            .background(WearColors.Surface, RoundedCornerShape(metrics.cornerRadiusDp.dp))
            .padding(horizontal = 10.dp, vertical = 7.dp),
    ) {
        Text(title, color = WearColors.TextMuted, fontSize = (metrics.bodySizeSp - 2f).sp)
        Text(
            value,
            color = accent,
            fontSize = metrics.bodySizeSp.sp,
            fontWeight = FontWeight.SemiBold,
            maxLines = 2,
            overflow = TextOverflow.Ellipsis,
        )
    }
}

private fun statusColor(status: WearSyncStatus): Color = when (status) {
    WearSyncStatus.SYNCED -> WearColors.Mint
    WearSyncStatus.CONFLICT_PENDING, WearSyncStatus.REVISION_MISMATCH -> WearColors.Coral
    WearSyncStatus.INTEGRITY_FAILURE -> WearColors.Coral
    WearSyncStatus.PENDING_UPLOAD -> WearColors.Amber
    WearSyncStatus.OFFLINE_CACHED -> WearColors.TextMuted
}

private fun formatTarget(raw: String, zone: ZoneId): String {
    val instant = runCatching {
        io.github.hailingudhhd.countdown_days.wear.model.WearTime.parse(raw, zone)
    }.getOrNull() ?: return raw
    return runCatching {
        DateTimeFormatter.ofPattern("yyyy-MM-dd HH:mm").withZone(zone).format(instant)
    }.getOrDefault(raw)
}
