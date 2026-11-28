import AppKit
@MainActor enum NativePicker {
    static func choose(folder: Bool = false, types: [UTType] = []) -> URL? {
        let panel = NSOpenPanel()
        panel.canChooseFiles = !folder
        panel.canChooseDirectories = folder
        panel.allowsMultipleSelection = false
        panel.allowedContentTypes = types
        return panel.runModal() == .OK ? panel.url : nil
    }
}
import UniformTypeIdentifiers
