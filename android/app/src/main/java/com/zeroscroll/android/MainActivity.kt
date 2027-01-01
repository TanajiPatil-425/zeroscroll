package com.zeroscroll.android

import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.BackHandler
import androidx.activity.compose.setContent
import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.background
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.weight
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.darkColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalClipboardManager
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.zIndex
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import kotlinx.coroutines.delay

class MainActivity : ComponentActivity() {
    private lateinit var appState: AppState

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        appState = AppState(applicationContext)
        appState.handleIncomingDeepLink(intent?.data)
        setContent {
            MaterialTheme(colorScheme = darkColorScheme()) {
                ZeroScrollScreen(appState)
            }
        }
    }

    override fun onNewIntent(intent: android.content.Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        appState.handleIncomingDeepLink(intent.data)
    }

    override fun onResume() {
        super.onResume()
        appState.syncBackgroundAudioService()
        appState.startTracking()
    }

    override fun onPause() {
        appState.stopTracking()
        super.onPause()
    }
}

@Composable
private fun ZeroScrollScreen(appState: AppState) {
    var menuPlatform by remember { mutableStateOf<PlatformTab?>(null) }
    var copiedPlatform by remember { mutableStateOf<PlatformTab?>(null) }
    val clipboard = LocalClipboardManager.current
    val activePlatform = appState.activeWebPlatform
    val shouldCollapse = appState.autoHideTopBarEnabled &&
        appState.isTopBarCollapsed &&
        appState.selectedTab != PlatformTab.FOCUS &&
        !appState.gatePresented

    LaunchedEffect(appState.pendingNavigation?.id) {
        val request = appState.pendingNavigation ?: return@LaunchedEffect
        val view = appState.webView(request.platform)
        if (view != null) {
            view.loadUrl(request.url)
            appState.consumeNavigation(request.id)
        }
    }
    LaunchedEffect(appState.gateGeneration) {
        if (!appState.gatePresented) return@LaunchedEffect
        while (appState.gateCountdown > 0 && appState.gatePresented) {
            delay(1_000)
            if (appState.gatePresented) appState.advanceEntryGateCountdown()
        }
    }
    LaunchedEffect(copiedPlatform) {
        if (copiedPlatform != null) {
            delay(1_500)
            copiedPlatform = null
        }
    }

    BackHandler(
        enabled = appState.selectedTab != PlatformTab.FOCUS &&
            appState.canGoBack[activePlatform] == true
    ) {
        appState.goBack()
    }

    Column(
        modifier = Modifier
            .fillMaxSize()
            .background(Color.Black)
    ) {
        if (shouldCollapse) {
            CollapsedBar(appState, activePlatform)
        } else {
            TopBar(
                appState = appState,
                activePlatform = activePlatform,
                copiedPlatform = copiedPlatform,
                menuPlatform = menuPlatform,
                onMenuPlatform = { menuPlatform = it },
                onCopied = { copiedPlatform = it },
                clipboard = clipboard
            )
        }

        Box(
            modifier = Modifier
                .fillMaxSize()
                .weight(1f)
                .navigationBarsPadding()
                .background(Color.Black)
        ) {
            CleanWebView(
                appState = appState,
                platform = PlatformTab.YOUTUBE,
                visible = appState.selectedTab == PlatformTab.YOUTUBE,
                modifier = Modifier.fillMaxSize()
            ) { collapsed ->
                if (appState.activeWebPlatform == PlatformTab.YOUTUBE) {
                    appState.updateTopBarCollapsed(collapsed)
                }
            }
            CleanWebView(
                appState = appState,
                platform = PlatformTab.INSTAGRAM,
                visible = appState.selectedTab == PlatformTab.INSTAGRAM,
                modifier = Modifier.fillMaxSize()
            ) { collapsed ->
                if (appState.activeWebPlatform == PlatformTab.INSTAGRAM) {
                    appState.updateTopBarCollapsed(collapsed)
                }
            }

            if (appState.selectedTab == PlatformTab.FOCUS) {
                FocusSettings(appState, Modifier.fillMaxSize())
            } else {
                appState.loadErrorMessages[activePlatform]?.let { message ->
                    ErrorOverlay(message) { appState.reloadClean(activePlatform) }
                }
                if (appState.isPlatformLocked(activePlatform) && !appState.gatePresented) {
                    LockOverlay(appState)
                }
            }

            if (appState.gatePresented) {
                EntryGate(appState, Modifier.fillMaxSize())
            } else if (appState.guardrailVisible) {
                GuardrailBanner(
                    appState = appState,
                    modifier = Modifier
                        .align(Alignment.TopCenter)
                        .fillMaxWidth()
                        .zIndex(2f)
                )
            }
        }
    }
}

