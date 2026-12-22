package org.classflow.ui.navigation

import androidx.compose.ui.draw.clip
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.clickable
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.School
import androidx.compose.material.icons.filled.ViewAgenda
import androidx.compose.material.icons.filled.ViewWeek
import androidx.compose.material.icons.outlined.School
import androidx.compose.material.icons.outlined.ViewAgenda
import androidx.compose.material.icons.outlined.ViewWeek
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.NavigationBar
import androidx.compose.material3.NavigationBarItem
import androidx.compose.material3.NavigationBarItemDefaults
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import org.classflow.ui.NavigationTab
import org.classflow.ui.components.AdaptiveLayout
import org.classflow.ui.components.LocalAdaptiveLayout
import org.classflow.ui.theme.ClassFlowTheme
import androidx.compose.ui.draw.shadow

private data class TabSpec(
    val tab: NavigationTab,
    val label: String,
    val icon: ImageVector,
    val selectedIcon: ImageVector
)

private fun tabSpecs(showStudyTab: Boolean): List<TabSpec> = buildList {
    add(TabSpec(NavigationTab.AGENDA, "日程", Icons.Outlined.ViewAgenda, Icons.Filled.ViewAgenda))
    add(TabSpec(NavigationTab.TIMETABLE, "课程", Icons.Outlined.ViewWeek, Icons.Filled.ViewWeek))
    if (showStudyTab) {
        add(TabSpec(NavigationTab.STUDY, "学习", Icons.Outlined.School, Icons.Filled.School))
    }
}

/** Android-native adaptive navigation: bottom bar on compact, rail on medium/portrait, floating capsule on expanded landscape. */
@Composable
fun AdaptiveAppShell(
    selectedTab: NavigationTab,
    showStudyTab: Boolean,
    onTabSelected: (NavigationTab) -> Unit,
    onOpenSettings: () -> Unit,
    isWallpaperDark: Boolean = false,
    modifier: Modifier = Modifier,
    content: @Composable () -> Unit
) {
    val layout = LocalAdaptiveLayout.current
    val tabs = tabSpecs(showStudyTab)

    if (layout.usesFloatingCapsule) {
        AdaptiveFloatingCapsuleShell(
            tabs = tabs,
            selectedTab = selectedTab,
            onTabSelected = onTabSelected,
            onOpenSettings = onOpenSettings,
            isWallpaperDark = isWallpaperDark,
            modifier = modifier,
            content = content
        )
    } else {
        AdaptiveBottomShell(
            tabs = tabs,
            selectedTab = selectedTab,
            onTabSelected = onTabSelected,
            modifier = modifier,
            content = content
        )
    }
}

@Composable
private fun AdaptiveBottomShell(
    tabs: List<TabSpec>,
    selectedTab: NavigationTab,
    onTabSelected: (NavigationTab) -> Unit,
    modifier: Modifier = Modifier,
    content: @Composable () -> Unit
) {
    val colors = ClassFlowTheme.colors
    Scaffold(
        modifier = modifier.fillMaxSize(),
        containerColor = Color.Transparent,
        contentWindowInsets = androidx.compose.foundation.layout.WindowInsets(0, 0, 0, 0),
        bottomBar = {
            NavigationBar(
                containerColor = colors.card.copy(alpha = if (colors.isDark) 0.88f else 0.92f),
                tonalElevation = 0.dp
            ) {
                tabs.forEach { spec ->
                    val selected = selectedTab == spec.tab
                    NavigationBarItem(
                        selected = selected,
                        onClick = { onTabSelected(spec.tab) },
                        icon = {
                            Icon(
                                imageVector = if (selected) spec.selectedIcon else spec.icon,
                                contentDescription = spec.label,
                                modifier = Modifier.size(24.dp)
                            )
                        },
                        label = {
                            Text(
                                text = spec.label,
                                fontSize = 12.sp,
                                fontWeight = if (selected) FontWeight.SemiBold else FontWeight.Medium
                            )
                        },
                        colors = NavigationBarItemDefaults.colors(
                            selectedIconColor = colors.accent,
                            selectedTextColor = colors.accent,
                            indicatorColor = colors.fillStrong,
                            unselectedIconColor = colors.textSecondary,
                            unselectedTextColor = colors.textSecondary
                        )
                    )
                }
            }
        }
    ) { innerPadding ->
        Box(
            modifier = Modifier
                .fillMaxSize()
                .padding(innerPadding)
                .statusBarsPadding()
        ) {
            content()
        }
    }
}

