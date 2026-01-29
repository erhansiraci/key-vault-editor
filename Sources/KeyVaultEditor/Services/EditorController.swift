import Foundation
import AppKit
import Combine

/// Native text editor controller using NSTextView
@MainActor
final class EditorController: ObservableObject {
    @Published var content: String = ""
    @Published var hasUnsavedChanges = false

    var onContentChange: ((String) -> Void)?
    var onSaveRequested: (() -> Void)?

    private var originalContent = ""

    func setContent(_ content: String, language: String = "plaintext") {
        originalContent = content
        self.content = content
        hasUnsavedChanges = false
    }

    func getContent() async -> String {
        return content
    }

    func updateContent(_ newContent: String) {
        content = newContent
        hasUnsavedChanges = content != originalContent
        onContentChange?(newContent)
    }

    func formatDocument() {
        // Try to format as JSON if valid
        guard let data = content.data(using: .utf8),
              let json = try? JSONSerialization.jsonObject(with: data),
              let formatted = try? JSONSerialization.data(
                withJSONObject: json,
                options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
              ),
              let formattedString = String(data: formatted, encoding: .utf8) else {
            return
        }
        content = formattedString
        hasUnsavedChanges = content != originalContent
        onContentChange?(content)
    }
}
