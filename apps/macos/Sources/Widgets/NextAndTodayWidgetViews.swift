import SwiftUI
import WidgetKit

/// Widget view for Small family: Next upcoming class with countdown status.
public struct NextClassWidgetView: View {
    public let payload: WidgetTimelinePayload
    public var referenceDate: Date = Date()
    @Environment(\.colorScheme) var colorScheme

    public init(payload: WidgetTimelinePayload, referenceDate: Date = Date()) {
        self.payload = payload
        self.referenceDate = referenceDate
    }

    private var effectiveReferenceDate: Date {
        resolvedWidgetReferenceDate(payload: payload, fallback: referenceDate)
    }

    private var dayOfWeekName: String {
        WidgetDateFormatters.format(WidgetDateFormatters.weekdayShort, date: effectiveReferenceDate)
    }

    public var body: some View {
        let ongoingInk = widgetColor(colorScheme == .dark ? "#30D158" : "#248A3D", fallback: .green)
        let upcomingInk = widgetColor(colorScheme == .dark ? "#FFB340" : "#D97706", fallback: .orange)

        VStack(alignment: .leading, spacing: 0) {
            // 1. Top Header Row: Academic Week & Status Capsule
            HStack(alignment: .center, spacing: 4) {
                Text("第\(payload.currentWeek)周 · \(dayOfWeekName)")
                    .font(.system(size: 11, weight: .semibold, design: .rounded))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.82)

                Spacer(minLength: 2)

                if let next = payload.nextClass {
                    if next.isOngoing {
                        HStack(spacing: 3.5) {
                            Circle()
                                .fill(widgetColor("#34C759", fallback: .green))
                                .frame(width: 5.5, height: 5.5)
                            Text("进行中")
                                .font(.system(size: 9.5, weight: .bold))
                                .foregroundStyle(ongoingInk)
                                .lineLimit(1)
                        }
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2.5)
                        .background(Capsule().fill(widgetColor("#34C759", fallback: .green).opacity(0.18)))
                    } else if let minutes = next.minutesUntilStart, minutes > 0 {
                        HStack(spacing: 3) {
                            Image(systemName: "timer")
                                .font(.system(size: 8.5, weight: .bold))
                            Text("\(minutes)分后")
                                .font(.system(size: 9.5, weight: .bold, design: .rounded))
                                .lineLimit(1)
                        }
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2.5)
                        .background(Capsule().fill(widgetColor("#FF9500", fallback: .orange).opacity(0.18)))
                        .foregroundStyle(upcomingInk)
                        .fixedSize(horizontal: true, vertical: false)
                        .layoutPriority(1)
                    } else {
                        Text(next.isCourse ? "下节课" : "下个日程")
                            .font(.system(size: 9.5, weight: .semibold))
                            .lineLimit(1)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2.5)
                            .background(Capsule().fill(Color.primary.opacity(0.08)))
                            .foregroundStyle(.secondary)
                    }
                } else {
                    Text("已结束")
                        .font(.system(size: 9.5, weight: .medium))
                        .lineLimit(1)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2.5)
                        .background(Capsule().fill(Color.primary.opacity(0.06)))
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.bottom, 6)

            Spacer(minLength: 2)

            // 2. Course Body or Empty State
            if let next = payload.nextClass {
                VStack(alignment: .leading, spacing: 5) {
                    HStack(alignment: .top, spacing: 6) {
                        RoundedRectangle(cornerRadius: 2)
                            .fill(Color.resolvedAppearance(hex: next.colorHex).color)
                            .frame(width: 3.5, height: 18)
                            .padding(.top, 1)

                        Text(next.title)
                            .font(.system(size: 15.5, weight: .bold))
                            .foregroundStyle(.primary)
                            .lineLimit(2)
                            .minimumScaleFactor(0.85)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    HStack(spacing: 5) {
                        if let room = formattedRoom(next.location, showAtPrefix: payload.showAtPrefixForRoom) {
                            HStack(spacing: 3) {
                                Image(systemName: "mappin.and.ellipse")
                                    .font(.system(size: 8.5))
                                Text(room)
                                    .font(.system(size: 10, weight: .medium))
                                    .lineLimit(1)
                            }
                            .padding(.horizontal, 5.5)
                            .padding(.vertical, 2.5)
                            .background(
                                RoundedRectangle(cornerRadius: 5, style: .continuous)
                                    .fill(Color.primary.opacity(0.06))
                            )
                            .foregroundStyle(.secondary)
                            .layoutPriority(1)
                        }

                        if let teacher = next.teacher, !teacher.isEmpty {
                            HStack(spacing: 3) {
                                Image(systemName: "person.fill")
                                    .font(.system(size: 8))
                                Text(teacher)
                                    .font(.system(size: 10, weight: .medium))
                                    .lineLimit(1)
                            }
                            .padding(.horizontal, 5.5)
                            .padding(.vertical, 2.5)
                            .background(
                                RoundedRectangle(cornerRadius: 5, style: .continuous)
                                    .fill(Color.primary.opacity(0.06))
                            )
                            .foregroundStyle(.secondary)
                        }
                    }
                }

                Spacer(minLength: 4)

                // 3. Footer
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text(next.isCourse ? widgetSectionLabel(start: next.startSection, end: next.endSection) : "日程")
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.82)

                    Spacer(minLength: 2)

                    Text("\(next.startTime) - \(next.endTime)")
                        .font(.system(size: 11.5, weight: .bold, design: .monospaced))
                        .foregroundStyle(.primary.opacity(0.9))
                        .lineLimit(1)
                        .minimumScaleFactor(0.82)
                }
                .padding(.top, 4)
                .overlay(alignment: .top) {
                    Divider().opacity(0.4)
                }
            } else {
                VStack(alignment: .leading, spacing: 4) {
                    Image(systemName: "cup.and.saucer.fill")
                        .font(.system(size: 22))
                        .foregroundStyle(.secondary)
                        .padding(.bottom, 2)

                    Text("今日安排已结束")
                        .font(.system(size: 13.5, weight: .bold))
                        .foregroundStyle(.primary)

                    Text("享受美好的空闲时光吧 ✨")
                        .font(.system(size: 10.5))
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                Spacer(minLength: 2)
            }
        }
        .padding(13)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .containerBackground(for: .widget) {
            WidgetFrostedBackground()
        }
        .widgetURL({
            if let next = payload.nextClass,
               let encoded = next.id.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed),
               let url = URL(string: "classflow://occurrence/\(encoded)") {
                return url
            }
            return URL(string: "classflow://today")
        }())
    }
}

