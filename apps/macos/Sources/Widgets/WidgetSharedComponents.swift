import SwiftUI
import WidgetKit

func widgetColor(_ hex: String, fallback: Color = .accentColor) -> Color {
    Color(hex: hex, defaultColor: fallback)
}

enum WidgetDateFormatters {
    static let lock = NSLock()
    static let weekdayShort: DateFormatter = {
        let df = DateFormatter()
        df.locale = Locale(identifier: "zh_CN")
        df.dateFormat = "EEE"
        return df
    }()
    static let dayNumber: DateFormatter = {
        let df = DateFormatter()
        df.dateFormat = "d"
        return df
    }()
    static let monthName: DateFormatter = {
        let df = DateFormatter()
        df.locale = Locale(identifier: "zh_CN")
        df.dateFormat = "M月"
        return df
    }()
    static let weekdayFull: DateFormatter = {
        let df = DateFormatter()
        df.locale = Locale(identifier: "zh_CN")
        df.dateFormat = "EEEE"
        return df
    }()
    static let yyyyMMdd: DateFormatter = {
        let df = DateFormatter()
        df.dateFormat = "yyyy-MM-dd"
        return df
    }()
    static let shortDateWeekday: DateFormatter = {
        let df = DateFormatter()
        df.locale = Locale(identifier: "zh_CN")
        df.dateFormat = "M月d日 EEE"
        return df
    }()

    static func format(_ formatter: DateFormatter, date: Date) -> String {
        lock.withLock { formatter.string(from: date) }
    }

    static func parseYYYYMMDD(_ value: String) -> Date? {
        lock.withLock { yyyyMMdd.date(from: value) }
    }
}

func resolvedWidgetReferenceDate(payload: WidgetTimelinePayload, fallback: Date) -> Date {
    if !payload.todayDateString.isEmpty,
       let parsed = WidgetDateFormatters.parseYYYYMMDD(payload.todayDateString) {
        return parsed
    }
    return fallback
}

func formattedRoom(_ room: String?, showAtPrefix: Bool) -> String? {
    guard let room, !room.isEmpty else { return nil }
    return showAtPrefix ? "@\(room)" : room
}

func widgetSectionLabel(start: Int, end: Int) -> String {
    start == end ? "第\(start)节" : "第\(start)-\(end)节"
}

func todayWeekdayChar(for date: Date = Date()) -> String {
    let w = Calendar.current.component(.weekday, from: date)
    let names = ["日", "一", "二", "三", "四", "五", "六"]
    return names[(w - 1) % 7]
}

func extractWidgetDayNumber(from dateStr: String) -> String {
    let parts = dateStr.split(separator: "-")
    if parts.count == 3, let d = Int(parts[2]) {
        return "\(d)"
    }
    return ""
}

func weekRangeText(from days: [WidgetDaySchedule]) -> String {
    let validDates = days.map(\.dateString).filter { !$0.isEmpty }
    guard let first = validDates.first, let last = validDates.last else { return "" }
    let fmt: (String) -> String = { iso in
        let parts = iso.split(separator: "-")
        guard parts.count == 3 else { return iso }
        return "\(Int(parts[1]) ?? 0)/\(Int(parts[2]) ?? 0)"
    }
    return "\(fmt(first)) – \(fmt(last))"
}

func monthComponents(from days: [WidgetDaySchedule], fallbackDate: Date = Date()) -> (String, String) {
    if let first = days.map(\.dateString).first(where: { !$0.isEmpty }) {
        let parts = first.split(separator: "-")
        if parts.count >= 2, let m = Int(parts[1]) {
            return ("\(m)", "月")
        }
    }
    return ("\(Calendar.current.component(.month, from: fallbackDate))", "月")
}

struct WidgetWakeUpHeaderBar: View {
    let currentWeek: Int
    let semesterName: String
    let days: [WidgetDaySchedule]
    let rightBadge: String?
    let compact: Bool
    let referenceDate: Date

