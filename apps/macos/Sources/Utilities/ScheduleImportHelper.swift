import AppKit
import UniformTypeIdentifiers

/// Shared file open panel and extension dispatcher used by both the main window placeholder and toolbar import menu.
@MainActor
enum ScheduleImportHelper {
    static func openImportDialog(
        appState: AppState,
        allowedExtensions: [String] = ["classflow", "ics", "json"]
    ) {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        let types = allowedExtensions.compactMap { UTType(filenameExtension: $0) }
        if !types.isEmpty {
            panel.allowedContentTypes = types
        }
        guard panel.runModal() == .OK, let url = panel.url else { return }
        let ext = url.pathExtension.lowercased()
        do {
            if ext == "classflow" {
                let data = try Data(contentsOf: url)
                appState.stageClassFlowImport(from: data)
            } else if ext == "ics" {
                let content = try String(contentsOf: url, encoding: .utf8)
                appState.importICS(content: content)
            } else if ext == "json" {
                let content = try String(contentsOf: url, encoding: .utf8)
                appState.importOpenFormatJSON(content: content)
            } else {
                appState.importErrorMessage = "不支持的文件格式（.\(ext)），请选择 .classflow、.ics 或 .json 文件。"
            }
        } catch {
            appState.importErrorMessage = "读取文件失败：\(error.localizedDescription)"
        }
    }
}