/// Widget view for Medium family: Today's chronological schedule prioritizing ongoing & upcoming items.
public struct TodayClassesWidgetView: View {
    public let payload: WidgetTimelinePayload
    public var referenceDate: Date = Date()
    @Environment(\.colorScheme) var colorScheme

    public init(payload: WidgetTimelinePayload, referenceDate: Date = Date()) {
        self.payload = payload
        self.referenceDate = referenceDate
    }

    private var effectiveReferenceDate: Date {
        resolvedWidgetReferenceDate(payload: payload, fallback: referenceDate)
    }

    private var dayNumber: String {
        WidgetDateFormatters.format(WidgetDateFormatters.dayNumber, date: effectiveReferenceDate)
    }

    private var monthName: String {
        WidgetDateFormatters.format(WidgetDateFormatters.monthName, date: effectiveReferenceDate)
    }

    private var weekdayFullName: String {
        WidgetDateFormatters.format(WidgetDateFormatters.weekdayFull, date: effectiveReferenceDate)
    }

    private var allItemsAreCourses: Bool {
        !payload.todayClasses.isEmpty && payload.todayClasses.allSatisfy(\.isCourse)
    }

    public var body: some View {
        let prioritized = WidgetWeekLayoutEngine.prioritizeTodayItems(payload.todayClasses, limit: 3)

        HStack(spacing: 0) {
            // 1. Left Column (WakeUp Golden Ratio Date Summary)
            VStack(alignment: .leading, spacing: 0) {
                Text("第\(payload.currentWeek)周")
                    .font(.system(size: 9.5, weight: .bold, design: .rounded))
                    .foregroundStyle(.primary)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2.5)
                    .background(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(Color.primary.opacity(0.08))
                    )

                Spacer()

                Text(dayNumber)
                    .font(.system(size: 34, weight: .bold, design: .rounded))
                    .foregroundStyle(.primary)
                    .lineLimit(1)

                HStack(spacing: 3) {
                    Text(weekdayFullName)
                        .font(.system(size: 11.5, weight: .bold))
                        .foregroundStyle(.primary.opacity(0.85))
                    Text(monthName)
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(.secondary)
                }

                Spacer()

                HStack(spacing: 3) {
                    Image(systemName: "book.closed.fill")
                        .font(.system(size: 8))
                    Text(allItemsAreCourses ? "今日\(payload.todayClasses.count)节" : "今日\(payload.todayClasses.count)项")
                        .font(.system(size: 9.5, weight: .bold))
                }
                .foregroundStyle(.secondary)
                .padding(.horizontal, 6)
                .padding(.vertical, 3)
                .background(
                    Capsule()
                        .fill(Color.primary.opacity(0.06))
                )
            }
            .frame(width: 86, alignment: .leading)

            // 2. Subtle Divider
            Rectangle()
                .fill(Color.primary.opacity(0.08))
                .frame(width: 1)
                .padding(.vertical, 4)
                .padding(.trailing, 10)

            // 3. Right Column: Prioritized Ongoing & Upcoming Cards
            VStack(alignment: .leading, spacing: 4.5) {
                if prioritized.visible.isEmpty {
                    Spacer()
                    VStack(spacing: 5) {
                        Image(systemName: "sun.max.fill")
                            .font(.system(size: 22))
                            .foregroundStyle(widgetColor("#FF9500", fallback: .orange))
                        Text("今日无安排")
                            .font(.system(size: 12.5, weight: .bold))
                            .foregroundStyle(.primary.opacity(0.8))
                        Text("去图书馆或尽情放松吧 ☕")
                            .font(.system(size: 10))
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity)
                    Spacer()
                } else {
                    ForEach(prioritized.visible) { item in
                        WidgetTimelineRowCard(
                            item: item,
                            cardCornerRadius: payload.cardCornerRadius,
                            showAtPrefixForRoom: payload.showAtPrefixForRoom,
                            compact: true
                        )
                    }

                    if prioritized.remainingCount > 0 {
                        Text(allItemsAreCourses ? "+ 后续还有 \(prioritized.remainingCount) 节课" : "+ 后续还有 \(prioritized.remainingCount) 项")
                            .font(.system(size: 9, weight: .medium))
                            .foregroundStyle(.secondary)
                            .padding(.leading, 6)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(12)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .containerBackground(for: .widget) {
            WidgetFrostedBackground()
        }
    }
}