@OptIn(ExperimentalFoundationApi::class)
@Composable
private fun TopBar(
    appState: AppState,
    activePlatform: PlatformTab,
    copiedPlatform: PlatformTab?,
    menuPlatform: PlatformTab?,
    onMenuPlatform: (PlatformTab?) -> Unit,
    onCopied: (PlatformTab?) -> Unit,
    clipboard: androidx.compose.ui.platform.ClipboardManager
) {
    Column(
        modifier = Modifier
            .fillMaxWidth()
            .background(Color(0xFF080808))
            .statusBarsPadding()
    ) {
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .height(52.dp)
                .padding(horizontal = 4.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(1.dp)
        ) {
            NavControl("Back", "‹", appState.canGoBack[activePlatform] == true) {
                appState.goBack()
            }
            NavControl("Forward", "›", appState.canGoForward[activePlatform] == true) {
                appState.goForward()
            }
            NavControl("Home", "⌂", appState.selectedTab != PlatformTab.FOCUS) {
                appState.goHome(activePlatform)
            }
            NavControl("Reload", "↻", appState.selectedTab != PlatformTab.FOCUS) {
                appState.reloadClean(activePlatform)
            }

            Spacer(
                Modifier
                    .padding(horizontal = 3.dp)
                    .size(width = 1.dp, height = 22.dp)
                    .background(Color.White.copy(alpha = 0.22f))
            )

            PlatformControl(
                appState = appState,
                platform = PlatformTab.YOUTUBE,
                selected = appState.selectedTab == PlatformTab.YOUTUBE,
                menuPlatform = menuPlatform,
                onMenuPlatform = onMenuPlatform,
                onOpenYouTubeMusic = { appState.requestTransientNavigation(
                    PlatformTab.YOUTUBE,
                    "https://music.youtube.com"
                ) },
                onCopy = {
                    val url = appState.webView(PlatformTab.YOUTUBE)?.url
                    if (!url.isNullOrBlank()) {
                        clipboard.setText(AnnotatedString(url))
                        onCopied(PlatformTab.YOUTUBE)
                    }
                },
                onReload = { appState.reloadClean(PlatformTab.YOUTUBE) }
            )
            PlatformControl(
                appState = appState,
                platform = PlatformTab.INSTAGRAM,
                selected = appState.selectedTab == PlatformTab.INSTAGRAM,
                menuPlatform = menuPlatform,
                onMenuPlatform = onMenuPlatform,
                onOpenYouTubeMusic = {},
                onCopy = {
                    val url = appState.webView(PlatformTab.INSTAGRAM)?.url
                    if (!url.isNullOrBlank()) {
                        clipboard.setText(AnnotatedString(url))
                        onCopied(PlatformTab.INSTAGRAM)
                    }
                },
                onReload = { appState.reloadClean(PlatformTab.INSTAGRAM) }
            )
            FocusControl(appState)

            val pillText = if (copiedPlatform == activePlatform) {
                "Copied"
            } else {
                "${if (activePlatform == PlatformTab.YOUTUBE) "YT" else "IG"} • " +
                    appState.formattedMinutes(activePlatform)
            }
            Text(
                pillText,
                modifier = Modifier
                    .clip(CircleShape)
                    .background(usageBackground(appState.usageLevel))
                    .padding(horizontal = 7.dp, vertical = 7.dp),
                color = usageForeground(appState.usageLevel),
                fontSize = 10.sp,
                fontWeight = FontWeight.SemiBold,
                maxLines = 1,
                softWrap = false
            )
        }
        Spacer(Modifier.fillMaxWidth().height(1.dp).background(Color.White.copy(alpha = 0.11f)))
    }
}

@Composable
@OptIn(ExperimentalFoundationApi::class)
private fun CollapsedBar(appState: AppState, platform: PlatformTab) {
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .background(Color(0xFF080808))
            .statusBarsPadding()
            .height(42.dp)
            .padding(horizontal = 12.dp),
        horizontalArrangement = Arrangement.End,
        verticalAlignment = Alignment.CenterVertically
    ) {
        Text(
            "${if (platform == PlatformTab.YOUTUBE) "YT" else "IG"} • " +
                "${appState.formattedMinutes(platform)}  ▾",
            modifier = Modifier
                .clip(CircleShape)
                .background(usageBackground(appState.usageLevel))
                .combinedClickable(
                    onClick = { appState.updateTopBarCollapsed(false) },
                    onLongClick = { appState.updateTopBarCollapsed(false) }
                )
                .padding(horizontal = 11.dp, vertical = 8.dp),
            color = usageForeground(appState.usageLevel),
            fontSize = 11.sp,
            fontWeight = FontWeight.SemiBold,
            maxLines = 1
        )
    }
}

