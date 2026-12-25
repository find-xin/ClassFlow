import SwiftUI
import AppKit
import ClassFlowCore

/// Sheet enabling users to paste AISchedule or WakeUp open format JSON directly from the clipboard.
public struct PasteJSONImportSheet: View {
    @Bindable var appState: AppState
    @Binding var isPresented: Bool
    @State private var jsonText: String
    @State private var errorMessage: String? = nil

    public init(appState: AppState, isPresented: Binding<Bool>, initialText: String = "") {
        self.appState = appState
        self._isPresented = isPresented
        self._jsonText = State(initialValue: initialText)
    }

    public var body: some View {
        VStack(spacing: 0) {
            ClassFlowSheetHeader(
                title: "粘贴导入教务脚本 JSON",
                dismissTitle: "取消",
                dismissTone: .material,
                onDismiss: { isPresented = false }
            )

            VStack(alignment: .leading, spacing: 12) {
                Text("支持小爱课程表 (AISchedule) 开源适配规范与 WakeUp 课程表 JSON 格式。")
                    .font(.system(size: 12))
                    .foregroundColor(.secondary)

                TextEditor(text: $jsonText)
                    .font(.system(size: 12, design: .monospaced))
                    .scrollContentBackground(.hidden)
                    .padding(8)
                    .background(Color(nsColor: .controlBackgroundColor))
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .strokeBorder(ClassFlowDesign.hairlineBorder, lineWidth: 0.6)
                    )
                    .frame(minHeight: 160, maxHeight: .infinity)

                if let err = errorMessage {
                    Text(err)
                        .font(.system(size: 12))
                        .foregroundColor(.red)
                }

                HStack {
                    Button {
                        if let pb = NSPasteboard.general.string(forType: .string) {
                            jsonText = pb
                        }
                    } label: {
                        Text("从剪贴板粘贴")
                            .font(.system(size: 13, weight: .medium))
                            .classFlowPill(.material, horizontalPadding: 14, verticalPadding: 6)
                    }
                    .buttonStyle(.plain)

                    Spacer()

                    let canImport = !jsonText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                    Button {
                        errorMessage = nil
                        appState.importErrorMessage = nil
                        appState.importOpenFormatJSON(content: jsonText)
                        if let importErr = appState.importErrorMessage {
                            errorMessage = importErr
                        } else {
                            isPresented = false
                        }
                    } label: {
                        Text("解析并导入")
                            .font(.system(size: 13, weight: .bold))
                            .classFlowPill(.primary, horizontalPadding: 14, verticalPadding: 6)
                            .opacity(canImport ? 1.0 : 0.45)
                    }
                    .buttonStyle(.plain)
                    .disabled(!canImport)
                }
            }
            .padding(20)
        }
        .frame(width: 480, height: 420)
        .background(Color(nsColor: .windowBackgroundColor))
    }
}
