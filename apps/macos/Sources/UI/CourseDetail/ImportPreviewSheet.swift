import SwiftUI
import ClassFlowCore

/// Sheet displaying pre-commit diagnostics for imported .classflow packages,
/// matching WakeUp's serene card design language.
public struct ImportPreviewSheet: View {
    public let preview: ImportPreview
    public let onConfirm: (_ mode: ImportMode) -> Void
    public let onDismiss: () -> Void

    public enum ImportMode: String, CaseIterable {
        case merge = "合并导入 (推荐: 保留现有数据)"
        case replace = "替换导入 (覆盖冲突学期与课程)"
    }

    @State private var selectedMode: ImportMode = .merge
    @State private var isConfirmingReplace: Bool = false

    public init(
        preview: ImportPreview,
        onConfirm: @escaping (_ mode: ImportMode) -> Void,
        onDismiss: @escaping () -> Void
    ) {
        self.preview = preview
        self.onConfirm = onConfirm
        self.onDismiss = onDismiss
    }

    public var body: some View {
        VStack(spacing: 0) {
            ClassFlowSheetHeader(
                title: "导入课表文件预览",
                subtitle: "检测到合法的 ClassFlow 格式备份包",
                dismissTitle: "取消",
                dismissTone: .material,
                onDismiss: onDismiss
            )

            ScrollView {
                VStack(spacing: 12) {
                    // 1. Diagnostics Overview Card
                    VStack(alignment: .leading, spacing: 8) {
                        Text("数据概览")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundColor(.secondary)

                        VStack(spacing: 6) {
                            statRow(title: "包含学期", value: preview.semesterNames.joined(separator: ", "))
                            Divider()
                            statRow(title: "课程总数", value: "\(preview.totalCoursesCount) 门")
                            Divider()
                            statRow(title: "新增课程", value: "\(preview.newCoursesCount) 门")
                            if preview.conflictingCoursesCount > 0 {
                                Divider()
                                statRow(title: "同名冲突课程", value: "\(preview.conflictingCoursesCount) 门 (已存在同名)")
                            }
                            Divider()
                            statRow(title: "通用日程系列", value: "\(preview.calendarEventsCount) 个（含永久排除日期）")
                            Divider()
                            statRow(title: "例外规则", value: "\(preview.exceptionsCount) 条调课/停课记录")
                        }
                        .padding(12)
                        .classFlowFormCard()
                    }

                    // 2. Import Strategy Radio Cards
                    VStack(alignment: .leading, spacing: 8) {
                        Text("导入策略")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundColor(.secondary)

                        VStack(spacing: 8) {
                            strategyCard(
                                mode: .merge,
                                title: "合并导入 (推荐)",
                                subtitle: "保留当前课表，补充新学期、课程和日程，并合并永久排除日期"
                            )

                            strategyCard(
                                mode: .replace,
                                title: "覆盖导入（高风险）",
                                subtitle: "清空并替换全部现有学期与课程；v2 备份同时替换通用日程"
                            )

                            if selectedMode == .replace {
                                HStack(spacing: 6) {
                                    Image(systemName: "exclamationmark.triangle.fill")
                                        .foregroundColor(.red)
                                    Text("注意：覆盖导入会清空本地现有学期与课程，请确认已提前备份。")
                                        .font(.system(size: 11.5))
                                        .foregroundColor(.red)
                                }
                                .padding(10)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(Color.red.opacity(0.08))
                                .cornerRadius(8)
                            }
                        }
                    }
                }
                .padding(20)
            }

            Divider()

            // Footer Action
            HStack {
                Spacer()
                Button(action: {
                    if selectedMode == .replace {
                        isConfirmingReplace = true
                    } else {
                        onConfirm(selectedMode)
                    }
                }) {
                    Text(selectedMode == .replace ? "覆盖并导入" : "确认开始导入")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundColor(.white)
                        .padding(.horizontal, 22)
                        .padding(.vertical, 8)
                        .background(selectedMode == .replace ? Color.red : Color.accentColor)
                        .clipShape(Capsule())
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
        }
        .frame(width: 480)
        .frame(minHeight: 480, idealHeight: 540, maxHeight: 620)
        .background(Color(nsColor: .windowBackgroundColor))
        .confirmationDialog("确认清空并覆盖现有课表数据？", isPresented: $isConfirmingReplace, titleVisibility: .visible) {
            Button("确认覆盖导入", role: .destructive) {
                onConfirm(.replace)
            }
            Button("取消", role: .cancel) {}
        } message: {
            Text("当前本地的全部学期、课程和调课记录将被此备份包替换，无法撤销。")
        }
    }

    private func statRow(title: String, value: String) -> some View {
        HStack {
            Text(title)
                .foregroundColor(.secondary)
                .font(.system(size: 13))
            Spacer()
            Text(value)
                .font(.system(size: 13, weight: .semibold))
                .foregroundColor(.primary)
        }
    }

    private func strategyCard(mode: ImportMode, title: String, subtitle: String) -> some View {
        let isSelected = (selectedMode == mode)

        return Button(action: {
            selectedMode = mode
        }) {
            HStack(spacing: 12) {
                ZStack {
                    Circle()
                        .stroke(isSelected ? Color.accentColor : Color.secondary.opacity(0.35), lineWidth: 1.5)
                        .frame(width: 20, height: 20)

                    if isSelected {
                        Circle()
                            .fill(Color.accentColor)
                            .frame(width: 10, height: 10)
                    }
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.system(size: 13.5, weight: .semibold))
                        .foregroundColor(.primary)

                    Text(subtitle)
                        .font(.system(size: 11))
                        .foregroundColor(.secondary)
                }

                Spacer()
            }
            .padding(12)
            .classFlowInnerRow(cornerRadius: 12, isSelected: isSelected)
        }
        .buttonStyle(.plain)
    }
}