    var body: some View {
        let rangeStr = weekRangeText(from: days)
        let subtitleParts = [rangeStr, semesterName].filter { !$0.isEmpty }.joined(separator: " · ")

        // Single-line header keeps vertical budget for the timetable grid instead of a two-row title block.
        HStack(alignment: .center, spacing: 5) {
            Link(destination: URL(string: "classflow://timetable")!) {
                HStack(alignment: .firstTextBaseline, spacing: 5) {
                    Text("第\(currentWeek)周 · 周\(todayWeekdayChar(for: referenceDate))")
                        .font(.system(size: compact ? 11.5 : 12.5, weight: .bold))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)

                    if !subtitleParts.isEmpty {
                        Text(subtitleParts)
                            .font(.system(size: compact ? 7.5 : 8.5, weight: .medium))
                            .foregroundStyle(.secondary.opacity(0.85))
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                    }
                }
            }
            .buttonStyle(.plain)

            Spacer(minLength: 2)

            if let rightBadge, !rightBadge.isEmpty {
                Text(rightBadge)
                    .font(.system(size: compact ? 8 : 8.5, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 5.5)
                    .padding(.vertical, 1.5)
                    .background(Capsule().fill(Color.primary.opacity(0.06)))
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
            }
        }
    }
}

struct WidgetWakeUpDayHeaderCell: View {
    let day: WidgetDaySchedule
    let isToday: Bool
    let hasMutedEventDot: Bool
    let dense: Bool
    let headerAppearance: (color: Color, badgeTextColor: Color)

    var body: some View {
        let dayNum = extractWidgetDayNumber(from: day.dateString)
        let shortDayName = day.dayName.replacingOccurrences(of: "周", with: "")
        let badgeSize: CGFloat = dense ? 15 : 16

        VStack(spacing: 1) {
            HStack(spacing: 1.5) {
                Text(shortDayName)
                    .font(.system(size: dense ? 8.5 : 9, weight: isToday ? .bold : .medium))
                    .foregroundStyle(isToday ? Color.primary : Color.secondary.opacity(0.85))

                if hasMutedEventDot {
                    Circle()
                        .fill(Color.secondary.opacity(0.45))
                        .frame(width: 2.5, height: 2.5)
                }
            }

            if isToday {
                Text(dayNum.isEmpty ? "今" : dayNum)
                    .font(.system(size: dense ? 8.5 : 9, weight: .bold, design: .rounded))
                    .foregroundStyle(headerAppearance.badgeTextColor)
                    .frame(width: badgeSize, height: badgeSize)
                    .background(
                        RoundedRectangle(cornerRadius: 5, style: .continuous)
                            .fill(headerAppearance.color)
                    )
            } else {
                Text(dayNum)
                    .font(.system(size: dense ? 8.5 : 9, weight: .regular, design: .rounded))
                    .foregroundStyle(.secondary.opacity(0.82))
                    .frame(width: badgeSize, height: badgeSize)
            }
        }
        .frame(maxWidth: .infinity)
    }
}

/// Unified WakeUp-style ultra-thin frosted glass background with safe contrast.
public struct WidgetFrostedBackground: View {
    @Environment(\.colorScheme) var colorScheme

    public init() {}

