import SwiftUI

/// Centralized visual tokens and reusable surface/button/header primitives for ClassFlow's macOS UI.
/// Keeping radii, adaptive surfaces, hairline borders, and accent styling in one place ensures that
/// Week View, Day View, Agenda, Study/Statistics, Settings, and secondary sheets share one cohesive native look.
public enum ClassFlowDesign {
    public static let cardRadius: CGFloat = 16
    public static let innerRowRadius: CGFloat = 11
    public static let controlRadius: CGFloat = 8
    public static let dayBadgeRadius: CGFloat = 6
    public static let sheetPadding: CGFloat = 20
    public static let sheetHeaderHeight: CGFloat = 48
    public static let sheetCornerRadius: CGFloat = 14

    // Consistent safe top-bar padding across top-level tabs to clear macOS window controls uniformly
    public static let topBarLeading: CGFloat = 76
    public static let topBarTrailing: CGFloat = 18
    public static let topBarTop: CGFloat = 14
    public static let topBarBottom: CGFloat = 10

    // Adaptive Light/Dark surfaces
    public static var cardFill: Color {
        Color(nsColor: .controlBackgroundColor).opacity(0.84)
    }

    public static var innerRowFill: Color {
        Color(nsColor: .textBackgroundColor).opacity(0.56)
    }

    public static var innerRowHoverFill: Color {
        Color(nsColor: .textBackgroundColor).opacity(0.84)
    }

    public static var hairlineBorder: Color {
        Color.primary.opacity(0.09)
    }

    public static var subtleBorder: Color {
        Color.primary.opacity(0.06)
    }
}

@MainActor
public enum ClassFlowPresentation {
    /// Presents a sheet slightly after dismissing a transient popover so SwiftUI/AppKit can finish
    /// tearing down the popover before the new presentation begins (avoids swallowed first clicks).
    public static func afterPopoverDismissal(
        delayMilliseconds: UInt64 = 180,
        _ action: @escaping @MainActor () -> Void
    ) {
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(delayMilliseconds))
            guard !Task.isCancelled else { return }
            action()
        }
    }
}

public enum ClassFlowPillTone {
    case primary
    case tinted
    case material
    case danger
}

private struct ClassFlowPillBorderRing: Shape {
    let lineWidth: CGFloat

    func path(in rect: CGRect) -> Path {
        guard rect.width > 0, rect.height > 0 else { return Path() }
        let outerRadius = min(rect.width, rect.height) / 2
        let insetRect = rect.insetBy(dx: lineWidth, dy: lineWidth)
        var path = Path()
        path.addRoundedRect(
            in: rect,
            cornerSize: CGSize(width: outerRadius, height: outerRadius),
            style: .circular
        )
        if insetRect.width > 0, insetRect.height > 0 {
            let innerRadius = min(insetRect.width, insetRect.height) / 2
            path.addRoundedRect(
                in: insetRect,
                cornerSize: CGSize(width: innerRadius, height: innerRadius),
                style: .circular
            )
        }
        return path
    }
}

