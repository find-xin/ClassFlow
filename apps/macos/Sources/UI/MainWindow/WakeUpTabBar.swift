import SwiftUI

/// Minimalist bottom navigation tab bar with generous trackpad hit targets and crisp hover feedback.
public struct WakeUpTabBar: View {
    @Binding public var selectedTab: String
    public let showStudyTab: Bool
    public let onTabSelected: (String) -> Void

    @State private var hoveredTabId: String? = nil

    public init(
        selectedTab: Binding<String>,
        showStudyTab: Bool = true,
        onTabSelected: @escaping (String) -> Void
    ) {
        self._selectedTab = selectedTab
        self.showStudyTab = showStudyTab
        self.onTabSelected = onTabSelected
    }

    private var tabs: [(id: String, name: String)] {
        if showStudyTab {
            return [
                ("schedule", "日程"),
                ("timetable", "课程"),
                ("study", "学习")
            ]
        } else {
            return [
                ("schedule", "日程"),
                ("timetable", "课程")
            ]
        }
    }

    public var body: some View {
        HStack {
            HStack(spacing: 6) {
                ForEach(tabs, id: \.id) { tab in
                    let isSelected = (selectedTab == tab.id)
                    let isHovered = (hoveredTabId == tab.id)

                    Button(action: {
                        selectedTab = tab.id
                        onTabSelected(tab.id)
                    }) {
                        VStack(spacing: 3) {
                            Text(tab.name)
                                .font(.system(size: 13, weight: isSelected ? .bold : .medium))
                                .foregroundColor(isSelected ? .accentColor : (isHovered ? .primary : .secondary))

                            Capsule()
                                .fill(isSelected ? Color.accentColor : Color.clear)
                                .frame(width: 16, height: 2.5)
                        }
                        .padding(.horizontal, 18)
                        .frame(height: 32)
                        .background(
                            Capsule()
                                .fill(
                                    isSelected
                                        ? Color.accentColor.opacity(0.14)
                                        : (isHovered ? Color.primary.opacity(0.06) : Color.clear)
                                )
                        )
                        .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .onHover { hovering in
                        hoveredTabId = hovering ? tab.id : (hoveredTabId == tab.id ? nil : hoveredTabId)
                    }
                }
            }
            .padding(4)
            .background(
                Capsule()
                    .fill(.ultraThinMaterial)
                    .overlay(
                        Capsule()
                            .strokeBorder(Color.primary.opacity(0.10), lineWidth: 0.6)
                    )
                    .shadow(color: Color.black.opacity(0.10), radius: 10, y: 3)
            )
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 2)
    }
}