    public var body: some View {
        ZStack {
            Rectangle()
                .fill(.ultraThinMaterial)

            if colorScheme == .dark {
                LinearGradient(
                    colors: [
                        widgetColor("#222226", fallback: Color.black.opacity(0.7)).opacity(0.85),
                        widgetColor("#161618", fallback: Color.black.opacity(0.85)).opacity(0.92)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            } else {
                LinearGradient(
                    colors: [
                        Color.white.opacity(0.88),
                        Color.white.opacity(0.72)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            }
        }
    }
}

/// Shared WakeUp-harmonized horizontal card used across Medium, Smart Large, and Smart ExtraLarge timelines.
struct WidgetTimelineRowCard: View {
    let item: WidgetCourseItem
    let cardCornerRadius: Double
    let showAtPrefixForRoom: Bool
    let compact: Bool
    @Environment(\.colorScheme) var colorScheme

    var body: some View {
        let appearance = Color.resolvedAppearance(hex: item.colorHex)
        let baseColor = appearance.color
        let radius = CGFloat(min(8.0, max(5.0, cardCornerRadius + 1.0)))
        let safeId = item.id.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? item.id

        Link(destination: URL(string: "classflow://occurrence/\(safeId)") ?? URL(string: "classflow://today")!) {
            HStack(spacing: compact ? 6 : 8) {
                VStack(alignment: .trailing, spacing: 0.5) {
                    Text(item.startTime.isEmpty ? "--:--" : item.startTime)
                        .font(.system(size: compact ? 9.5 : 10, weight: .semibold, design: .monospaced))
                        .foregroundStyle(.primary.opacity(0.9))
                    Text(item.endTime.isEmpty ? "--:--" : item.endTime)
                        .font(.system(size: compact ? 8 : 8.5, weight: .regular, design: .monospaced))
                        .foregroundStyle(.secondary)
                }
                .frame(width: compact ? 32 : 35, alignment: .trailing)

                RoundedRectangle(cornerRadius: 1.5, style: .continuous)
                    .fill(baseColor)
                    .frame(width: 3, height: compact ? 22 : 25)

                VStack(alignment: .leading, spacing: 1.5) {
                    Text(item.title)
                        .font(.system(size: compact ? 10.5 : 11, weight: .semibold))
                        .foregroundStyle(.primary)
                        .lineLimit(1)

                    if let subtitle = secondaryMetaText {
                        Text(subtitle)
                            .font(.system(size: compact ? 8.5 : 9, weight: .medium))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }

                Spacer(minLength: 2)

                statusBadge(appearance: appearance)
            }
            .padding(.horizontal, compact ? 6 : 8)
            .padding(.vertical, compact ? 4 : 5)
            .background(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .fill(cardBackgroundColor(baseColor: baseColor))
                    .overlay(
                        RoundedRectangle(cornerRadius: radius, style: .continuous)
                            .stroke(
                                item.isOngoing ? baseColor.opacity(0.35) : Color.primary.opacity(0.05),
                                lineWidth: item.isOngoing ? 0.75 : 0.5
                            )
                    )
            )
        }
        .buttonStyle(.plain)
    }

    private var secondaryMetaText: String? {
        var parts: [String] = []
        if item.isCourse {
            parts.append(widgetSectionLabel(start: item.startSection, end: item.endSection))
        }
        if let room = formattedRoom(item.location, showAtPrefix: showAtPrefixForRoom) {
            parts.append(room)
        }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    private func cardBackgroundColor(baseColor: Color) -> Color {
        if item.isOngoing {
            return baseColor.opacity(colorScheme == .dark ? 0.28 : 0.16)
        } else if item.isCourse {
            return baseColor.opacity(colorScheme == .dark ? 0.22 : 0.12)
        } else {
            return baseColor.opacity(colorScheme == .dark ? 0.16 : 0.08)
        }
    }

    @ViewBuilder
    private func statusBadge(appearance: (color: Color, isLight: Bool, deepShade: Color, foreground: Color)) -> some View {
        let baseColor = appearance.color
        let ongoingInk = widgetColor(colorScheme == .dark ? "#30D158" : "#248A3D", fallback: .green)
        let upcomingInk = widgetColor(colorScheme == .dark ? "#FFB340" : "#D97706", fallback: .orange)
        if item.isOngoing {
            HStack(spacing: 2.5) {
                Circle()
                    .fill(widgetColor("#34C759", fallback: .green))
                    .frame(width: 4.5, height: 4.5)
                Text(item.isCourse ? "上课中" : "进行中")
                    .font(.system(size: 8, weight: .bold))
                    .foregroundStyle(ongoingInk)
            }
            .padding(.horizontal, 5)
            .padding(.vertical, 2)
            .background(Capsule().fill(widgetColor("#34C759", fallback: .green).opacity(0.18)))
        } else if let minutes = item.minutesUntilStart, minutes > 0, minutes <= 180 {
            Text("\(minutes)分后")
                .font(.system(size: 8, weight: .bold, design: .rounded))
                .foregroundStyle(upcomingInk)
                .padding(.horizontal, 5)
                .padding(.vertical, 2)
                .background(Capsule().fill(widgetColor("#FF9500", fallback: .orange).opacity(0.16)))
        } else if item.isCourse {
            let textCol = colorScheme == .dark
                ? (appearance.isLight ? appearance.color : Color.white.opacity(0.92))
                : appearance.deepShade
            Text("课程")
                .font(.system(size: 8, weight: .bold))
                .foregroundStyle(textCol)
                .padding(.horizontal, 5)
                .padding(.vertical, 2)
                .background(Capsule().fill(baseColor.opacity(colorScheme == .dark ? 0.30 : 0.18)))
        }
    }
}
