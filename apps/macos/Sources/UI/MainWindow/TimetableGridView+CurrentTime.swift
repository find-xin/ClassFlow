import SwiftUI
import ClassFlowCore

extension TimetableGridView {
    @ViewBuilder
    func currentTimeIndicator(sections: [SectionTime], periodHeight: CGFloat, totalWidth: CGFloat) -> some View {
        let sectionRanges = Self.sectionMinuteRanges(for: sections)
        let firstStart = sectionRanges.first?.start ?? 480
        let lastEnd = sectionRanges.last?.end ?? 1290

        if isWindowVisible {
            TimelineView(.periodic(from: .now, by: 60)) { context in
                currentTimeIndicatorLine(
                    date: context.date,
                    firstStart: firstStart,
                    lastEnd: lastEnd,
                    sectionRanges: sectionRanges,
                    periodHeight: periodHeight,
                    totalWidth: totalWidth
                )
            }
        } else {
            currentTimeIndicatorLine(
                date: Date(),
                firstStart: firstStart,
                lastEnd: lastEnd,
                sectionRanges: sectionRanges,
                periodHeight: periodHeight,
                totalWidth: totalWidth
            )
        }
    }

    @ViewBuilder
    func currentTimeIndicatorLine(
        date: Date,
        firstStart: Int,
        lastEnd: Int,
        sectionRanges: [(start: Int, end: Int)],
        periodHeight: CGFloat,
        totalWidth: CGFloat
    ) -> some View {
        let cal = Calendar.current
        let currentMinutes = cal.component(.hour, from: date) * 60 + cal.component(.minute, from: date)
        if currentMinutes >= firstStart && currentMinutes <= lastEnd {
            let yPos = Self.yOffset(forMinutes: currentMinutes, sectionRanges: sectionRanges, periodHeight: periodHeight, periodSpacing: periodSpacing)
            HStack(spacing: 0) {
                Circle()
                    .fill(Color.accentColor)
                    .frame(width: 7, height: 7)
                    .offset(x: -3.5)

                Rectangle()
                    .fill(Color.accentColor.opacity(0.85))
                    .frame(height: 1.5)
            }
            .frame(width: totalWidth)
            .offset(y: yPos - 3.5)
            .allowsHitTesting(false)
        }
    }
}
