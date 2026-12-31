import SwiftUI
import ClassFlowCore

/// Narrow, Equatable slice of visual settings used by `CourseCardView` so non-card changes
/// (like study timers or notifications) never re-render timetable grid cards.
public struct CourseCardStyle: Equatable, Sendable {
    public let themeMode: String
    public let cardOpacity: Double
    public let nonCurrentWeekOpacityRatio: Double
    public let dimNonCurrentWeekCourses: Bool
    public let cardCornerRadius: Double
    public let cardFontSize: Double
    public let cardTextColorMode: String
    public let cardTextBlendCardColor: Bool
    public let cardTextHorizontalCenter: Bool
    public let cardTextVerticalCenter: Bool
    public let cardBorderColorMode: String
    public let cardUseDottedBorder: Bool
    public let showLocationInCard: Bool
    public let showAtPrefixForRoom: Bool
    public let showTeacherInCard: Bool
    public let showTimeInCard: Bool
    public let showNotesInCard: Bool

    public init(settings: AppSettings) {
        self.themeMode = settings.themeMode
        self.cardOpacity = settings.cardOpacity
        self.nonCurrentWeekOpacityRatio = settings.nonCurrentWeekOpacityRatio
        self.dimNonCurrentWeekCourses = settings.dimNonCurrentWeekCourses
        self.cardCornerRadius = settings.cardCornerRadius
        self.cardFontSize = settings.cardFontSize
        self.cardTextColorMode = settings.cardTextColorMode
        self.cardTextBlendCardColor = settings.cardTextBlendCardColor
        self.cardTextHorizontalCenter = settings.cardTextHorizontalCenter
        self.cardTextVerticalCenter = settings.cardTextVerticalCenter
        self.cardBorderColorMode = settings.cardBorderColorMode
        self.cardUseDottedBorder = settings.cardUseDottedBorder
        self.showLocationInCard = settings.showLocationInCard
        self.showAtPrefixForRoom = settings.showAtPrefixForRoom
        self.showTeacherInCard = settings.showTeacherInCard
        self.showTimeInCard = settings.showTimeInCard
        self.showNotesInCard = settings.showNotesInCard
    }
}

/// Visual card component rendering scheduled course occurrences with WakeUp's pastel aesthetics
/// and deep customization options (Images 3 & 4).
public struct CourseCardView: View, Equatable {
    public let item: TimelineItem
    public let height: CGFloat
    public let style: CourseCardStyle
    public let isSelected: Bool
    public let onTap: () -> Void

    @Environment(\.colorScheme) private var colorScheme
    @State private var isHovered: Bool = false

    public nonisolated static func == (lhs: CourseCardView, rhs: CourseCardView) -> Bool {
        lhs.item == rhs.item &&
        lhs.height == rhs.height &&
        lhs.style == rhs.style &&
        lhs.isSelected == rhs.isSelected
    }

    private var isDarkMode: Bool {
        style.themeMode == "dark" || (style.themeMode == "system" && colorScheme == .dark)
    }

    public init(
        item: TimelineItem,
        height: CGFloat,
        settings: AppSettings = AppSettings(),
        isSelected: Bool = false,
        onTap: @escaping () -> Void
    ) {
        self.item = item
        self.height = height
        self.style = CourseCardStyle(settings: settings)
        self.isSelected = isSelected
        self.onTap = onTap
    }

    private func effectiveTextColor(
        themeColor: Color,
        isLight: Bool,
        deepShade: Color,
        preferredForeground: Color,
        effectiveOpacity: Double
    ) -> Color {
        if style.cardTextBlendCardColor {
            if isLight || (!isDarkMode && effectiveOpacity < 0.55) {
                return preferredForeground
            }
            return Color.white.opacity(0.95)
        }
        switch style.cardTextColorMode {
        case "light":
            return .white
        case "dark":
            return Color.black.opacity(0.85)
        default:
            // Account for translucent card opacity on light/dark wallpapers before picking text contrast.
            if !isDarkMode && (isLight || effectiveOpacity < 0.55) {
                return item.isCurrentWeek ? preferredForeground : preferredForeground.opacity(0.84)
            }
            if isDarkMode && isLight {
                if effectiveOpacity < 0.55 || (!item.isCurrentWeek && style.dimNonCurrentWeekCourses) {
                    return Color.white.opacity(0.90)
                }
                return preferredForeground
            }
            return item.isCurrentWeek ? Color.white.opacity(0.96) : Color.white.opacity(0.80)
        }
    }

