import SwiftUI
import AppKit
import ClassFlowCore

/// Compact, draggable, non-activating frosted-glass desktop pill that keeps elapsed and remaining
/// focus progress visible above any workspace without stealing focus from the active application.
@MainActor
public final class FocusFloatingHUDController {
    public static let shared = FocusFloatingHUDController()

    public static let pillWidth: CGFloat = 304
    public static let pillHeight: CGFloat = 56
    private static let persistedOriginXKey = "classflow.focusPill.originX"
    private static let persistedOriginYKey = "classflow.focusPill.originY"

    private static func loadPersistedFrame(in visibleFrame: NSRect) -> NSRect? {
        let defaults = UserDefaults.standard
        guard defaults.object(forKey: persistedOriginXKey) != nil,
              defaults.object(forKey: persistedOriginYKey) != nil else {
            return nil
        }
        let x = defaults.double(forKey: persistedOriginXKey)
        let y = defaults.double(forKey: persistedOriginYKey)
        guard x.isFinite, y.isFinite else { return nil }
        return clampedFrame(
            NSRect(x: x, y: y, width: pillWidth, height: pillHeight),
            in: visibleFrame
        )
    }

    private static func savePersistedOrigin(_ origin: NSPoint) {
        let defaults = UserDefaults.standard
        defaults.set(Double(origin.x), forKey: persistedOriginXKey)
        defaults.set(Double(origin.y), forKey: persistedOriginYKey)
    }

    @Observable
    fileprivate final class Store {
        var session: FocusSession? = nil
        var targetMinutes: Int? = nil
        var isDisplayAwake: Bool = true
    }

    private let store = Store()
    private var panel: NonActivatingFocusPillPanel?
    private var hasUserPositionedPanel: Bool = false
    private var dragStartMouseLocation: NSPoint?
    private var dragStartWindowOrigin: NSPoint?
    nonisolated(unsafe) private var screenObserver: NSObjectProtocol?

    public var onTogglePause: (() -> Void)?
    public var onFinish: (() -> Void)?
    public var onOpenStudy: (() -> Void)?
    public var onHidePill: (() -> Void)?

    public var isVisible: Bool {
        panel?.isVisible ?? false
    }

    public var currentFrame: NSRect? {
        guard let panel, panel.isVisible else { return nil }
        return panel.frame
    }

    public init() {}

    deinit {
        if let observer = screenObserver {
            NotificationCenter.default.removeObserver(observer)
        }
    }

    /// Pure default placement anchored inside the top-right safe area of `visibleFrame`.
    public static func defaultFrame(in visibleFrame: NSRect) -> NSRect {
        let marginX: CGFloat = 18
        let marginY: CGFloat = 16
        let originX = max(visibleFrame.minX + 8, visibleFrame.maxX - pillWidth - marginX)
        let originY = max(visibleFrame.minY + 8, visibleFrame.maxY - pillHeight - marginY)
        return NSRect(x: originX, y: originY, width: pillWidth, height: pillHeight)
    }

    /// Enforces exact pill dimensions and clamps the origin strictly inside `visibleFrame` so the
    /// action buttons on the right edge can never clip off-screen.
    public static func clampedFrame(_ proposed: NSRect, in visibleFrame: NSRect, margin: CGFloat = 8) -> NSRect {
        let minX = visibleFrame.minX + margin
        let maxX = max(minX, visibleFrame.maxX - pillWidth - margin)
        let minY = visibleFrame.minY + margin
        let maxY = max(minY, visibleFrame.maxY - pillHeight - margin)
        let clampedX = min(max(proposed.origin.x, minX), maxX)
        let clampedY = min(max(proposed.origin.y, minY), maxY)
        return NSRect(x: clampedX, y: clampedY, width: pillWidth, height: pillHeight)
    }

    public func setDisplayAwake(_ awake: Bool) {
        guard store.isDisplayAwake != awake else { return }
        store.isDisplayAwake = awake
    }