@MainActor
public extension View {
    /// Unified capsule button treatment (`.primary` accent CTA, `.tinted` quick jump, `.material` secondary pill, or `.danger`).
    @ViewBuilder
    func classFlowPill(
        _ tone: ClassFlowPillTone,
        horizontalPadding: CGFloat = 12,
        verticalPadding: CGFloat = 5.5,
        isEnabled: Bool = true
    ) -> some View {
        if !isEnabled {
            let fillOpacity: Double = (tone == .primary) ? 0.08 : (tone == .danger ? 0.06 : 0.05)
            let strokeOpacity: Double = (tone == .primary) ? 0.10 : (tone == .danger ? 0.09 : 0.08)
            let textColor: Color = (tone == .primary || tone == .danger) ? .secondary : .secondary.opacity(0.8)
            self
                .foregroundColor(textColor)
                .padding(.horizontal, horizontalPadding)
                .padding(.vertical, verticalPadding)
                .background(Capsule(style: .circular).fill(Color.primary.opacity(fillOpacity)))
                .clipShape(Capsule(style: .circular))
                .overlay(ClassFlowPillBorderRing(lineWidth: 0.75).fill(Color.primary.opacity(strokeOpacity), style: FillStyle(eoFill: true)))
                .contentShape(Capsule(style: .circular))
        } else {
            switch tone {
            case .primary:
                self
                    .foregroundColor(.white)
                    .padding(.horizontal, horizontalPadding)
                    .padding(.vertical, verticalPadding)
                    .background(Capsule(style: .circular).fill(Color.accentColor))
                    .clipShape(Capsule(style: .circular))
                    .contentShape(Capsule(style: .circular))
            case .tinted:
                self
                    .foregroundColor(.accentColor)
                    .padding(.horizontal, horizontalPadding)
                    .padding(.vertical, verticalPadding)
                    .background(Capsule(style: .circular).fill(Color.accentColor.opacity(0.13)))
                    .clipShape(Capsule(style: .circular))
                    .overlay(ClassFlowPillBorderRing(lineWidth: 0.75).fill(Color.accentColor.opacity(0.22), style: FillStyle(eoFill: true)))
                    .contentShape(Capsule(style: .circular))
            case .material:
                self
                    .foregroundColor(.primary)
                    .padding(.horizontal, horizontalPadding)
                    .padding(.vertical, verticalPadding)
                    .background(Capsule(style: .circular).fill(Color(nsColor: .controlBackgroundColor).opacity(0.92)))
                    .clipShape(Capsule(style: .circular))
                    .overlay(ClassFlowPillBorderRing(lineWidth: 0.75).fill(ClassFlowDesign.hairlineBorder, style: FillStyle(eoFill: true)))
                    .contentShape(Capsule(style: .circular))
            case .danger:
                self
                    .foregroundColor(.red)
                    .padding(.horizontal, horizontalPadding)
                    .padding(.vertical, verticalPadding)
                    .background(Capsule(style: .circular).fill(Color.red.opacity(0.11)))
                    .clipShape(Capsule(style: .circular))
                    .overlay(ClassFlowPillBorderRing(lineWidth: 0.75).fill(Color.red.opacity(0.24), style: FillStyle(eoFill: true)))
                    .contentShape(Capsule(style: .circular))
            }
        }
    }

    /// Unified frosted/adaptive container card used across Agenda, Study Focus, Statistics, and Settings.
    func classFlowCard(
        cornerRadius: CGFloat = ClassFlowDesign.cardRadius,
        padding: CGFloat = 18
    ) -> some View {
        self
            .padding(padding)
            .background(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(ClassFlowDesign.cardFill)
                    .overlay(
                        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                            .strokeBorder(ClassFlowDesign.hairlineBorder, lineWidth: 0.6)
                    )
            )
    }

    /// Unified nested row treatment for schedules, todos, focus logs, and management lists.
    func classFlowInnerRow(
        cornerRadius: CGFloat = ClassFlowDesign.innerRowRadius,
        isHovered: Bool = false,
        isSelected: Bool = false
    ) -> some View {
        self
            .background(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(isHovered ? ClassFlowDesign.innerRowHoverFill : ClassFlowDesign.innerRowFill)
                    .overlay(
                        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                            .strokeBorder(
                                isSelected
                                    ? Color.accentColor
                                    : (isHovered ? Color.primary.opacity(0.10) : ClassFlowDesign.subtleBorder),
                                lineWidth: isSelected ? 1.5 : 0.6
                            )
                    )
            )
            .contentShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
    }

    /// Unified grouped form card used across course, semester, timetable profile, and task modal sheets.
    func classFlowFormCard(cornerRadius: CGFloat = 14) -> some View {
        self
            .background(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(ClassFlowDesign.cardFill)
                    .overlay(
                        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                            .strokeBorder(ClassFlowDesign.hairlineBorder, lineWidth: 0.6)
                    )
            )
    }
}

/// Unified modal sheet header with Cancel / centered Title (or custom center) / Primary Capsule Confirm,
/// matching CachyOS `EditorSheetHeader` and Android `ClassFlowEditorHeader` (48pt transparent bar + divider).
@MainActor
public struct ClassFlowFormHeader<Center: View>: View {
    public let title: String
    public let subtitle: String?
    public let cancelTitle: String
    public let confirmTitle: String
    public let confirmEnabled: Bool
    public let onCancel: () -> Void
    public let onConfirm: () -> Void
    private let hasCustomCenter: Bool
    private let customCenter: Center

    public init(
        title: String,
        subtitle: String? = nil,
        cancelTitle: String = "取消",
        confirmTitle: String = "保存",
        confirmEnabled: Bool = true,
        onCancel: @escaping () -> Void,
        onConfirm: @escaping () -> Void,
        @ViewBuilder customCenter: () -> Center
    ) {
        self.title = title
        self.subtitle = subtitle
        self.cancelTitle = cancelTitle
        self.confirmTitle = confirmTitle
        self.confirmEnabled = confirmEnabled
        self.onCancel = onCancel
        self.onConfirm = onConfirm
        self.hasCustomCenter = true
        self.customCenter = customCenter()
    }

