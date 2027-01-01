package com.zeroscroll.android

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Card
import androidx.compose.material3.CardDefaults
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Slider
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableLongStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.delay
import java.util.Locale

@Composable
fun FocusSettings(appState: AppState, modifier: Modifier = Modifier) {
    var clock by remember { mutableLongStateOf(System.currentTimeMillis()) }
    var sideloadReset by remember { mutableStateOf(false) }
    LaunchedEffect(Unit) {
        while (true) {
            delay(30_000)
            clock = System.currentTimeMillis()
        }
    }

    LazyColumn(
        modifier = modifier.fillMaxSize(),
        verticalArrangement = Arrangement.spacedBy(12.dp),
        contentPadding = androidx.compose.foundation.layout.PaddingValues(
            start = 16.dp,
            top = 14.dp,
            end = 16.dp,
            bottom = 24.dp
        )
    ) {
        item {
            SectionCard("Why ZeroScroll") {
                Text("Keep what matters", color = Color.White, fontWeight = FontWeight.Medium)
                Text(
                    "Messages and Subscriptions stay easy to reach.",
                    color = Color.LightGray,
                    style = MaterialTheme.typography.bodySmall
                )
                Spacer(Modifier.height(8.dp))
                Text("Strip the noise", color = Color.White, fontWeight = FontWeight.Medium)
                Text(
                    "Shorts, Reels, and ads are filtered while your chosen controls stay adjustable.",
                    color = Color.LightGray,
                    style = MaterialTheme.typography.bodySmall
                )
            }
        }

        item {
            SectionCard("Today") {
                ValueRow("YouTube", appState.formattedMinutes(PlatformTab.YOUTUBE))
                ValueRow("Instagram", appState.formattedMinutes(PlatformTab.INSTAGRAM))
                ActionText("Reset Today’s Usage") {
                    appState.resetTodayUsage()
                }
            }
        }

        item {
            SectionCard("Browsing") {
                SettingRow(
                    "Auto-Hide Top Bar",
                    "Collapse controls while scrolling.",
                    appState.autoHideTopBarEnabled
                ) { appState.autoHideTopBarEnabled = it }
            }
        }

        item {
            SectionCard("Playback") {
                SettingRow(
                    "Background Audio",
                    "Keep YouTube playing when screen locks.",
                    appState.backgroundAudioEnabled
                ) { appState.backgroundAudioEnabled = it }
            }
        }

        item {
            SectionCard("YouTube") {
                PagePicker(
                    "Start page",
                    YouTubeStartPage.entries,
                    YouTubeStartPage.valueOf(appState.preferredYTStartPage),
                    { it.label },
                    appState::setYouTubeStartPage
                )
                SettingRow(
                    "Hide recommendations",
                    enabled = appState.hideYTRecommendations,
                    allowed = !appState.isHardModeToggleDisabled(appState.hideYTRecommendations)
                ) {
                    appState.hideYTRecommendations = it
                }
                SettingRow(
                    "Hide comments",
                    enabled = appState.hideYTComments,
                    allowed = !appState.isHardModeToggleDisabled(appState.hideYTComments)
                ) { appState.hideYTComments = it }
                SettingRow(
                    "Block ads",
                    enabled = appState.blockYTAds,
                    allowed = !appState.isHardModeToggleDisabled(appState.blockYTAds)
                ) { appState.blockYTAds = it }
                SettingRow(
                    "Block end screens",
                    enabled = appState.blockEndScreens,
                    allowed = !appState.isHardModeToggleDisabled(appState.blockEndScreens)
                ) { appState.blockEndScreens = it }
                SettingRow(
                    "Stop feed autoplay",
                    enabled = appState.stopAutoplay,
                    allowed = !appState.isHardModeToggleDisabled(appState.stopAutoplay)
                ) { appState.stopAutoplay = it }
                SettingRow(
                    "Grayscale",
                    enabled = appState.ytGrayscale,
                    allowed = !appState.isHardModeToggleDisabled(appState.ytGrayscale)
                ) { appState.ytGrayscale = it }
            }
        }

        item {
            SectionCard("Instagram") {
                PagePicker(
                    "Start page",
                    InstagramStartPage.entries,
                    InstagramStartPage.valueOf(appState.preferredIGStartPage),
                    { it.label },
                    appState::setInstagramStartPage
                )
                SettingRow(
                    "Hide Explore",
                    enabled = appState.hideIGExplore,
                    allowed = !appState.isHardModeToggleDisabled(appState.hideIGExplore)
                ) { appState.hideIGExplore = it }
                SettingRow(
                    "Hide suggested posts",
                    enabled = appState.hideIGSuggested,
                    allowed = !appState.isHardModeToggleDisabled(appState.hideIGSuggested)
                ) { appState.hideIGSuggested = it }
                SettingRow(
                    "Block ads",
                    enabled = appState.blockIGAds,
                    allowed = !appState.isHardModeToggleDisabled(appState.blockIGAds)
                ) { appState.blockIGAds = it }
                SettingRow(
                    "Hide Stories",
                    enabled = appState.hideIGStories,
                    allowed = !appState.isHardModeToggleDisabled(appState.hideIGStories)
                ) { appState.hideIGStories = it }
                SettingRow(
                    "Hide comments",
                    enabled = appState.hideIGComments,
                    allowed = !appState.isHardModeToggleDisabled(appState.hideIGComments)
                ) { appState.hideIGComments = it }
                SettingRow(
                    "Hide home feed",
                    enabled = appState.hideIGHomeFeed,
                    allowed = !appState.isHardModeToggleDisabled(appState.hideIGHomeFeed)
                ) { appState.hideIGHomeFeed = it }
                SettingRow(
                    "Hide reposts",
                    enabled = appState.hideIGReposts,
                    allowed = !appState.isHardModeToggleDisabled(appState.hideIGReposts)
                ) { appState.hideIGReposts = it }
            }
        }

        item {
            SectionCard("Focus & Sleep") {
                SettingRow(
                    "Intentional Entry Gate",
                    "Brief pause before opening feeds, on launch or after 15 minutes away.",
                    appState.intentionalEntryGateEnabled
                ) { appState.intentionalEntryGateEnabled = it }
                SettingRow(
                    "Hard Mode",
                    "Enabled filters stay locked during an active app session.",
                    appState.hardModeEnabled
                ) { appState.hardModeEnabled = it }
                Column(Modifier.fillMaxWidth().padding(vertical = 8.dp)) {
                    ValueRow(
                        "Daily session cap",
                        if (appState.sessionCapMinutes == 0) "Unlimited"
                        else "${appState.sessionCapMinutes} min"
                    )
                    Slider(
                        value = appState.sessionCapMinutes.toFloat(),
                        onValueChange = { appState.sessionCapMinutes = (it / 5f).toInt() * 5 },
                        valueRange = 0f..180f,
                        steps = 35
                    )
                    Text(
                        "Set to 0 for unlimited access.",
                        style = MaterialTheme.typography.bodySmall,
                        color = Color.LightGray
                    )
                }
                SettingRow("Sleep mode", enabled = appState.sleepModeEnabled) {
                    appState.sleepModeEnabled = it
                }
                HourPicker("Sleep starts", appState.sleepStartHour) {
                    appState.sleepStartHour = it
                }
                HourPicker("Sleep ends", appState.sleepEndHour) {
                    appState.sleepEndHour = it
                }
            }
        }

        item {
            SectionCard("System / Diagnostics") {
                DiagnosticRow("Instagram", appState.diagnostics[PlatformTab.INSTAGRAM], clock)
                DiagnosticRow("YouTube", appState.diagnostics[PlatformTab.YOUTUBE], clock)
                ActionText("Reload Clean") {
                    appState.requestReload(appState.lastActivePlatform)
                }
                Row(
                    modifier = Modifier.fillMaxWidth().padding(vertical = 8.dp),
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    Column(Modifier.weight(1f)) {
                        Text(
                            "Estimate: ${appState.daysSinceSideloadRefresh} " +
                                if (appState.daysSinceSideloadRefresh == 1) "day since refresh"
                                else "days since refresh",
                            color = Color.LightGray,
                            style = MaterialTheme.typography.bodySmall
                        )
                        Text(
                            "Free Apple ID certificates commonly expire after 7 days.",
                            color = Color.Gray,
                            style = MaterialTheme.typography.bodySmall
                        )
                    }
                    androidx.compose.material3.TextButton(onClick = {
                        appState.resetSideloadRefresh()
                        sideloadReset = true
                    }) {
                        Text(if (sideloadReset) "Refreshed Today" else "Reset")
                    }
                }
                Text(
                    "Same-build re-signing is not detected automatically.",
                    color = Color.Gray,
                    style = MaterialTheme.typography.bodySmall
                )
            }
        }
    }
}

