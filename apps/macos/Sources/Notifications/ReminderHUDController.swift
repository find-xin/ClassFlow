import SwiftUI
import AppKit

/// Abstraction for presenting high-visibility in-app reminder cards on macOS.
@MainActor
public protocol ReminderHUDPresenting: AnyObject {
    func present(
        reminder: ScheduledReminder,
        soundOption: ReminderSoundOption,
        onOpen: @escaping () -> Void,
        onSnooze: @escaping (Int) -> Void,
        onDismiss: @escaping () -> Void
    )
    func dismiss(id: String)
    func dismissAll()
}

/// Non-activating floating NSPanel presenter that renders native macOS 15 frosted reminder cards
/// in the top-right corner of the active screen without stealing keyboard focus.
@MainActor
public final class FloatingReminderHUDController: ReminderHUDPresenting {
    public static let shared = FloatingReminderHUDController()

    fileprivate struct ActiveCard: Identifiable {
        let id: String
        let reminder: ScheduledReminder
        let onOpen: () -> Void
        let onSnooze: (Int) -> Void
        let onDismiss: () -> Void
    }

    @Observable
    fileprivate final class Store {
        var cards: [ActiveCard] = []
    }

    private let store = Store()
    private var panel: NSPanel?
    private var hostingView: FirstMouseReminderHostingView<FloatingReminderStackView>?
    private var autoDismissTasks: [String: Task<Void, Never>] = [:]
    private let autoDismissSeconds: TimeInterval = 120

    public init() {}

    public func present(
        reminder: ScheduledReminder,
        soundOption: ReminderSoundOption,
        onOpen: @escaping () -> Void,
        onSnooze: @escaping (Int) -> Void,
        onDismiss: @escaping () -> Void
    ) {
        // Never spawn GUI windows during CLI or XCTest/Swift Testing runs without an app bundle.
        guard Bundle.main.bundleIdentifier != nil else { return }

        soundOption.playPreview()

        let card = ActiveCard(
            id: reminder.id,
            reminder: reminder,
            onOpen: onOpen,
            onSnooze: onSnooze,
            onDismiss: onDismiss
        )

        store.cards.removeAll { $0.id == reminder.id }
        store.cards.insert(card, at: 0)
        if store.cards.count > 3 {
            let dropped = store.cards.removeLast()
            autoDismissTasks[dropped.id]?.cancel()
            autoDismissTasks.removeValue(forKey: dropped.id)
        }

        autoDismissTasks[reminder.id]?.cancel()
        autoDismissTasks[reminder.id] = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(self?.autoDismissSeconds ?? 120))
            guard !Task.isCancelled else { return }
            self?.dismiss(id: reminder.id)
        }

        showOrResizePanel()
    }

    public func dismiss(id: String) {
        autoDismissTasks[id]?.cancel()
        autoDismissTasks.removeValue(forKey: id)
        if let idx = store.cards.firstIndex(where: { $0.id == id }) {
            let card = store.cards.remove(at: idx)
            card.onDismiss()
        }
        if store.cards.isEmpty {
            teardownPanel()
        } else {
            showOrResizePanel()
        }
    }

    public func dismissAll() {
        for task in autoDismissTasks.values { task.cancel() }
        autoDismissTasks.removeAll()
        store.cards.removeAll()
        teardownPanel()
    }

    private func teardownPanel() {
        if let existing = panel {
            existing.orderOut(nil)
            existing.contentView = nil
            existing.close()
            panel = nil
        }
        hostingView = nil
    }

    private func showOrResizePanel() {
        let cardWidth: CGFloat = 376
        let estimatedHeight = min(560, max(156, CGFloat(store.cards.count) * 168 + 16))
        let mouse = NSEvent.mouseLocation
        let screen = NSScreen.screens.first(where: { NSMouseInRect(mouse, $0.frame, false) })
            ?? NSScreen.main
            ?? NSScreen.screens.first
        let visibleFrame = screen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        // Offset below the floating focus pill when it occupies the top-right corner so the two never stack.
        var topOffset: CGFloat = 14
        if let pillFrame = FocusFloatingHUDController.shared.currentFrame,
           pillFrame.maxX >= visibleFrame.maxX - 420 && pillFrame.maxY >= visibleFrame.maxY - 120 {
            topOffset = max(topOffset, (visibleFrame.maxY - pillFrame.minY) + 10)
        }
        let originX = max(visibleFrame.minX + 8, visibleFrame.maxX - cardWidth - 16)
        let originY = max(visibleFrame.minY + 8, visibleFrame.maxY - estimatedHeight - topOffset)
        let targetFrame = NSRect(x: originX, y: originY, width: cardWidth, height: estimatedHeight)

        let panel = self.panel ?? makePanel()
        if let existingHosting = self.hostingView {
            existingHosting.frame = NSRect(origin: .zero, size: targetFrame.size)
        } else {
            let contentView = FloatingReminderStackView(
                store: store,
                onOpen: { [weak self] card in
                    card.onOpen()
                    self?.removeCardSilently(id: card.id)
                },
                onSnooze: { [weak self] card, minutes in
                    card.onSnooze(minutes)
                    self?.removeCardSilently(id: card.id)
                },
                onDismiss: { [weak self] card in
                    self?.dismiss(id: card.id)
                }
            )
            let newHosting = FirstMouseReminderHostingView(rootView: contentView)
            newHosting.sizingOptions = []
            newHosting.frame = NSRect(origin: .zero, size: targetFrame.size)
            newHosting.autoresizingMask = [.width, .height]
            newHosting.wantsLayer = true
            newHosting.layer?.backgroundColor = NSColor.clear.cgColor
            panel.contentView = newHosting
            self.hostingView = newHosting
        }
        panel.setFrame(targetFrame, display: true)
        panel.orderFrontRegardless()
        self.panel = panel
    }

    private func removeCardSilently(id: String) {
        autoDismissTasks[id]?.cancel()
        autoDismissTasks.removeValue(forKey: id)
        store.cards.removeAll { $0.id == id }
        if store.cards.isEmpty {
            teardownPanel()
        } else {
            showOrResizePanel()
        }
    }

    public static func makeShowcaseView(reminders: [ScheduledReminder]) -> AnyView {
        let localStore = Store()
        localStore.cards = reminders.map { reminder in
            ActiveCard(
                id: reminder.id,
                reminder: reminder,
                onOpen: {},
                onSnooze: { _ in },
                onDismiss: {}
            )
        }
        return AnyView(
            FloatingReminderStackView(
                store: localStore,
                onOpen: { _ in },
                onSnooze: { _, _ in },
                onDismiss: { _ in }
            )
            .frame(width: 376)
        )
    }

    private func makePanel() -> NSPanel {
        let panel = NonActivatingReminderPanel(
            contentRect: NSRect(x: 0, y: 0, width: 376, height: 170),
            styleMask: [.nonactivatingPanel, .borderless, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        panel.isFloatingPanel = true
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.hidesOnDeactivate = false
        panel.isMovableByWindowBackground = false
        return panel
    }
}

private final class NonActivatingReminderPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

private final class FirstMouseReminderHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override var mouseDownCanMoveWindow: Bool { false }
}

