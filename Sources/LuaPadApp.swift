import SwiftUI
import UIKit
import UniformTypeIdentifiers
import Lua

@main
struct LuaPadApp: App {
    var body: some Scene {
        WindowGroup {
            ContentView()
        }
    }
}

final class LuaOutput: @unchecked Sendable {
    private let lock = NSLock()
    private var lines: [String] = []

    func append(_ line: String) {
        let timestamp = Date.now.formatted(date: .omitted, time: .standard)
        lock.lock()
        lines.append("[\(timestamp)] \(line)")
        lock.unlock()
    }

    func text() -> String {
        lock.lock()
        defer { lock.unlock() }
        return lines.joined(separator: "\n")
    }
}

@MainActor
final class EditorModel: ObservableObject {
    @Published var source = """
print("Hello from LuaPad!")
local total = 0
for i = 1, 5 do
    total = total + i
end
print("Total:", total)
"""
    @Published var output = "LuaPad 0.3.0\nEmbedded Lua 5.4 runtime"
    @Published var isRunning = false
    @Published var fileName = "Untitled.lua"

    func run() {
        guard !isRunning else { return }
        isRunning = true
        output = "Running…"
        let code = source
        let name = fileName
        Task.detached(priority: .userInitiated) {
            let result = LuaRunner.execute(code, name: name)
            await MainActor.run {
                self.output = result
                self.isRunning = false
            }
        }
    }

    func stop() {
        guard isRunning else { return }
        output += "\nStopping is not supported yet. The current script will finish on its own."
    }

    func clear() {
        output = ""
    }

    func importScript(_ url: URL) {
        let accessed = url.startAccessingSecurityScopedResource()
        defer {
            if accessed {
                url.stopAccessingSecurityScopedResource()
            }
        }
        do {
            source = try String(contentsOf: url, encoding: .utf8)
            fileName = url.lastPathComponent
            output = "Imported \(fileName)"
        } catch {
            output = "Import error: \(error.localizedDescription)"
        }
    }
}

enum LuaRunner {
    static func execute(_ source: String, name: String) -> String {
        let state = LuaState(libraries: .safe)
        let console = LuaOutput()
        defer { state.close() }
        state.push(closure: { (lua: LuaState) -> CInt in
            let count = lua.gettop()
            if count == 0 {
                console.append("")
                return 0
            }
            let values = (1...count).map { index in
                lua.tostring(CInt(index), convert: true) ?? "nil"
            }
            console.append(values.joined(separator: "\t"))
            return 0
        })
        state.setglobal(name: "print")
        do {
            try state.load(string: source, name: name)
            try state.pcall(nargs: 0, nret: 0)
            let printed = console.text()
            let completion = "[\(Date.now.formatted(date: .omitted, time: .standard))] Execution completed successfully."
            return printed.isEmpty ? completion : printed + "\n" + completion
        } catch {
            let printed = console.text()
            let message = "[\(Date.now.formatted(date: .omitted, time: .standard))] Lua error: \(error.localizedDescription)"
            return printed.isEmpty ? message : printed + "\n" + message
        }
    }
}

struct LuaCodeEditor: UIViewRepresentable {
    @Binding var text: String

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    func makeUIView(context: Context) -> UITextView {
        let view = UITextView()
        view.delegate = context.coordinator
        view.font = .monospacedSystemFont(ofSize: 14, weight: .regular)
        view.autocorrectionType = .no
        view.autocapitalizationType = .none
        view.smartQuotesType = .no
        view.smartDashesType = .no
        view.backgroundColor = .secondarySystemBackground
        view.textContainerInset = UIEdgeInsets(top: 12, left: 10, bottom: 12, right: 10)
        view.keyboardDismissMode = .interactive
        view.alwaysBounceVertical = true
        view.text = text
        Self.highlight(view)
        return view
    }

    func updateUIView(_ view: UITextView, context: Context) {
        context.coordinator.parent = self
        guard view.text != text else { return }
        let selection = view.selectedRange
        view.text = text
        Self.highlight(view)
        view.selectedRange = NSRange(location: min(selection.location, (text as NSString).length), length: 0)
    }

    static func dismantleUIView(_ view: UITextView, coordinator: Coordinator) {
        view.delegate = nil
    }