@Composable
@OptIn(ExperimentalFoundationApi::class)
private fun NavControl(
    label: String,
    glyph: String,
    enabled: Boolean,
    action: () -> Unit
) {
    Box(
        modifier = Modifier
            .size(width = 31.dp, height = 40.dp)
            .clip(RoundedCornerShape(8.dp))
            .background(Color.Transparent)
            .combinedClickable(enabled = enabled, onClick = action)
            .semantics { contentDescription = label },
        contentAlignment = Alignment.Center
    ) {
        Text(
            glyph,
            color = if (enabled) Color.White else Color.White.copy(alpha = 0.3f),
            fontSize = if (label == "Home") 23.sp else 25.sp,
            maxLines = 1
        )
    }
}

@OptIn(ExperimentalFoundationApi::class)
@Composable
private fun PlatformControl(
    appState: AppState,
    platform: PlatformTab,
    selected: Boolean,
    menuPlatform: PlatformTab?,
    onMenuPlatform: (PlatformTab?) -> Unit,
    onOpenYouTubeMusic: () -> Unit,
    onCopy: () -> Unit,
    onReload: () -> Unit
) {
    Box {
        Box(
            modifier = Modifier
                .size(width = 32.dp, height = 40.dp)
                .clip(RoundedCornerShape(8.dp))
                .combinedClickable(
                    onClick = { appState.selectTab(platform) },
                    onLongClick = { if (selected) onMenuPlatform(platform) }
                )
                .semantics { contentDescription = platformLabel(platform) },
            contentAlignment = Alignment.Center
        ) {
            Text(
                if (platform == PlatformTab.YOUTUBE) "▶" else "◎",
                color = if (selected) Color.White else Color.White.copy(alpha = 0.48f),
                fontSize = if (platform == PlatformTab.YOUTUBE) 17.sp else 21.sp,
                fontWeight = FontWeight.SemiBold
            )
        }
        DropdownMenu(
            expanded = menuPlatform == platform,
            onDismissRequest = { onMenuPlatform(null) }
        ) {
            DropdownMenuItem(
                text = { Text("Copy Current Link") },
                onClick = {
                    onCopy()
                    onMenuPlatform(null)
                }
            )
            DropdownMenuItem(
                text = { Text("Reload Clean") },
                onClick = {
                    onReload()
                    onMenuPlatform(null)
                }
            )
            if (platform == PlatformTab.YOUTUBE) {
                DropdownMenuItem(
                    text = { Text("Open YouTube Music") },
                    onClick = {
                        onOpenYouTubeMusic()
                        onMenuPlatform(null)
                    }
                )
            }
        }
    }
}

@Composable
@OptIn(ExperimentalFoundationApi::class)
private fun FocusControl(appState: AppState) {
    Box(
        modifier = Modifier
            .size(width = 32.dp, height = 40.dp)
            .clip(RoundedCornerShape(8.dp))
            .combinedClickable(onClick = { appState.selectTab(PlatformTab.FOCUS) })
            .semantics { contentDescription = "Focus" },
        contentAlignment = Alignment.Center
    ) {
        Text(
            "☷",
            color = if (appState.selectedTab == PlatformTab.FOCUS) {
                Color.White
            } else {
                Color.White.copy(alpha = 0.48f)
            },
            fontSize = 20.sp
        )
    }
}

@Composable
private fun EntryGate(appState: AppState, modifier: Modifier = Modifier) {
    Column(
        modifier = modifier
            .background(Color(0xF5000000))
            .padding(24.dp),
        verticalArrangement = Arrangement.Center,
        horizontalAlignment = Alignment.CenterHorizontally
    ) {
        Text("Ⅱ", color = Color.White.copy(alpha = 0.8f), fontSize = 36.sp)
        Spacer(Modifier.height(16.dp))
        Text(
            "What are you here for?",
            color = Color.White,
            fontSize = 22.sp,
            fontWeight = FontWeight.SemiBold
        )
        Spacer(Modifier.height(12.dp))
        Text(
            if (appState.gateCountdown == 0) "A moment to choose intentionally."
            else "Brief pause • ${appState.gateCountdown}",
            color = Color.White.copy(alpha = 0.65f)
        )
        Spacer(Modifier.height(20.dp))
        val platform = appState.activeWebPlatform
        if (platform == PlatformTab.YOUTUBE) {
            GateButton("Subscriptions", appState.gateCountdown == 0) {
                appState.launchYouTubeEntry(YouTubeStartPage.SUBSCRIPTIONS)
            }
            GateButton("Search", appState.gateCountdown == 0) {
                appState.launchYouTubeEntry(YouTubeStartPage.SEARCH)
            }
        } else {
            GateButton("Messages", appState.gateCountdown == 0) {
                appState.launchInstagramEntry(InstagramStartPage.MESSAGES)
            }
        }
        GateButton("Continue", appState.gateCountdown == 0) {
            appState.dismissEntryGate()
        }
    }
}

