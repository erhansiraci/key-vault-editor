import SwiftUI
import AppKit

// MARK: - Notifications

extension Notification.Name {
    static let showEditorSearch = Notification.Name("showEditorSearch")
}

struct EditorView: View {
    @EnvironmentObject var appState: AppState
    @StateObject private var editorController = EditorController()
    @State private var showSearchBar = false
    @State private var searchText = ""
    @State private var matchCount = 0
    @State private var currentMatchIndex = 0
    @FocusState private var isSearchFocused: Bool

    var body: some View {
        Group {
            if appState.selectedSecret == nil {
                EmptyStateView(
                    icon: "square.and.pencil",
                    title: "Select a Secret",
                    message: "Choose a secret to view or edit"
                )
            } else if appState.isLoadingSecretValue {
                VStack(spacing: 12) {
                    ProgressView()
                    Text("Loading secret...")
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                editorContent
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .saveSecret)) { _ in
            Task {
                await saveCurrentContent()
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .showEditorSearch)) { _ in
            showSearchBar = true
            isSearchFocused = true
        }
    }

    private var editorContent: some View {
        VStack(spacing: 0) {
            editorToolbar

            if showSearchBar {
                searchBar
            }

            Divider()

            NativeTextEditor(
                text: Binding(
                    get: { editorController.content },
                    set: { editorController.updateContent($0) }
                ),
                searchText: searchText,
                currentMatchIndex: currentMatchIndex,
                onMatchCountChanged: { count in
                    matchCount = count
                    if count > 0 && currentMatchIndex >= count {
                        currentMatchIndex = 0
                    }
                },
                onSave: {
                    Task {
                        await saveCurrentContent()
                    }
                }
            )
            .onChange(of: appState.secretValue) { newValue in
                editorController.setContent(newValue)
            }
            .onAppear {
                setupEditor()
            }
        }
    }

    private var searchBar: some View {
        HStack(spacing: 8) {
            HStack(spacing: 4) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(.secondary)

                TextField("Search...", text: $searchText)
                    .textFieldStyle(.plain)
                    .focused($isSearchFocused)
                    .onSubmit {
                        navigateToNextMatch()
                    }
                    .onExitCommand {
                        closeSearch()
                    }

                if !searchText.isEmpty {
                    Button {
                        searchText = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(6)
            .background(.quaternary)
            .cornerRadius(6)

            if !searchText.isEmpty {
                Text(matchCount > 0 ? "\(currentMatchIndex + 1)/\(matchCount)" : "No results")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()

                Button {
                    navigateToPreviousMatch()
                } label: {
                    Image(systemName: "chevron.up")
                }
                .buttonStyle(.borderless)
                .disabled(matchCount == 0)
                .keyboardShortcut("g", modifiers: [.command, .shift])

                Button {
                    navigateToNextMatch()
                } label: {
                    Image(systemName: "chevron.down")
                }
                .buttonStyle(.borderless)
                .disabled(matchCount == 0)
                .keyboardShortcut("g", modifiers: .command)
            }

            Spacer()

            Button {
                closeSearch()
            } label: {
                Image(systemName: "xmark")
            }
            .buttonStyle(.borderless)
            .keyboardShortcut(.escape, modifiers: [])
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(.bar)
    }

    private func navigateToNextMatch() {
        if matchCount > 0 {
            currentMatchIndex = (currentMatchIndex + 1) % matchCount
        }
    }

    private func navigateToPreviousMatch() {
        if matchCount > 0 {
            currentMatchIndex = (currentMatchIndex - 1 + matchCount) % matchCount
        }
    }

    private func closeSearch() {
        showSearchBar = false
        searchText = ""
        matchCount = 0
        currentMatchIndex = 0
    }

    private var editorToolbar: some View {
        HStack {
            // Secret info
            VStack(alignment: .leading, spacing: 2) {
                HStack {
                    Text(appState.selectedSecret?.name ?? "")
                        .font(.headline)

                    if appState.hasUnsavedChanges {
                        Circle()
                            .fill(.orange)
                            .frame(width: 8, height: 8)
                            .help("Unsaved changes")
                    }
                }

                if let contentType = appState.selectedSecret?.contentType {
                    Text(contentType)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            Spacer()

            // Editor actions
            HStack(spacing: 8) {
                Button {
                    showSearchBar.toggle()
                    if showSearchBar {
                        isSearchFocused = true
                    } else {
                        closeSearch()
                    }
                } label: {
                    Label("Search", systemImage: "magnifyingglass")
                }
                .help("Search (Cmd+F)")
                .keyboardShortcut("f", modifiers: .command)

                Button {
                    editorController.formatDocument()
                } label: {
                    Label("Format JSON", systemImage: "text.alignleft")
                }
                .help("Format as JSON")

                Button {
                    copyToClipboard()
                } label: {
                    Label("Copy", systemImage: "doc.on.doc")
                }
                .help("Copy to Clipboard")
            }
            .buttonStyle(.borderless)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(.bar)
    }

    private func setupEditor() {
        editorController.onContentChange = { content in
            appState.updateEditorContent(content)
        }

        if !appState.secretValue.isEmpty {
            editorController.setContent(appState.secretValue)
        }
    }

    private func saveCurrentContent() async {
        let content = await editorController.getContent()
        appState.editorContent = content
        await appState.saveSecret()
    }

    private func copyToClipboard() {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(editorController.content, forType: .string)
    }
}

// MARK: - Native Text Editor

struct NativeTextEditor: NSViewRepresentable {
    @Binding var text: String
    var searchText: String
    var currentMatchIndex: Int
    var onMatchCountChanged: ((Int) -> Void)?
    var onSave: (() -> Void)?

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    func makeNSView(context: Context) -> NSScrollView {
        let scrollView = NSTextView.scrollableTextView()
        guard let textView = scrollView.documentView as? NSTextView else {
            return scrollView
        }

        // Configure text view
        textView.isEditable = true
        textView.isSelectable = true
        textView.allowsUndo = true
        textView.isAutomaticQuoteSubstitutionEnabled = false
        textView.isAutomaticDashSubstitutionEnabled = false
        textView.isAutomaticTextReplacementEnabled = false
        textView.isAutomaticSpellingCorrectionEnabled = false

        // Monospace font
        textView.font = NSFont.monospacedSystemFont(ofSize: 13, weight: .regular)

        // Line number ruler
        let lineNumberView = LineNumberRulerView(textView: textView)
        scrollView.verticalRulerView = lineNumberView
        scrollView.hasVerticalRuler = true
        scrollView.rulersVisible = true

        // Text container
        textView.textContainer?.containerSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        textView.textContainer?.widthTracksTextView = true
        textView.isHorizontallyResizable = false
        textView.isVerticallyResizable = true

        // Padding
        textView.textContainerInset = NSSize(width: 8, height: 8)

        // Delegate
        textView.delegate = context.coordinator

        // Set initial text
        textView.string = text

        // Store reference
        context.coordinator.textView = textView

        return scrollView
    }

    func updateNSView(_ nsView: NSScrollView, context: Context) {
        guard let textView = nsView.documentView as? NSTextView else { return }

        // Only update if text has changed externally
        if textView.string != text {
            let selectedRange = textView.selectedRange()
            textView.string = text

            // Restore selection if possible
            if selectedRange.location <= text.count {
                textView.setSelectedRange(selectedRange)
            }

            // Update line numbers
            if let ruler = nsView.verticalRulerView as? LineNumberRulerView {
                ruler.needsDisplay = true
            }
        }

        // Update search highlighting
        context.coordinator.updateSearch(searchText: searchText, currentIndex: currentMatchIndex)
    }

    class Coordinator: NSObject, NSTextViewDelegate {
        var parent: NativeTextEditor
        weak var textView: NSTextView?
        private var currentSearchText = ""
        private var matchRanges: [NSRange] = []

        init(_ parent: NativeTextEditor) {
            self.parent = parent
        }

        func updateSearch(searchText: String, currentIndex: Int) {
            guard let textView = textView,
                  let textStorage = textView.textStorage else { return }

            // Clear previous highlighting if search changed or cleared
            if searchText != currentSearchText || searchText.isEmpty {
                let fullRange = NSRange(location: 0, length: textStorage.length)
                textStorage.removeAttribute(.backgroundColor, range: fullRange)
                matchRanges = []
            }

            currentSearchText = searchText

            guard !searchText.isEmpty else {
                parent.onMatchCountChanged?(0)
                return
            }

            // Find all matches
            let content = textView.string as NSString
            var ranges: [NSRange] = []
            var searchRange = NSRange(location: 0, length: content.length)

            while searchRange.location < content.length {
                let foundRange = content.range(
                    of: searchText,
                    options: .caseInsensitive,
                    range: searchRange
                )

                if foundRange.location != NSNotFound {
                    ranges.append(foundRange)
                    searchRange.location = foundRange.location + foundRange.length
                    searchRange.length = content.length - searchRange.location
                } else {
                    break
                }
            }

            matchRanges = ranges
            parent.onMatchCountChanged?(ranges.count)

            // Apply highlighting
            let fullRange = NSRange(location: 0, length: textStorage.length)
            textStorage.removeAttribute(.backgroundColor, range: fullRange)

            let highlightColor = NSColor.systemYellow.withAlphaComponent(0.3)
            let currentHighlightColor = NSColor.systemOrange.withAlphaComponent(0.5)

            for (index, range) in ranges.enumerated() {
                let color = index == currentIndex ? currentHighlightColor : highlightColor
                textStorage.addAttribute(.backgroundColor, value: color, range: range)
            }

            // Scroll to current match
            if !ranges.isEmpty && currentIndex < ranges.count {
                let currentRange = ranges[currentIndex]
                textView.scrollRangeToVisible(currentRange)
                textView.showFindIndicator(for: currentRange)
            }
        }

        func textDidChange(_ notification: Notification) {
            guard let textView = notification.object as? NSTextView else { return }
            parent.text = textView.string

            // Update line numbers
            if let scrollView = textView.enclosingScrollView,
               let ruler = scrollView.verticalRulerView as? LineNumberRulerView {
                ruler.needsDisplay = true
            }

            // Re-run search if active
            if !currentSearchText.isEmpty {
                updateSearch(searchText: currentSearchText, currentIndex: 0)
            }
        }

        func textView(_ textView: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
            return false
        }
    }
}

// MARK: - Line Number Ruler

class LineNumberRulerView: NSRulerView {
    private weak var textView: NSTextView?

    init(textView: NSTextView) {
        self.textView = textView
        super.init(scrollView: textView.enclosingScrollView!, orientation: .verticalRuler)
        self.clientView = textView
        self.ruleThickness = 40

        // Observe text changes
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(textDidChange),
            name: NSText.didChangeNotification,
            object: textView
        )
    }

    required init(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    @objc private func textDidChange(_ notification: Notification) {
        needsDisplay = true
    }

    override func drawHashMarksAndLabels(in rect: NSRect) {
        guard let textView = textView,
              let layoutManager = textView.layoutManager,
              let textContainer = textView.textContainer else { return }

        // Background
        let bgColor = NSColor.textBackgroundColor.withAlphaComponent(0.5)
        bgColor.setFill()
        rect.fill()

        // Text attributes
        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.monospacedSystemFont(ofSize: 11, weight: .regular),
            .foregroundColor: NSColor.secondaryLabelColor
        ]

        let visibleRect = scrollView?.contentView.bounds ?? rect
        let textInset = textView.textContainerInset

        // Get visible glyph range
        let visibleGlyphRange = layoutManager.glyphRange(forBoundingRect: visibleRect, in: textContainer)
        let visibleCharRange = layoutManager.characterRange(forGlyphRange: visibleGlyphRange, actualGlyphRange: nil)

        // Count lines
        let string = textView.string as NSString
        var lineNumber = 1

        // Count lines before visible range
        string.enumerateSubstrings(in: NSRange(location: 0, length: visibleCharRange.location), options: [.byLines, .substringNotRequired]) { _, _, _, _ in
            lineNumber += 1
        }

        // Draw line numbers for visible lines
        var charIndex = visibleCharRange.location
        while charIndex < NSMaxRange(visibleCharRange) {
            let lineRange = string.lineRange(for: NSRange(location: charIndex, length: 0))
            let glyphRange = layoutManager.glyphRange(forCharacterRange: lineRange, actualCharacterRange: nil)

            var lineRect = layoutManager.boundingRect(forGlyphRange: glyphRange, in: textContainer)
            lineRect.origin.y += textInset.height

            let lineNumStr = "\(lineNumber)"
            let attrStr = NSAttributedString(string: lineNumStr, attributes: attrs)
            let strSize = attrStr.size()

            let y = lineRect.origin.y + (lineRect.height - strSize.height) / 2
            let x = ruleThickness - strSize.width - 8

            attrStr.draw(at: NSPoint(x: x, y: y))

            lineNumber += 1
            charIndex = NSMaxRange(lineRange)
        }
    }
}