    public func sync(session: FocusSession?, targetMinutes: Int?, enabled: Bool) {
        guard Bundle.main.bundleIdentifier != nil else {
            store.session = nil
            store.targetMinutes = nil
            return
        }
        let shouldShow = enabled && session != nil
        let isCurrentlyVisible = panel?.isVisible ?? false
        guard store.session != session || store.targetMinutes != targetMinutes || isCurrentlyVisible != shouldShow else {
            return
        }
        guard enabled, let session else {
            hide()
            return
        }
        store.session = session
        store.targetMinutes = targetMinutes
        showOrRefresh()
    }

    public func hide() {
        guard panel != nil || store.session != nil || store.targetMinutes != nil || dragStartMouseLocation != nil else {
            return
        }
        dragStartMouseLocation = nil
        dragStartWindowOrigin = nil
        // Clear session and tear down the NSPanel/NSHostingView so WindowServer backing stores
        // and 1Hz TimelineViews are completely released while hidden.
        store.session = nil
        store.targetMinutes = nil
        if let existingPanel = panel {
            existingPanel.orderOut(nil)
            existingPanel.contentView = nil
            existingPanel.close()
            panel = nil
        }
    }

    private func showOrRefresh() {
        installScreenObserverIfNeeded()

        if let existing = panel {
            enforceFrameGeometry(on: existing)
            if !existing.isVisible {
                existing.orderFrontRegardless()
            }
            return
        }

        let contentView = FocusMiniPillView(
            store: store,
            onTogglePause: { [weak self] in self?.onTogglePause?() },
            onFinish: { [weak self] in self?.onFinish?() },
            onOpenStudy: { [weak self] in self?.onOpenStudy?() },
            onHide: { [weak self] in self?.onHidePill?() },
            onDragChanged: { [weak self] in self?.handleDragChanged() },
            onDragEnded: { [weak self] in self?.handleDragEnded() }
        )

        let fixedSize = NSSize(width: Self.pillWidth, height: Self.pillHeight)
        let hostingView = FirstMouseFocusHostingView(rootView: contentView)
        hostingView.sizingOptions = []
        hostingView.frame = NSRect(origin: .zero, size: fixedSize)
        hostingView.autoresizingMask = [.width, .height]
        hostingView.wantsLayer = true
        hostingView.layer?.backgroundColor = NSColor.clear.cgColor

        let visibleFrame = activeScreenVisibleFrame()
        let initialFrame: NSRect
        if let savedFrame = Self.loadPersistedFrame(in: visibleFrame) {
            hasUserPositionedPanel = true
            initialFrame = savedFrame
        } else {
            initialFrame = Self.defaultFrame(in: visibleFrame)
        }
        let newPanel = NonActivatingFocusPillPanel(
            contentRect: initialFrame,
            styleMask: [.nonactivatingPanel, .borderless, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        newPanel.isFloatingPanel = true
        newPanel.level = .floating
        newPanel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        newPanel.isOpaque = false
        newPanel.backgroundColor = .clear
        newPanel.hasShadow = true
        newPanel.hidesOnDeactivate = false
        newPanel.isMovableByWindowBackground = false
        newPanel.contentMinSize = fixedSize
        newPanel.contentMaxSize = fixedSize
        newPanel.minSize = fixedSize
        newPanel.maxSize = fixedSize
        newPanel.contentView = hostingView
        newPanel.setFrame(initialFrame, display: true)
        newPanel.orderFrontRegardless()
        self.panel = newPanel
    }

    public static func makeShowcaseView(session: FocusSession, targetMinutes: Int?) -> AnyView {
        let localStore = Store()
        localStore.session = session
        localStore.targetMinutes = targetMinutes
        return AnyView(
            FocusMiniPillView(
                store: localStore,
                onTogglePause: {},
                onFinish: {},
                onOpenStudy: {},
                onHide: {},
                onDragChanged: {},
                onDragEnded: {}
            )
        )
    }

    private func installScreenObserverIfNeeded() {
        guard screenObserver == nil else { return }
        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self, let panel = self.panel, panel.isVisible else { return }
                self.enforceFrameGeometry(on: panel)
            }
        }
    }

    private func enforceFrameGeometry(on panel: NSPanel) {
        let visibleFrame = targetVisibleFrame(for: panel)
        let target: NSRect
        if hasUserPositionedPanel {
            target = Self.clampedFrame(panel.frame, in: visibleFrame)
        } else if let savedFrame = Self.loadPersistedFrame(in: visibleFrame) {
            hasUserPositionedPanel = true
            target = savedFrame
        } else {
            target = Self.defaultFrame(in: visibleFrame)
        }
        if panel.frame != target {
            panel.setFrame(target, display: true)
        }
    }

