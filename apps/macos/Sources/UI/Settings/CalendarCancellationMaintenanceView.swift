import SwiftUI
import ClassFlowCore

struct CalendarCancellationMaintenanceView: View {
    @Bindable var appState: AppState
    @State private var plan: CalendarCancellationCleanup.Plan?
    @State private var removeRedundant = true
    @State private var message: String?
    @State private var applying = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Toggle("迁移后清理冗余取消记录", isOn: $removeRedundant)
                .toggleStyle(.switch)
                .onChange(of: removeRedundant) { plan = nil }
            Button {
                plan = appState.previewCalendarCancellationCleanup(removeRedundant: removeRedundant)
                message = nil
            } label: {
                Text("预览批量清理")
                    .font(.system(size: 12.5, weight: .medium))
                    .classFlowPill(.material, horizontalPadding: 12, verticalPadding: 5)
            }
            .buttonStyle(.plain)
            if let plan {
                Text("涉及 \(plan.affectedSeries.count) 个系列，新增 \(plan.migratedDates) 个排除日期，清理 \(plan.removed.count) 条（重复 \(plan.duplicateRecords) 条），保留 \(plan.skippedRecords) 条。")
                    .font(.caption).textSelection(.enabled)
                ScrollView {
                    VStack(alignment: .leading, spacing: 4) {
                        ForEach(plan.affectedSeries) { event in
                            Text("\(event.title)：\(event.excludedDates.joined(separator: "、"))").font(.caption)
                        }
                    }
                }.frame(maxHeight: 110)
                let canApply = !(applying || (plan.changedSeries == 0 && plan.removed.isEmpty))
                Button {
                    applying = true
                    Task {
                        do { try await appState.applyCalendarCancellationCleanup(plan); message = "已完成清理。"; self.plan = nil }
                        catch { message = error.localizedDescription; self.plan = nil }
                        applying = false
                    }
                } label: {
                    Text("执行迁移与清理")
                        .font(.system(size: 12.5, weight: .bold))
                        .classFlowPill(.primary, horizontalPadding: 14, verticalPadding: 5, isEnabled: canApply)
                }
                .buttonStyle(.plain)
                .disabled(!canApply)
            }
            if let message { Text(message).font(.caption).textSelection(.enabled) }
        }
    }
}