    static func highlight(_ view: UITextView) {
        let text = view.text ?? ""
        let storage = view.textStorage
        let fullRange = NSRange(location: 0, length: (text as NSString).length)
        let font = UIFont.monospacedSystemFont(ofSize: 14, weight: .regular)
        storage.beginEditing()
        storage.setAttributes([.font: font, .foregroundColor: UIColor.label], range: fullRange)

        let rules: [(String, UIColor)] = [
            ("\"(?:\\\\.|[^\"\\\\])*\"|'(?:\\\\.|[^'\\\\])*'", .systemRed),
            ("\\b(and|break|do|else|elseif|end|false|for|function|if|in|local|nil|not|or|repeat|return|then|true|until|while)\\b", .systemPurple),
            ("\\b[0-9]+(?:\\.[0-9]+)?\\b", .systemOrange),
            ("\\b[A-Za-z_][A-Za-z0-9_]*(?=\\s*\\()", .systemBlue),
            ("--[^\\n]*", .secondaryLabel)
        ]

        for (pattern, color) in rules {
            guard let regex = try? NSRegularExpression(pattern: pattern) else { continue }
            for match in regex.matches(in: text, range: fullRange) {
                storage.addAttribute(.foregroundColor, value: color, range: match.range)
            }
        }
        storage.endEditing()
    }

    final class Coordinator: NSObject, UITextViewDelegate {
        var parent: LuaCodeEditor

        init(_ parent: LuaCodeEditor) {
            self.parent = parent
        }

        func textViewDidChange(_ textView: UITextView) {
            parent.text = textView.text
            let selection = textView.selectedRange
            LuaCodeEditor.highlight(textView)
            textView.selectedRange = selection
        }
    }
}

struct ContentView: View {
    @StateObject private var model = EditorModel()
    @State private var showImporter = false
    @State private var showExporter = false

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                HStack(spacing: 10) {
                    Image(systemName: "chevron.left.forwardslash.chevron.right")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(.cyan)
                    Text(model.fileName)
                        .font(.system(.subheadline, design: .monospaced).weight(.semibold))
                        .lineLimit(1)
                    Spacer()
                    Button {
                        showImporter = true
                    } label: {
                        Image(systemName: "folder")
                    }
                    .accessibilityLabel("Import Lua script")
                    Button {
                        showExporter = true
                    } label: {
                        Image(systemName: "square.and.arrow.down")
                    }
                    .accessibilityLabel("Export Lua script")
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)

                LuaCodeEditor(text: $model.source)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)

                HStack(spacing: 12) {
                    Button {
                        model.run()
                    } label: {
                        Label("Run", systemImage: "play.fill")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.green)
                    .keyboardShortcut("r", modifiers: [.command])
                    .disabled(model.isRunning)

                    Button {
                        model.stop()
                    } label: {
                        Label("Stop", systemImage: "stop.fill")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .disabled(!model.isRunning)
                }
                .padding(12)

                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Label("Console", systemImage: "terminal")
                            .font(.headline)
                        Spacer()
                        Button("Clear", action: model.clear)
                            .font(.subheadline)
                    }
                    ScrollView {
                        Text(model.output.isEmpty ? "Output will appear here." : model.output)
                            .font(.system(size: 12, design: .monospaced))
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .textSelection(.enabled)
                    }
                    .frame(minHeight: 90, maxHeight: 145)
                }
                .padding(14)
                .background(Color(uiColor: .tertiarySystemBackground))
            }
            .navigationTitle("LuaPad")
            .navigationBarTitleDisplayMode(.inline)
            .fileImporter(
                isPresented: $showImporter,
                allowedContentTypes: [.plainText, .sourceCode],
                allowsMultipleSelection: false
            ) { result in
                if case .success(let urls) = result, let url = urls.first {
                    model.importScript(url)
                } else if case .failure(let error) = result {
                    model.output = "Import error: \(error.localizedDescription)"
                }
            }
            .fileExporter(
                isPresented: $showExporter,
                document: LuaDocument(text: model.source),
                contentType: .sourceCode,
                defaultFilename: model.fileName
            ) { result in
                if case .success = result {
                    model.output = "Script exported."
                } else if case .failure(let error) = result {
                    model.output = "Export error: \(error.localizedDescription)"
                }
            }
        }
    }
}

struct LuaDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.plainText, .sourceCode] }
    var text: String

    init(text: String) {
        self.text = text
    }

    init(configuration: ReadConfiguration) throws {
        text = String(decoding: configuration.file.regularFileContents ?? Data(), as: UTF8.self)
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: Data(text.utf8))
    }
}