    private func activeScreenVisibleFrame() -> NSRect {
        let mouse = NSEvent.mouseLocation
        let screen = NSScreen.screens.first(where: { NSMouseInRect(mouse, $0.frame, false) })
            ?? NSScreen.main
            ?? NSScreen.screens.first
        return screen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
    }

    private func targetVisibleFrame(for panel: NSPanel) -> NSRect {
        let center = NSPoint(x: panel.frame.midX, y: panel.frame.midY)
        if let containing = NSScreen.screens.first(where: { NSMouseInRect(center, $0.frame, false) }) {
            return containing.visibleFrame
        }
        return panel.screen?.visibleFrame ?? activeScreenVisibleFrame()
    }

    private func handleDragChanged() {
        guard let panel else { return }
        let currentMouse = NSEvent.mouseLocation
        if dragStartMouseLocation == nil || dragStartWindowOrigin == nil {
            dragStartMouseLocation = currentMouse
            dragStartWindowOrigin = panel.frame.origin
            return
        }
        guard let startMouse = dragStartMouseLocation, let startOrigin = dragStartWindowOrigin else { return }
        let proposedOrigin = NSPoint(
            x: startOrigin.x + (currentMouse.x - startMouse.x),
            y: startOrigin.y + (currentMouse.y - startMouse.y)
        )
        let proposedFrame = NSRect(origin: proposedOrigin, size: NSSize(width: Self.pillWidth, height: Self.pillHeight))
        let screenFrame = NSScreen.screens.first(where: { NSMouseInRect(currentMouse, $0.frame, false) })?.visibleFrame
            ?? targetVisibleFrame(for: panel)
        let clamped = Self.clampedFrame(proposedFrame, in: screenFrame)
        panel.setFrame(clamped, display: true)
        hasUserPositionedPanel = true
    }

    private func handleDragEnded() {
        dragStartMouseLocation = nil
        dragStartWindowOrigin = nil
        if let panel {
            enforceFrameGeometry(on: panel)
            if hasUserPositionedPanel {
                Self.savePersistedOrigin(panel.frame.origin)
            }
        }
    }
}

private final class NonActivatingFocusPillPanel: NSPanel {
    // Allow controls inside this .nonactivatingPanel to receive clicks cleanly without
    // activating the parent application or stealing focus from other apps.
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

private final class FirstMouseFocusHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override var mouseDownCanMoveWindow: Bool { false }
}

private struct FocusMiniPillView: View {
    let store: FocusFloatingHUDController.Store
    let onTogglePause: () -> Void
    let onFinish: () -> Void
    let onOpenStudy: () -> Void
    let onHide: () -> Void
    let onDragChanged: () -> Void
    let onDragEnded: () -> Void

    var body: some View {
        Group {
            if let session = store.session {
                pillShell(session: session)
            } else {
                Color.clear
            }
        }
        .frame(
            width: FocusFloatingHUDController.pillWidth,
            height: FocusFloatingHUDController.pillHeight
        )
    }

    private func pillShell(session: FocusSession) -> some View {
        let isPaused = session.pausedAt != nil
        let isCountUp = session.mode == .countUp
        let accent: Color = isPaused ? .orange : (isCountUp ? Color(hex: "#56A3A6") : Color.accentColor)
        let shouldTick = store.isDisplayAwake && !isPaused

        return Group {
            if shouldTick {
                let alignedOrigin = Date(timeIntervalSinceReferenceDate: floor(Date().timeIntervalSinceReferenceDate))
                TimelineView(.periodic(from: alignedOrigin, by: 1)) { context in
                    pillShellContent(session: session, isPaused: isPaused, isCountUp: isCountUp, accent: accent, now: context.date)
                }
            } else {
                pillShellContent(session: session, isPaused: isPaused, isCountUp: isCountUp, accent: accent, now: Date())
            }
        }
        .frame(
            width: FocusFloatingHUDController.pillWidth,
            height: FocusFloatingHUDController.pillHeight
        )
        .background(.ultraThinMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(accent.opacity(0.28), lineWidth: 1)
        )
    }