@Composable
private fun SectionCard(title: String, content: @Composable ColumnScope.() -> Unit) {
    Card(
        colors = CardDefaults.cardColors(containerColor = Color(0xFF151515)),
        shape = RoundedCornerShape(18.dp),
        modifier = Modifier.fillMaxWidth()
    ) {
        Column(Modifier.padding(horizontal = 16.dp, vertical = 12.dp)) {
            Text(
                title,
                style = MaterialTheme.typography.titleMedium,
                color = Color.White,
                fontWeight = FontWeight.SemiBold
            )
            Spacer(Modifier.height(8.dp))
            content()
        }
    }
}

@Composable
private fun SettingRow(
    title: String,
    description: String? = null,
    enabled: Boolean,
    allowed: Boolean = true,
    onCheckedChange: (Boolean) -> Unit
) {
    Row(
        modifier = Modifier.fillMaxWidth().padding(vertical = 5.dp),
        verticalAlignment = Alignment.CenterVertically
    ) {
        Column(Modifier.weight(1f).padding(end = 12.dp)) {
            Text(title, color = if (allowed) Color.White else Color.Gray)
            if (description != null) {
                Text(
                    description,
                    color = Color.LightGray,
                    style = MaterialTheme.typography.bodySmall
                )
            }
        }
        Switch(
            checked = enabled,
            onCheckedChange = onCheckedChange,
            enabled = allowed
        )
    }
}