private struct FloatingReminderStackView: View {
    let store: FloatingReminderHUDController.Store
    let onOpen: (FloatingReminderHUDController.ActiveCard) -> Void
    let onSnooze: (FloatingReminderHUDController.ActiveCard, Int) -> Void
    let onDismiss: (FloatingReminderHUDController.ActiveCard) -> Void

    var body: some View {
        VStack(spacing: 10) {
            ForEach(store.cards) { card in
                FloatingReminderCardView(
                    reminder: card.reminder,
                    onOpen: { onOpen(card) },
                    onSnooze: { minutes in onSnooze(card, minutes) },
                    onDismiss: { onDismiss(card) }
                )
            }
            Spacer(minLength: 0)
        }
        .padding(4)
        .background(Color.clear)
    }
}

private struct FloatingReminderCardView: View {
    let reminder: ScheduledReminder
    let onOpen: () -> Void
    let onSnooze: (Int) -> Void
    let onDismiss: () -> Void
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let appearance = Color.resolvedAppearance(hex: reminder.colorHex)
        let accent = appearance.color
        let accentInk: Color = colorScheme == .dark ? (appearance.isLight ? accent : Color.white.opacity(0.92)) : appearance.deepShade

        HStack(spacing: 0) {
            RoundedRectangle(cornerRadius: 2)
                .fill(accent)
                .frame(width: 4)
                .padding(.vertical, 12)
                .padding(.leading, 10)

            VStack(alignment: .leading, spacing: 8) {
                // Header row: Category pill + isolated countdown badge + close
                HStack(spacing: 6) {
                    HStack(spacing: 4) {
                        Image(systemName: reminder.category.systemImage)
                            .font(.system(size: 10.5, weight: .semibold))
                        Text(reminder.category.badgeText)
                            .font(.system(size: 11, weight: .semibold))
                    }
                    .foregroundColor(accentInk)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(accent.opacity(0.16))
                    .clipShape(Capsule())

                    ReminderCountdownBadgeView(reminder: reminder)

                    Spacer(minLength: 4)

                    Button(action: onDismiss) {
                        Image(systemName: "xmark")
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundColor(.secondary)
                            .frame(width: 22, height: 22)
                            .background(Color.primary.opacity(0.06))
                            .clipShape(Circle())
                            .contentShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .help("关闭提醒")
                    .accessibilityLabel("关闭提醒")
                }

                // Title & details
                VStack(alignment: .leading, spacing: 3) {
                    Text(reminder.title)
                        .font(.system(size: 14.5, weight: .bold))
                        .foregroundColor(.primary)
                        .lineLimit(2)

                    if let subtitle = reminder.subtitle, !subtitle.isEmpty {
                        Text(subtitle)
                            .font(.system(size: 12, weight: .medium))
                            .foregroundColor(.primary.opacity(0.85))
                            .lineLimit(1)
                    }

                    Text(reminder.body)
                        .font(.system(size: 11.5))
                        .foregroundColor(.secondary)
                        .lineLimit(2)
                }

                // Actions
                HStack(spacing: 6) {
                    if reminder.allowsSnooze {
                        Button("稍后 5 分钟") { onSnooze(5) }
                            .buttonStyle(ReminderPillButtonStyle(prominent: false, tint: .secondary))
                        Button("稍后 10 分钟") { onSnooze(10) }
                            .buttonStyle(ReminderPillButtonStyle(prominent: false, tint: .secondary))
                    }
                    Spacer(minLength: 4)
                    Button("查看") { onOpen() }
                        .buttonStyle(ReminderPillButtonStyle(prominent: false, tint: accentInk))
                    Button("知道了") { onDismiss() }
                        .buttonStyle(ReminderPillButtonStyle(
                            prominent: true,
                            tint: accent,
                            prominentForeground: Color.preferredForeground(onHex: reminder.colorHex)
                        ))
                }
                .padding(.top, 2)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 12)
        }
        .background(.ultraThinMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(accent.opacity(0.32), lineWidth: 1)
        )
    }
}