@Composable
private fun GateButton(title: String, enabled: Boolean, action: () -> Unit) {
    Button(
        onClick = action,
        enabled = enabled,
        modifier = Modifier.fillMaxWidth(0.82f).padding(vertical = 4.dp),
        colors = ButtonDefaults.buttonColors(
            containerColor = Color(0xFF252525),
            contentColor = Color.White,
            disabledContainerColor = Color(0xFF1A1A1A),
            disabledContentColor = Color.Gray
        )
    ) {
        Text(title)
    }
}

@Composable
private fun GuardrailBanner(appState: AppState, modifier: Modifier = Modifier) {
    Column(
        modifier = modifier
            .background(Color(0xF20A0A0A))
            .padding(horizontal = 14.dp, vertical = 10.dp)
    ) {
        Text(
            "15m reached — still intentional?",
            color = Color.White,
            fontWeight = FontWeight.SemiBold
        )
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            BannerAction("Dismiss") { appState.dismissGuardrail() }
            BannerAction("Snooze 1h") { appState.snoozeGuardrail() }
            BannerAction("Switch App") { appState.switchAppFromGuardrail() }
        }
    }
}

@Composable
private fun BannerAction(title: String, action: () -> Unit) {
    androidx.compose.material3.TextButton(onClick = action) {
        Text(title, color = Color.White.copy(alpha = 0.85f), fontSize = 12.sp)
    }
}

@Composable
private fun ErrorOverlay(message: String, retry: () -> Unit) {
    Column(
        modifier = Modifier
            .fillMaxSize()
            .background(Color(0xF5000000))
            .padding(28.dp),
        verticalArrangement = Arrangement.Center,
        horizontalAlignment = Alignment.CenterHorizontally
    ) {
        Text("◌", color = Color.White.copy(alpha = 0.7f), fontSize = 32.sp)
        Spacer(Modifier.height(12.dp))
        Text(message, color = Color.White.copy(alpha = 0.8f), textAlign = TextAlign.Center)
        Spacer(Modifier.height(10.dp))
        Button(onClick = retry) { Text("Retry") }
    }
}

@Composable
private fun LockOverlay(appState: AppState) {
    Column(
        modifier = Modifier.fillMaxSize().background(Color(0xF7000000)).padding(28.dp),
        verticalArrangement = Arrangement.Center,
        horizontalAlignment = Alignment.CenterHorizontally
    ) {
        Text(if (appState.sleepModeEnabled) "Sleep mode is on" else "Daily limit reached",
            color = Color.White, fontSize = 21.sp, fontWeight = FontWeight.SemiBold)
        Spacer(Modifier.height(10.dp))
        Text("Your feeds are paused for now.", color = Color.LightGray)
        Spacer(Modifier.height(12.dp))
        Button(onClick = { appState.selectTab(PlatformTab.FOCUS) }) {
            Text("Open Focus")
        }
    }
}

private fun usageForeground(level: UsageLevel): Color = when (level) {
    UsageLevel.NORMAL -> Color.White.copy(alpha = 0.85f)
    UsageLevel.AMBER -> Color(0xFFFFB74D)
    UsageLevel.RED -> Color(0xFFEF5350)
}

private fun usageBackground(level: UsageLevel): Color = when (level) {
    UsageLevel.NORMAL -> Color.White.copy(alpha = 0.08f)
    UsageLevel.AMBER -> Color(0x2AFF9800)
    UsageLevel.RED -> Color(0x2AE53935)
}

private fun platformLabel(platform: PlatformTab): String = when (platform) {
    PlatformTab.YOUTUBE -> "YouTube"
    PlatformTab.INSTAGRAM -> "Instagram"
    PlatformTab.FOCUS -> "Focus"
}