    private func borderStrokeColor(themeColor: Color) -> Color {
        switch style.cardBorderColorMode {
        case "cardColor":
            return isDarkMode ? themeColor.opacity(0.85) : themeColor
        case "subtle":
            return isDarkMode ? Color.white.opacity(0.22) : Color.white.opacity(0.40)
        default:
            return .clear
        }
    }

    public var body: some View {
        let appearance = Color.resolvedAppearance(hex: item.color)
        let themeColor = appearance.color
        let isCalendarEvent = (item.sourceType == .calendarEvent)
        let dimMultiplier = (item.isCurrentWeek || !style.dimNonCurrentWeekCourses) ? 1.0 : style.nonCurrentWeekOpacityRatio
        let baseOpacity = (item.isCurrentWeek || !style.dimNonCurrentWeekCourses)
            ? style.cardOpacity
            : (style.cardOpacity * style.nonCurrentWeekOpacityRatio)
        let effectiveCardOpacity = isDarkMode ? min(baseOpacity, 0.82) : baseOpacity
        let textColor: Color = isCalendarEvent
            ? (isDarkMode ? Color.white.opacity(0.95 * dimMultiplier) : Color.primary.opacity(0.90 * dimMultiplier))
            : effectiveTextColor(
                themeColor: themeColor,
                isLight: appearance.isLight,
                deepShade: appearance.deepShade,
                preferredForeground: appearance.foreground,
                effectiveOpacity: effectiveCardOpacity
            )
        let secondaryTextColor = isCalendarEvent
            ? Color.secondary.opacity(dimMultiplier)
            : textColor.opacity(0.82)
        let borderColor = borderStrokeColor(themeColor: themeColor)

        Button(action: onTap) {
            ZStack(alignment: style.cardTextVerticalCenter ? .center : .topLeading) {
                // Background & Border
                let radius = CGFloat(style.cardCornerRadius)

                ZStack {
                    if isCalendarEvent {
                        // Soft pastel surface with saturated leading vertical accent bar
                        RoundedRectangle(cornerRadius: radius, style: .continuous)
                            .fill(themeColor.opacity((isDarkMode ? 0.30 : 0.16) * dimMultiplier))
                            .overlay(alignment: .leading) {
                                RoundedRectangle(cornerRadius: 1.5, style: .continuous)
                                    .fill(themeColor.opacity(dimMultiplier))
                                    .frame(width: 3)
                                    .padding(.vertical, 1.5)
                            }

                        let effectiveEventBorder = (borderColor != .clear)
                            ? borderColor
                            : themeColor.opacity(isDarkMode ? 0.28 : 0.16)
                        RoundedRectangle(cornerRadius: radius, style: .continuous)
                            .strokeBorder(
                                effectiveEventBorder,
                                style: style.cardUseDottedBorder ? StrokeStyle(lineWidth: 1.2, dash: [3, 3]) : StrokeStyle(lineWidth: 0.5)
                            )
                    } else {
                        // Course card background tint
                        RoundedRectangle(cornerRadius: radius, style: .continuous)
                            .fill(isDarkMode ? themeColor.opacity(min(baseOpacity, 0.82)) : themeColor.opacity(baseOpacity))

                        // Glass top reflection gradient for depth
                        RoundedRectangle(cornerRadius: radius, style: .continuous)
                            .fill(
                                LinearGradient(
                                    colors: isDarkMode
                                        ? [Color.white.opacity(0.08), Color.white.opacity(0.0)]
                                        : [Color.white.opacity(0.18), Color.white.opacity(0.0)],
                                    startPoint: .top,
                                    endPoint: .center
                                )
                            )

                        // Subtle border stroke
                        RoundedRectangle(cornerRadius: radius, style: .continuous)
                            .strokeBorder(
                                borderColor,
                                style: style.cardUseDottedBorder ? StrokeStyle(lineWidth: 1.2, dash: [3, 3]) : StrokeStyle(lineWidth: 0.5)
                            )
                    }
                }
                .overlay(
                    RoundedRectangle(cornerRadius: radius, style: .continuous)
                        .fill(
                            (isCalendarEvent && !isDarkMode)
                                ? Color.black.opacity(isHovered ? 0.05 : 0.0)
                                : Color.white.opacity(isHovered ? 0.09 : 0.0)
                        )
                        .allowsHitTesting(false)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: radius, style: .continuous)
                        .strokeBorder(Color.accentColor, lineWidth: isSelected ? 2.0 : 0.0)
                        .allowsHitTesting(false)
                )

                // Content Layout
                VStack(
                    alignment: style.cardTextHorizontalCenter ? .center : .leading,
                    spacing: isCalendarEvent ? 2 : 3
                ) {
                    // Title & Status Pill
                    HStack(alignment: .top, spacing: 3) {
                        Text(item.title)
                            .font(.system(size: CGFloat(style.cardFontSize), weight: isCalendarEvent ? .semibold : .bold))
                            .foregroundColor(textColor)
                            .multilineTextAlignment(style.cardTextHorizontalCenter ? .center : .leading)
                            // Taller cards let SwiftUI wrap the title into the available height.
                            // Compact cards retain one line so their content stays inside the time slot.
                            .lineLimit(height < 55 ? 1 : nil)
                            .strikethrough(item.status == .cancelled, color: textColor.opacity(0.8))

                        if !style.cardTextHorizontalCenter {
                            Spacer(minLength: 0)
                        }

                        if item.hasConflict {
                            Image(systemName: "exclamationmark")
                                .font(.system(size: 7.5, weight: .black))
                                .foregroundColor(.white)
                                .frame(width: 13, height: 13)
                                .background(
                                    Circle()
                                        .fill(Color.orange.opacity(0.92))
                                        .overlay(Circle().strokeBorder(Color.white.opacity(0.85), lineWidth: 0.75))
                                )
                                .accessibilityLabel("时间冲突")
                        }

                        if item.status == .cancelled {
                            statusPill("已停", color: .red)
                        } else if item.status == .rescheduled {
                            statusPill("调课", color: .orange)
                        }
                    }

                    // Location
                    if style.showLocationInCard, let location = item.location, !location.isEmpty {
                        let prefix = style.showAtPrefixForRoom ? "@" : ""
                        Text("\(prefix)\(location)")
                            .font(.system(size: max(9, CGFloat(style.cardFontSize) - 2.5), weight: .medium))
                            .foregroundColor(secondaryTextColor)
                            .lineLimit(1)
                    }

                    // Teacher
                    if style.showTeacherInCard, height >= 75, let teacher = item.teacher, !teacher.isEmpty {
                        Text(teacher)
                            .font(.system(size: max(8.5, CGFloat(style.cardFontSize) - 3.5), weight: .regular))
                            .foregroundColor(secondaryTextColor.opacity(0.9))
                            .lineLimit(1)
                    }

                    if !isCalendarEvent && style.showTimeInCard, height >= 85, let sTime = item.startTime, let eTime = item.endTime {
                        Text("\(sTime)-\(eTime)")
                            .font(.system(size: 8.5, weight: .medium, design: .monospaced))
                            .foregroundColor(secondaryTextColor.opacity(0.85))
                            .lineLimit(1)
                    }

                    // Notes
                    if style.showNotesInCard, height >= 95, let notes = item.notes, !notes.isEmpty {
                        Text(notes)
                            .font(.system(size: 8.5))
                            .foregroundColor(secondaryTextColor.opacity(0.75))
                            .lineLimit(1)
                    }

                    if !style.cardTextVerticalCenter {
                        Spacer(minLength: 0)
                    }

                    if isCalendarEvent && style.showTimeInCard, height >= 44, let sTime = item.startTime, let eTime = item.endTime, !sTime.isEmpty {
                        Text("\(sTime)-\(eTime)")
                            .font(.system(size: 9, weight: .medium, design: .monospaced))
                            .foregroundColor(secondaryTextColor)
                            .lineLimit(1)
                    }
                }
                .padding(.leading, isCalendarEvent ? 10 : 7)
                .padding(.trailing, 7)
                .padding(.vertical, isCalendarEvent ? 5 : 6)
            }
            .frame(height: max(28, height))
            .clipShape(RoundedRectangle(cornerRadius: CGFloat(style.cardCornerRadius), style: .continuous))
            .contentShape(RoundedRectangle(cornerRadius: CGFloat(style.cardCornerRadius), style: .continuous))
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            withAnimation(.easeOut(duration: 0.12)) {
                isHovered = hovering
            }
        }
    }

    private func statusPill(_ text: String, color: Color) -> some View {
        Text(text)
            .font(.system(size: 8.5, weight: .bold))
            .foregroundColor(color == .red ? .white : Color.black.opacity(0.88))
            .padding(.horizontal, 4)
            .padding(.vertical, 1.5)
            .background(color)
            .clipShape(Capsule())
    }
}
