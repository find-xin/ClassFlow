import SwiftUI
import ClassFlowCore

/// Isolated header day cell so hover highlights in Day View never invalidate the grid body.
struct TimetableDayHeaderCellView: View {
    let dayName: String
    let dayNumber: String
    let isToday: Bool
    let isHighlighted: Bool
    let isDayMode: Bool
    let columnWidth: CGFloat
    let headerColor: Color
    let badgeTextColor: Color
    let onTap: () -> Void

    @State private var isHovered: Bool = false

    var body: some View {
        let cell = VStack(spacing: 4) {
            Text(dayName)
                .font(.system(size: 12.5, weight: (isHighlighted || isToday) ? .bold : .medium))
                .foregroundColor((isHighlighted || isToday) ? .primary : .secondary.opacity(0.85))

            if isHighlighted {
                Text(dayNumber)
                    .font(.system(size: 11.5, weight: .bold))
                    .foregroundColor(badgeTextColor)
                    .frame(width: 22, height: 22)
                    .background(
                        RoundedRectangle(cornerRadius: ClassFlowDesign.dayBadgeRadius, style: .continuous)
                            .fill(headerColor)
                    )
            } else if isToday {
                Text(dayNumber)
                    .font(.system(size: 11.5, weight: .bold))
                    .foregroundColor(.primary)
                    .frame(width: 22, height: 22)
                    .background(
                        RoundedRectangle(cornerRadius: ClassFlowDesign.dayBadgeRadius, style: .continuous)
                            .strokeBorder(headerColor.opacity(0.75), lineWidth: 1.2)
                    )
            } else {
                Text(dayNumber)
                    .font(.system(size: 11.5, weight: .regular))
                    .foregroundColor(.secondary.opacity(0.8))
                    .frame(width: 22, height: 22)
            }
        }

        if isDayMode {
            Button(action: onTap) {
                cell
                    .frame(maxWidth: .infinity)
                    .background(
                        RoundedRectangle(cornerRadius: ClassFlowDesign.controlRadius, style: .continuous)
                            .fill(isHovered ? Color.primary.opacity(0.06) : Color.clear)
                    )
                    .contentShape(RoundedRectangle(cornerRadius: ClassFlowDesign.controlRadius, style: .continuous))
            }
            .buttonStyle(.plain)
            .onHover { hovering in
                isHovered = hovering
            }
        } else {
            cell
                .frame(width: columnWidth)
        }
    }
}

/// Single-Canvas interactive track for all empty slots in a day column.
/// Replaces per-section SwiftUI Button/Popover instances (up to 84+ views per week) with one GPU Canvas + hit handler.
struct DayEmptySlotTrackView: View {
    let sections: [SectionTime]
    let isToday: Bool
    let isLightSolidBackground: Bool
    let cornerRadius: CGFloat
    let showGridLines: Bool
    let periodHeight: CGFloat
    let periodSpacing: CGFloat
    let columnWidth: CGFloat
    let onAddCourse: (Int) -> Void
    let onAddCalendarEvent: (Int) -> Void

    @State private var hoveredIndex: Int? = nil
    @State private var popoverIndex: Int? = nil
    @State private var isShowingPopover: Bool = false

    private var totalHeight: CGFloat {
        CGFloat(sections.count) * periodHeight + CGFloat(max(0, sections.count - 1)) * periodSpacing
    }

    private func yOrigin(forIndex index: Int) -> CGFloat {
        CGFloat(index) * (periodHeight + periodSpacing)
    }

    private func targetSection(forIndex index: Int?) -> Int {
        guard !sections.isEmpty else { return 1 }
        if let index, index >= 0, index < sections.count {
            return sections[index].section
        }
        return sections[0].section
    }

