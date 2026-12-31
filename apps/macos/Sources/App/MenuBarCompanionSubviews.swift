import SwiftUI
import ClassFlowCore

/// Isolated focus countdown banner with inline Pause/Resume, Finish, and Floating Pill controls.
struct MenuBarFocusBannerView: View {
    let session: FocusSession
    let targetMinutes: Int?
    let isPillVisible: Bool
    let isVisible: Bool
    let onTap: () -> Void
    let onTogglePause: () -> Void
    let onFinish: () -> Void
    let onTogglePill: () -> Void

    var body: some View {
        if session.pausedAt == nil && isVisible {
            let alignedOrigin = Date(timeIntervalSinceReferenceDate: floor(Date().timeIntervalSinceReferenceDate))
            TimelineView(.periodic(from: alignedOrigin, by: 1)) { context in
                bannerCard(now: context.date)
            }
        } else {
            bannerCard(now: Date())
        }
    }

    private func bannerCard(now: Date) -> some View {
        let isPaused = session.pausedAt != nil
        let isCountUp = session.mode == .countUp
        let displaySeconds = isCountUp ? session.elapsedSeconds(at: now) : session.remainingSeconds(at: now)
        let clock = FocusSession.formatClock(displaySeconds)
        let progress = session.progress(at: now)
        let detail = session.detailedProgressText(at: now, targetMinutes: targetMinutes)

        return VStack(spacing: 6) {
            HStack(spacing: 8) {
                Button(action: onTap) {
                    HStack(spacing: 7) {
                        Image(systemName: isPaused ? "pause.circle.fill" : (isCountUp ? "stopwatch.fill" : "timer"))
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(isPaused ? .orange : .accentColor)

                        VStack(alignment: .leading, spacing: 1) {
                            Text(session.title)
                                .font(.system(size: 11.5, weight: .semibold))
                                .foregroundColor(.primary)
                                .lineLimit(1)

                            Text(detail)
                                .font(.system(size: 10))
                                .foregroundColor(.secondary)
                                .lineLimit(1)
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                Spacer(minLength: 4)

                Text(clock)
                    .font(.system(size: 12.5, weight: .bold, design: .monospaced))
                    .monospacedDigit()
                    .foregroundColor(isPaused ? .orange : .accentColor)
            }

            if !isCountUp {
                let clampedProgress = max(0.001, CGFloat(min(1.0, max(0.0, progress))))
                ZStack(alignment: .leading) {
                    Rectangle().fill(Color.primary.opacity(0.08))
                    Rectangle()
                        .fill(isPaused ? Color.orange : Color.accentColor)
                        .scaleEffect(x: clampedProgress, y: 1, anchor: .leading)
                }
                .clipShape(Capsule())
                .frame(height: 3)
            }

            HStack(spacing: 6) {
                Button(action: onTogglePause) {
                    Label(isPaused ? "继续" : "暂停", systemImage: isPaused ? "play.fill" : "pause.fill")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundColor(.primary)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3.5)
                        .background(Capsule().fill(Color.primary.opacity(0.08)))
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)

                Button(action: onFinish) {
                    Label("结算", systemImage: "checkmark")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundColor(.green)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3.5)
                        .background(Capsule().fill(Color.green.opacity(0.14)))
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)

                Spacer()

                Button(action: onTogglePill) {
                    Label(isPillVisible ? "隐藏浮窗" : "桌面浮窗", systemImage: isPillVisible ? "pip.fill" : "pip")
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundColor(.secondary)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3.5)
                        .background(Capsule().fill(Color.primary.opacity(0.05)))
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(Color.accentColor.opacity(0.10))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .stroke(Color.accentColor.opacity(0.22), lineWidth: 0.75)
        )
    }
}

/// Compact row with isolated hover state to prevent whole-popover invalidation on pointer movement.
struct MenuBarCompactRow: View {
    let entry: MenuBarScheduleSnapshot.Entry
    let isCompleted: Bool
    let onTap: () -> Void

    @State private var isHovered: Bool = false

    var body: some View {
        Button(action: onTap) {
            HStack(spacing: 8) {
                if isCompleted {
                    Image(systemName: "checkmark")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundColor(.secondary.opacity(0.7))
                        .frame(width: 8)
                } else {
                    Circle()
                        .fill(Color(hex: entry.item.color))
                        .frame(width: 6.5, height: 6.5)
                }

                VStack(alignment: .leading, spacing: 1) {
                    Text(entry.item.title)
                        .font(.system(size: 11.5, weight: isCompleted ? .regular : .medium))
                        .foregroundColor(isCompleted ? .secondary : .primary)
                        .lineLimit(1)

                    if !entry.subtitleText.isEmpty && !isCompleted {
                        Text(entry.subtitleText)
                            .font(.system(size: 10))
                            .foregroundColor(.secondary)
                            .lineLimit(1)
                    }
                }

                Spacer(minLength: 6)

                Text(entry.timeRangeText)
                    .font(.system(size: 10.5, design: .monospaced))
                    .monospacedDigit()
                    .foregroundColor(.secondary)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(isHovered ? Color.primary.opacity(0.06) : Color.clear)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovered in
            isHovered = hovered
        }
    }
}

struct MenuBarFooterIconButton: View {
    let systemName: String
    let helpText: String
    let action: () -> Void

    @State private var isHovered: Bool = false

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 11.5, weight: .medium))
                .foregroundColor(isHovered ? .primary : .secondary)
                .frame(width: 24, height: 24)
                .background(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(Color.primary.opacity(isHovered ? 0.10 : 0.05))
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(helpText)
        .onHover { hovered in
            isHovered = hovered
        }
    }
}
