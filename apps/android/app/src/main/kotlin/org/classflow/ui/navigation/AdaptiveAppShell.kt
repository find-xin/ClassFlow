package org.classflow.ui.navigation

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.School
import androidx.compose.material.icons.filled.Settings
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

/** Android-native adaptive navigation: bottom bar on compact, rail on medium/expanded. */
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
    val colors = ClassFlowTheme.colors
    val tabs = tabSpecs(showStudyTab)

    if (layout.usesNavigationRail) {
        AdaptiveRailShell(
            layout = layout,
            tabs = tabs,
            selectedTab = selectedTab,
            onTabSelected = onTabSelected,
            onOpenSettings = onOpenSettings,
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
                containerColor = colors.card.copy(alpha = 0.94f),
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
                            indicatorColor = colors.fill,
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
            containerColor = colors.card.copy(alpha = 0.88f),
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
                        indicatorColor = colors.fill,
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