    var body: some View {
        let baseTone: Color = isLightSolidBackground ? .black : .white
        let hoverFillOpacity: Double = isLightSolidBackground ? 0.08 : 0.18
        let todayFillOpacity: Double = isLightSolidBackground ? 0.025 : 0.04
        let hoverStrokeOpacity: Double = isLightSolidBackground ? 0.16 : 0.35
        let gridStrokeOpacity: Double = isLightSolidBackground ? 0.08 : 0.12

        ZStack(alignment: .topLeading) {
            Canvas(rendersAsynchronously: false) { context, size in
                let strideY = periodHeight + periodSpacing
                for idx in 0..<sections.count {
                    let y = CGFloat(idx) * strideY
                    let rect = CGRect(x: 0, y: y, width: size.width, height: periodHeight)
                    let isHovered = (hoveredIndex == idx) || (isShowingPopover && popoverIndex == idx)
                    let path = Path(roundedRect: rect, cornerRadius: cornerRadius, style: .continuous)

                    if isHovered {
                        context.fill(path, with: .color(baseTone.opacity(hoverFillOpacity)))
                    } else if isToday {
                        context.fill(path, with: .color(baseTone.opacity(todayFillOpacity)))
                    }

                    if isHovered {
                        let strokePath = Path(roundedRect: rect.insetBy(dx: 0.5, dy: 0.5), cornerRadius: max(0, cornerRadius - 0.5), style: .continuous)
                        context.stroke(strokePath, with: .color(baseTone.opacity(hoverStrokeOpacity)), lineWidth: 1.0)
                    } else if showGridLines {
                        let strokePath = Path(roundedRect: rect.insetBy(dx: 0.25, dy: 0.25), cornerRadius: max(0, cornerRadius - 0.25), style: .continuous)
                        context.stroke(strokePath, with: .color(baseTone.opacity(gridStrokeOpacity)), lineWidth: 0.5)
                    }
                }
            }
            .allowsHitTesting(false)

            if let hoverIdx = hoveredIndex, hoverIdx >= 0, hoverIdx < sections.count {
                Image(systemName: "plus")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(.primary.opacity(0.6))
                    .frame(width: columnWidth, height: periodHeight)
                    .offset(y: yOrigin(forIndex: hoverIdx))
                    .allowsHitTesting(false)
            }

            let anchorIdx = max(0, min(max(0, sections.count - 1), popoverIndex ?? 0))
            Color.clear
                .frame(width: columnWidth, height: max(1, periodHeight))
                .offset(y: yOrigin(forIndex: anchorIdx))
                .allowsHitTesting(false)
                .popover(isPresented: $isShowingPopover, arrowEdge: .top) {
                    let secNumber = targetSection(forIndex: popoverIndex)
                    VStack(alignment: .leading, spacing: 2) {
                        Button {
                            isShowingPopover = false
                            ClassFlowPresentation.afterPopoverDismissal {
                                onAddCourse(secNumber)
                            }
                        } label: {
                            HStack(spacing: 8) {
                                Image(systemName: "book.pages")
                                    .font(.system(size: 13))
                                    .foregroundColor(.accentColor)
                                    .frame(width: 18)
                                Text("添加课程")
                                    .font(.system(size: 12.5, weight: .medium))
                                    .foregroundColor(.primary)
                                Spacer()
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 7)
                            .background(RoundedRectangle(cornerRadius: 6).fill(Color.primary.opacity(0.001)))
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)

                        Divider()
                            .padding(.vertical, 1)

                        Button {
                            isShowingPopover = false
                            ClassFlowPresentation.afterPopoverDismissal {
                                onAddCalendarEvent(secNumber)
                            }
                        } label: {
                            HStack(spacing: 8) {
                                Image(systemName: "calendar.badge.plus")
                                    .font(.system(size: 13))
                                    .foregroundColor(.accentColor)
                                    .frame(width: 18)
                                Text("添加日程")
                                    .font(.system(size: 12.5, weight: .medium))
                                    .foregroundColor(.primary)
                                Spacer()
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 7)
                            .background(RoundedRectangle(cornerRadius: 6).fill(Color.primary.opacity(0.001)))
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(6)
                    .frame(width: 130)
                }
        }
        .frame(width: columnWidth, height: totalHeight)
        .contentShape(Rectangle())
        .onContinuousHover { phase in
            switch phase {
            case .active(let location):
                let idx = TimetableGridView.slotIndex(
                    forY: location.y,
                    periodHeight: periodHeight,
                    periodSpacing: periodSpacing,
                    sectionCount: sections.count
                )
                if hoveredIndex != idx {
                    hoveredIndex = idx
                }
            case .ended:
                if hoveredIndex != nil {
                    hoveredIndex = nil
                }
            }
        }
        .onTapGesture(coordinateSpace: .local) { location in
            guard let idx = TimetableGridView.slotIndex(
                forY: location.y,
                periodHeight: periodHeight,
                periodSpacing: periodSpacing,
                sectionCount: sections.count
            ) else { return }
            popoverIndex = idx
            isShowingPopover = true
        }
        .contextMenu {
            let secNumber = targetSection(forIndex: hoveredIndex ?? popoverIndex)
            Button {
                onAddCourse(secNumber)
            } label: {
                Label("添加课程", systemImage: "book.pages")
            }

            Button {
                onAddCalendarEvent(secNumber)
            } label: {
                Label("添加日程", systemImage: "calendar.badge.plus")
            }
        }
        .help("点击添加课程或日程")
    }
}