@Composable
private fun ValueRow(label: String, value: String) {
    Row(
        modifier = Modifier.fillMaxWidth().padding(vertical = 6.dp),
        horizontalArrangement = Arrangement.SpaceBetween
    ) {
        Text(label, color = Color.White)
        Text(value, color = Color.LightGray)
    }
}

@Composable
private fun ActionText(label: String, action: () -> Unit) {
    androidx.compose.material3.TextButton(onClick = action) {
        Text(label, color = Color.White)
    }
}

@Composable
private fun <T> PagePicker(
    title: String,
    pages: List<T>,
    selected: T,
    label: (T) -> String,
    onSelected: (T) -> Unit
) {
    var expanded by remember { mutableStateOf(false) }
    Row(
        modifier = Modifier.fillMaxWidth().padding(vertical = 8.dp),
        horizontalArrangement = Arrangement.SpaceBetween,
        verticalAlignment = Alignment.CenterVertically
    ) {
        Text(title, color = Color.White)
        androidx.compose.material3.TextButton(onClick = { expanded = true }) {
            Text(label(selected), color = Color.LightGray)
        }
        DropdownMenu(expanded = expanded, onDismissRequest = { expanded = false }) {
            pages.forEach { page ->
                DropdownMenuItem(
                    text = { Text(label(page)) },
                    onClick = {
                        onSelected(page)
                        expanded = false
                    }
                )
            }
        }
    }
}

@Composable
private fun HourPicker(title: String, hour: Int, onSelected: (Int) -> Unit) {
    var expanded by remember { mutableStateOf(false) }
    Row(
        modifier = Modifier.fillMaxWidth().padding(vertical = 4.dp),
        horizontalArrangement = Arrangement.SpaceBetween,
        verticalAlignment = Alignment.CenterVertically
    ) {
        Text(title, color = Color.White)
        androidx.compose.material3.TextButton(onClick = { expanded = true }) {
            Text(String.format(Locale.ROOT, "%02d:00", hour), color = Color.LightGray)
        }
        DropdownMenu(expanded = expanded, onDismissRequest = { expanded = false }) {
            (0..23).forEach { selectedHour ->
                DropdownMenuItem(
                    text = { Text(String.format(Locale.ROOT, "%02d:00", selectedHour)) },
                    onClick = {
                        onSelected(selectedHour)
                        expanded = false
                    }
                )
            }
        }
    }
}

@Composable
private fun DiagnosticRow(name: String, diagnostic: FilterDiagnostic?, now: Long) {
    val summary = when {
        diagnostic == null -> "Waiting for status"
        now - diagnostic.timestamp > 5 * 60_000L ->
            "Stale • ${diagnostic.hiddenCount} hidden • ${diagnostic.navSlots} slots"
        now - diagnostic.timestamp < 60_000L ->
            "Active • ${diagnostic.hiddenCount} hidden • ${diagnostic.navSlots} slots • just now"
        else ->
            "Active • ${diagnostic.hiddenCount} hidden • ${diagnostic.navSlots} slots • " +
                "${(now - diagnostic.timestamp) / 60_000L}m ago"
    }
    ValueRow(name, summary)
}
