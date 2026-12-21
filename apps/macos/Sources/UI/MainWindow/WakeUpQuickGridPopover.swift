import SwiftUI
import ClassFlowCore

/// Quick actions grid popover closing automatically on click-outside.
public struct WakeUpQuickGridPopover: View {
    @Bindable public var appState: AppState
    @Binding public var isPresented: Bool
    @Environment(\.colorScheme) private var colorScheme

    public init(appState: AppState, isPresented: Binding<Bool>) {
        self.appState = appState
        self._isPresented = isPresented
    }

    private var isEffectiveDark: Bool {
        appState.settings.themeMode == "dark" || (appState.settings.themeMode == "system" && colorScheme == .dark)
    }

    public var body: some View {
        VStack(spacing: 16) {
            // Row 1
            HStack(spacing: 24) {
                QuickGridItemButton(icon: "clock", label: "上课时间") {
                    isPresented = false
                    ClassFlowPresentation.afterPopoverDismissal {
                        appState.isShowingSectionProfiles = true
                    }
                }

                QuickGridItemButton(icon: "slider.horizontal.3", label: "偏好设置") {
                    isPresented = false
                    ClassFlowPresentation.afterPopoverDismissal {
                        appState.openSettingsWindow()
                    }
                }

                QuickGridItemButton(icon: "archivebox", label: "事项管理") {
                    isPresented = false
                    ClassFlowPresentation.afterPopoverDismissal {
                        appState.isShowingCourseList = true
                    }
                }
            }

            // Row 2
            HStack(spacing: 24) {
                QuickGridItemButton(icon: "paintbrush", label: "课表外观") {
                    isPresented = false
                    ClassFlowPresentation.afterPopoverDismissal {
                        appState.isShowingAppearance = true
                    }
                }

                QuickGridItemButton(icon: "rectangle.3.group", label: "桌面小组件") {
                    isPresented = false
                    ClassFlowPresentation.afterPopoverDismissal {
                        appState.isShowingWidgets = true
                    }
                }

                QuickGridItemButton(
                    icon: isEffectiveDark ? "sun.max" : "moon",
                    label: isEffectiveDark ? "浅色模式" : "夜间模式"
                ) {
                    appState.settings.themeMode = isEffectiveDark ? "light" : "dark"
                    appState.save()
                }
            }
        }
        .padding(.horizontal, 22)
        .padding(.vertical, 18)
        .frame(width: 300)
    }
}

private struct QuickGridItemButton: View {
    let icon: String
    let label: String
    let action: () -> Void
    @State private var isHovered: Bool = false

    var body: some View {
        Button(action: action) {
            VStack(spacing: 8) {
                ZStack {
                    Circle()
                        .fill(isHovered ? Color.accentColor.opacity(0.14) : Color.primary.opacity(0.06))
                        .frame(width: 44, height: 44)

                    Image(systemName: icon)
                        .font(.system(size: 18, weight: .regular))
                        .foregroundColor(isHovered ? .accentColor : .primary)
                }

                Text(label)
                    .font(.system(size: 11, weight: isHovered ? .medium : .regular))
                    .foregroundColor(isHovered ? .primary : .primary.opacity(0.85))
            }
            .frame(width: 66)
            .padding(.vertical, 4)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            withAnimation(.easeOut(duration: 0.12)) {
                isHovered = hovering
            }
        }
    }
}