@Composable
private fun AdaptiveFloatingCapsuleShell(
    tabs: List<TabSpec>,
    selectedTab: NavigationTab,
    onTabSelected: (NavigationTab) -> Unit,
    onOpenSettings: () -> Unit,
    isWallpaperDark: Boolean,
    modifier: Modifier = Modifier,
    content: @Composable () -> Unit
) {
    val colors = ClassFlowTheme.colors
    val darkChrome = isWallpaperDark
    val selectedColor = if (darkChrome) Color(0xFF0A84FF) else Color(0xFF007AFF)
    val idleTextColor = if (darkChrome) Color.White.copy(alpha = 0.78f) else Color(0xFF6E6E73)
    // mirrors macOS WakeUpTabBar: Capsule().fill(.regularMaterial) + primary 12% hairline + shadow
    val capsuleFill = if (darkChrome) Color(0xFF232323).copy(alpha = 0.96f) else Color(0xFFF1F1F1).copy(alpha = 0.97f)
    val capsuleBorder = if (darkChrome) Color.White.copy(alpha = 0.12f) else Color.Black.copy(alpha = 0.10f)
    val capsuleShape = RoundedCornerShape(24.dp)
    val itemShape = RoundedCornerShape(20.dp)
    Box(modifier = modifier.fillMaxSize()) {
        Box(
            modifier = Modifier
                .fillMaxSize()
                .statusBarsPadding()
                .navigationBarsPadding()
        ) {
            content()
        }
        Box(
            modifier = Modifier
                .align(Alignment.BottomCenter)
                .navigationBarsPadding()
                .padding(bottom = 12.dp, start = 16.dp, end = 16.dp)
                .shadow(
                    elevation = 12.dp,
                    shape = capsuleShape,
                    clip = false,
                    ambientColor = Color.Black.copy(alpha = 0.14f),
                    spotColor = Color.Black.copy(alpha = 0.14f)
                )
                .clip(capsuleShape)
                .background(capsuleFill, capsuleShape)
                .border(0.6.dp, capsuleBorder, capsuleShape)
        ) {
            Row(
                modifier = Modifier
                    .height(48.dp)
                    .padding(horizontal = 4.dp),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(6.dp)
            ) {
                tabs.forEach { spec ->
                    val selected = selectedTab == spec.tab
                    // 48dp full-height touch target with the macOS 40dp selected pill inset 4dp.
                    Box(
                        modifier = Modifier
                            .fillMaxHeight()
                            .widthIn(min = 72.dp)
                            .clickable { onTabSelected(spec.tab) },
                        contentAlignment = Alignment.Center
                    ) {
                        Box(
                            modifier = Modifier
                                .height(40.dp)
                                .clip(itemShape)
                                .background(
                                    if (selected) selectedColor.copy(alpha = 0.14f) else Color.Transparent,
                                    itemShape
                                )
                                .padding(horizontal = 18.dp),
                            contentAlignment = Alignment.Center
                        ) {
                            Column(
                                horizontalAlignment = Alignment.CenterHorizontally,
                                verticalArrangement = Arrangement.spacedBy(3.dp)
                            ) {
                                Text(
                                    text = spec.label,
                                    fontSize = 13.sp,
                                    lineHeight = 16.sp,
                                    fontWeight = if (selected) FontWeight.Bold else FontWeight.Medium,
                                    color = if (selected) selectedColor else idleTextColor
                                )
                                Box(
                                    modifier = Modifier
                                        .size(width = 16.dp, height = 2.5.dp)
                                        .clip(RoundedCornerShape(1.25.dp))
                                        .background(if (selected) selectedColor else Color.Transparent)
                                )
                            }
                        }
                    }
                }
            }
        }
    }
}
