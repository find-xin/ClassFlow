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
import androidx.compose.foundation.layout.Spacer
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
import androidx.compose.material.icons.outlined.Settings
import androidx.compose.material.icons.outlined.ViewAgenda
import androidx.compose.material.icons.outlined.ViewWeek
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.NavigationBar
import androidx.compose.material3.NavigationBarItem
import androidx.compose.material3.NavigationBarItemDefaults
import androidx.compose.material3.NavigationRail
import androidx.compose.material3.NavigationRailItem
import androidx.compose.material3.NavigationRailItemDefaults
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
import org.classflow.ui.components.glassPillBorder
import org.classflow.ui.components.glassPillBrush
import org.classflow.ui.components.glassSheenBrush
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
    modifier: Modifier = Modifier,
    content: @Composable () -> Unit
) {
    val layout = LocalAdaptiveLayout.current
    val tabs = tabSpecs(showStudyTab)

    when {
        layout.usesFloatingCapsule -> AdaptiveFloatingCapsuleShell(
            tabs = tabs,
            selectedTab = selectedTab,
            onTabSelected = onTabSelected,
            onOpenSettings = onOpenSettings,
            modifier = modifier,
            content = content
        )
        layout.usesNavigationRail -> AdaptiveRailShell(
            layout = layout,
            tabs = tabs,
            selectedTab = selectedTab,
            onTabSelected = onTabSelected,
            onOpenSettings = onOpenSettings,
            modifier = modifier,
            content = content
        )
        else -> AdaptiveBottomShell(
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
private fun AdaptiveRailShell(
    layout: AdaptiveLayout,
    tabs: List<TabSpec>,
    selectedTab: NavigationTab,
    onTabSelected: (NavigationTab) -> Unit,
    onOpenSettings: () -> Unit,
    modifier: Modifier = Modifier,
    content: @Composable () -> Unit
) {
    val colors = ClassFlowTheme.colors
    Row(modifier = modifier.fillMaxSize()) {
        NavigationRail(
            modifier = Modifier
                .fillMaxHeight()
                .statusBarsPadding()
                .navigationBarsPadding(),
            containerColor = colors.card.copy(alpha = if (colors.isDark) 0.86f else 0.90f),
            contentColor = colors.textPrimary,
            windowInsets = androidx.compose.foundation.layout.WindowInsets(0, 0, 0, 0),
            header = {
                Text(
                    text = "课流",
                    fontSize = 12.sp,
                    fontWeight = FontWeight.Bold,
                    color = colors.accent,
                    modifier = Modifier.padding(vertical = 10.dp)
                )
            }
        ) {
            Spacer(Modifier.height(8.dp))
            tabs.forEach { spec ->
                val selected = selectedTab == spec.tab
                NavigationRailItem(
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
                    colors = NavigationRailItemDefaults.colors(
                        selectedIconColor = colors.accent,
                        selectedTextColor = colors.accent,
                        indicatorColor = colors.fillStrong,
                        unselectedIconColor = colors.textSecondary,
                        unselectedTextColor = colors.textSecondary
                    )
                )
            }
            Spacer(Modifier.height(16.dp))
            IconButton(onClick = onOpenSettings, modifier = Modifier.size(48.dp)) {
                Icon(
                    imageVector = Icons.Outlined.Settings,
                    contentDescription = "设置",
                    tint = colors.textSecondary,
                    modifier = Modifier.size(24.dp)
                )
            }
        }
        Box(
            modifier = Modifier
                .weight(1f)
                .fillMaxHeight()
                .statusBarsPadding()
                .navigationBarsPadding()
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
    modifier: Modifier = Modifier,
    content: @Composable () -> Unit
) {
    val colors = ClassFlowTheme.colors
    val capsuleShape = RoundedCornerShape(20.dp)
    val itemShape = RoundedCornerShape(16.dp)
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
                .shadow(14.dp, capsuleShape, clip = false)
                .clip(capsuleShape)
                .background(glassPillBrush(colors.isDark), capsuleShape)
                .background(glassSheenBrush(colors.isDark), capsuleShape)
                .border(0.6.dp, glassPillBorder(colors.isDark), capsuleShape)
        ) {
            Row(
                modifier = Modifier.padding(4.dp),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = androidx.compose.foundation.layout.Arrangement.spacedBy(6.dp)
            ) {
                tabs.forEach { spec ->
                    val selected = selectedTab == spec.tab
                    Box(
                        modifier = Modifier
                            .height(32.dp)
                            .widthIn(min = 62.dp)
                            .clip(itemShape)
                            .background(
                                if (selected) colors.accent.copy(alpha = 0.14f) else Color.Transparent
                            )
                            .clickable { onTabSelected(spec.tab) }
                            .padding(horizontal = 18.dp),
                        contentAlignment = Alignment.Center
                    ) {
                        Text(
                            text = spec.label,
                            fontSize = 13.sp,
                            lineHeight = 16.sp,
                            fontWeight = if (selected) FontWeight.Bold else FontWeight.Medium,
                            color = if (selected) colors.accent else colors.textSecondary
                        )
                        if (selected) {
                            Box(
                                modifier = Modifier
                                    .align(Alignment.BottomCenter)
                                    .padding(bottom = 2.dp)
                                    .size(width = 16.dp, height = 2.5.dp)
                                    .clip(RoundedCornerShape(1.25.dp))
                                    .background(colors.accent)
                            )
                        }
                    }
                }
            }
        }
    }
}
