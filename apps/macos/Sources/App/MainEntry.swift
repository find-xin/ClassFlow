import Foundation
import AppKit

@main
struct MainEntry {
    static func main() {
        let args = CommandLine.arguments
        let isMCP = args.contains("--mcp") ||
                    args.contains("-mcp") ||
                    args.contains("--openapi") ||
                    args.first?.hasSuffix("classflow-mcp") == true ||
                    (args.count > 1 && ["tools", "status", "sync", "call", "query", "query_timetable", "courses", "tasks", "events", "--help", "-h"].contains(args[1]))

        if let exportIdx = args.firstIndex(of: "--export-showcase") {
            let outputDir: String
            if exportIdx + 1 < args.count {
                outputDir = args[exportIdx + 1]
            } else {
                outputDir = FileManager.default.currentDirectoryPath + "/docs/showcase/macos"
            }
            MainActor.assumeIsolated {
                ShowcaseExporter.run(outputDirectory: outputDir)
            }
            return
        }

        if isMCP {
            MCPServer.run()
        } else {
            ClassFlowApp.main()
        }
    }
}