    public init(
        title: String,
        subtitle: String? = nil,
        cancelTitle: String = "取消",
        confirmTitle: String = "保存",
        confirmEnabled: Bool = true,
        onCancel: @escaping () -> Void,
        onConfirm: @escaping () -> Void
    ) where Center == EmptyView {
        self.title = title
        self.subtitle = subtitle
        self.cancelTitle = cancelTitle
        self.confirmTitle = confirmTitle
        self.confirmEnabled = confirmEnabled
        self.onCancel = onCancel
        self.onConfirm = onConfirm
        self.hasCustomCenter = false
        self.customCenter = EmptyView()
    }

    public var body: some View {
        VStack(spacing: 0) {
            ZStack {
                if hasCustomCenter {
                    customCenter
                } else {
                    VStack(spacing: 1) {
                        Text(title)
                            .font(.system(size: 16, weight: .bold))
                            .foregroundColor(.primary)
                            .lineLimit(1)
                            .truncationMode(.tail)

                        if let subtitle, !subtitle.isEmpty {
                            Text(subtitle)
                                .font(.system(size: 10.5))
                                .foregroundColor(.secondary)
                                .lineLimit(1)
                                .truncationMode(.tail)
                        }
                    }
                    .padding(.horizontal, 96)
                }

                HStack {
                    Button(action: onCancel) {
                        Text(cancelTitle)
                            .font(.system(size: 14, weight: .medium))
                            .foregroundColor(.secondary)
                            .padding(.vertical, 6)
                            .padding(.trailing, 8)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .keyboardShortcut(.cancelAction)

                    Spacer()

                    Button(action: onConfirm) {
                        Text(confirmTitle)
                            .font(.system(size: 13, weight: .bold))
                            .classFlowPill(.primary, horizontalPadding: 14, verticalPadding: 5, isEnabled: confirmEnabled)
                    }
                    .buttonStyle(.plain)
                    .disabled(!confirmEnabled)
                    .keyboardShortcut("s", modifiers: .command)
                }
            }
            .padding(.horizontal, ClassFlowDesign.sheetPadding)
            .frame(height: ClassFlowDesign.sheetHeaderHeight)

            Divider()
        }
    }
}

/// Unified native sheet header shared by Settings, Entity Manager, Widgets, and utility dialogs,
/// matching CachyOS `SheetHeader` and Android `ClassFlowDialogHeader` (48pt transparent bar + divider).
@MainActor
public struct ClassFlowSheetHeader<Trailing: View>: View {
    public let title: String
    public let subtitle: String?
    public let dismissTitle: String?
    public let dismissTone: ClassFlowPillTone
    public let onDismiss: (() -> Void)?
    private let trailing: Trailing

    public init(
        title: String,
        subtitle: String? = nil,
        dismissTitle: String? = "完成",
        dismissTone: ClassFlowPillTone = .primary,
        onDismiss: (() -> Void)? = nil,
        @ViewBuilder trailing: () -> Trailing
    ) {
        self.title = title
        self.subtitle = subtitle
        self.dismissTitle = dismissTitle
        self.dismissTone = dismissTone
        self.onDismiss = onDismiss
        self.trailing = trailing()
    }

    public init(
        title: String,
        subtitle: String? = nil,
        dismissTitle: String? = "完成",
        dismissTone: ClassFlowPillTone = .primary,
        onDismiss: (() -> Void)? = nil
    ) where Trailing == EmptyView {
        self.init(
            title: title,
            subtitle: subtitle,
            dismissTitle: dismissTitle,
            dismissTone: dismissTone,
            onDismiss: onDismiss,
            trailing: { EmptyView() }
        )
    }

    public var body: some View {
        VStack(spacing: 0) {
            HStack(alignment: .center, spacing: 8) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(title)
                        .font(.system(size: 16, weight: .bold))
                        .foregroundColor(.primary)
                        .lineLimit(1)
                        .truncationMode(.tail)

                    if let subtitle, !subtitle.isEmpty {
                        Text(subtitle)
                            .font(.system(size: 11))
                            .foregroundColor(.secondary)
                            .lineLimit(1)
                            .truncationMode(.tail)
                    }
                }

                Spacer(minLength: 8)

                trailing

                if let onDismiss, let dismissTitle {
                    Button(action: onDismiss) {
                        Text(dismissTitle)
                            .font(.system(size: 13, weight: .bold))
                            .classFlowPill(dismissTone, horizontalPadding: 14, verticalPadding: 5)
                    }
                    .buttonStyle(.plain)
                    .keyboardShortcut(.cancelAction)
                }
            }
            .padding(.horizontal, ClassFlowDesign.sheetPadding)
            .frame(height: ClassFlowDesign.sheetHeaderHeight)

            Divider()
        }
    }
}