private struct ReminderCountdownBadgeView: View {
    let reminder: ScheduledReminder
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        if reminder.category == .dailyBriefing || reminder.category == .focusComplete || reminder.eventStartDate == nil {
            badgeLabel(for: reminder.startTimeText)
        } else {
            let alignedOrigin = Date(timeIntervalSinceReferenceDate: floor(Date().timeIntervalSinceReferenceDate))
            TimelineView(.periodic(from: alignedOrigin, by: 15)) { context in
                badgeLabel(for: relativeCountdown(now: context.date))
            }
        }
    }

    @ViewBuilder
    private func badgeLabel(for text: String?) -> some View {
        if let text, !text.isEmpty {
            let baseColor: Color = reminder.isStartAlert
                ? (colorScheme == .dark
                    ? Color(red: 1.0, green: 0.50, blue: 0.46)
                    : Color(red: 0.72, green: 0.12, blue: 0.10))
                : (colorScheme == .dark
                    ? Color(red: 1.0, green: 0.74, blue: 0.32)
                    : Color(red: 0.68, green: 0.34, blue: 0.0))
            Text(text)
                .font(.system(size: 11, weight: .bold))
                .foregroundColor(baseColor)
                .padding(.horizontal, 7)
                .padding(.vertical, 3)
                .background(baseColor.opacity(colorScheme == .dark ? 0.20 : 0.12))
                .clipShape(Capsule())
        }
    }

    private func relativeCountdown(now: Date) -> String? {
        guard let start = reminder.eventStartDate else { return reminder.startTimeText }
        let deltaSeconds = start.timeIntervalSince(now)
        if deltaSeconds <= 45 && deltaSeconds >= -180 {
            return "现在开始"
        }
        if deltaSeconds < -180 {
            let ago = Int((-deltaSeconds) / 60)
            return "已开始 \(ago) 分钟"
        }
        let mins = Int(ceil(deltaSeconds / 60))
        if mins < 60 {
            return "\(mins) 分钟后"
        }
        let hours = mins / 60
        let rem = mins % 60
        return rem == 0 ? "\(hours) 小时后" : "\(hours)h \(rem)m 后"
    }
}

private struct ReminderPillButtonStyle: ButtonStyle {
    let prominent: Bool
    let tint: Color
    var prominentForeground: Color = .white

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 11.5, weight: .semibold))
            .foregroundColor(prominent ? prominentForeground : tint)
            .padding(.horizontal, 9)
            .padding(.vertical, 5)
            .background(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(prominent ? tint : tint.opacity(0.12))
            )
            .contentShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
            .opacity(configuration.isPressed ? 0.78 : 1.0)
    }
}