    private func pillShellContent(
        session: FocusSession,
        isPaused: Bool,
        isCountUp: Bool,
        accent: Color,
        now: Date
    ) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                // Drag handle + live clock info driven by single shared 1Hz TimelineView
                HStack(spacing: 7) {
                    Image(systemName: "line.3.horizontal")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundColor(.secondary.opacity(0.65))
                        .frame(width: 12)

                    Circle()
                        .fill(accent)
                        .frame(width: 8, height: 8)

                    FocusMiniPillClockReadout(
                        session: session,
                        targetMinutes: store.targetMinutes,
                        accent: accent,
                        now: now
                    )
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                .contentShape(Rectangle())
                .onTapGesture(perform: onOpenStudy)
                .gesture(
                    DragGesture(minimumDistance: 5)
                        .onChanged { _ in onDragChanged() }
                        .onEnded { _ in onDragEnded() }
                )
                .help("拖动移动位置 · 点击打开专注页面")

                HStack(spacing: 5) {
                    pillActionButton(
                        systemName: isPaused ? "play.fill" : "pause.fill",
                        tint: accent,
                        help: isPaused ? "继续专注" : "暂停专注",
                        action: onTogglePause
                    )
                    pillActionButton(
                        systemName: "checkmark",
                        tint: .green,
                        help: "结算本次专注",
                        action: onFinish
                    )
                    pillActionButton(
                        systemName: "xmark",
                        tint: .secondary,
                        help: "暂时隐藏（下次专注仍按设置显示）",
                        action: onHide
                    )
                }
                .fixedSize()
                .layoutPriority(2)
            }
            .padding(.leading, 10)
            .padding(.trailing, 10)
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            FocusMiniPillProgressTrack(session: session, accent: accent, now: now)
        }
    }

    private func pillActionButton(systemName: String, tint: Color, help: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 11, weight: .bold))
                .foregroundColor(tint)
                .frame(width: 26, height: 26)
                .background(tint.opacity(0.14))
                .clipShape(Circle())
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .help(help)
        .accessibilityLabel(help)
    }
}

private struct FocusMiniPillClockReadout: View {
    let session: FocusSession
    let targetMinutes: Int?
    let accent: Color
    let now: Date

    var body: some View {
        let isPaused = session.pausedAt != nil
        let isCountUp = session.mode == .countUp
        let primaryClock = FocusSession.formatClock(
            isCountUp ? session.elapsedSeconds(at: now) : session.remainingSeconds(at: now)
        )
        let secondaryText: String = {
            let elapsed = FocusSession.formatCompactDuration(session.elapsedSeconds(at: now))
            if isCountUp {
                if let target = targetMinutes, target > 0 {
                    return "\(session.title) · 目标 \(target)m"
                }
                return session.title
            }
            return "已专注 \(elapsed) · \(session.title)"
        }()

        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 5) {
                Text(primaryClock)
                    .font(.system(size: 15, weight: .bold, design: .monospaced))
                    .monospacedDigit()
                    .foregroundColor(.primary)
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)

                Text(isPaused ? "已暂停" : (isCountUp ? "正向" : "剩余"))
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundColor(accent)
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
                    .padding(.horizontal, 5)
                    .padding(.vertical, 1)
                    .background(accent.opacity(0.14))
                    .clipShape(Capsule())
            }

            Text(secondaryText)
                .font(.system(size: 10.5))
                .foregroundColor(.secondary)
                .lineLimit(1)
                .truncationMode(.tail)
        }
    }
}

private struct FocusMiniPillProgressTrack: View {
    let session: FocusSession
    let accent: Color
    let now: Date

    var body: some View {
        let progress = session.mode == .countUp ? 1.0 : session.progress(at: now)
        let clamped = min(1.0, max(0.0, progress))
        ZStack(alignment: .leading) {
            Rectangle().fill(Color.primary.opacity(0.08))
            Rectangle()
                .fill(accent)
                .scaleEffect(x: max(0.001, CGFloat(clamped)), y: 1, anchor: .leading)
        }
        .frame(height: 3)
    }
}
