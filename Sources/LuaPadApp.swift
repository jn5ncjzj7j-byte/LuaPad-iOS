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

struct LuaScript: Identifiable, Equatable, Codable {
    let id: UUID
    var name: String
    var source: String

    init(id: UUID = UUID(), name: String = "Untitled.lua", source: String = LuaScript.starter) {
        self.id = id
        self.name = name
        self.source = source
    }

    static let starter = """
print("Hello from LuaPad!")
local total = 0
for i = 1, 5 do
    total = total + i
end
print("Total:", total)
"""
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

final class LuaExecutionControl: @unchecked Sendable {
    private let lock = NSLock()
    private var cancelled = false

    func cancel() {
        lock.lock()
        cancelled = true
        lock.unlock()
    }

    var isCancelled: Bool {
        lock.lock()
        defer { lock.unlock() }
        return cancelled
    }
}

struct LuaExecutionStopped: Error {}

@MainActor
final class EditorModel: ObservableObject {
    @Published var scripts = [LuaScript()] {
        didSet { persistScripts() }
    }
    @Published var selectedScriptID: UUID {
        didSet { UserDefaults.standard.set(selectedScriptID.uuidString, forKey: "LuaPad.selectedScriptID") }
    }
    @Published var output = "LuaPad 0.4.0\nEmbedded Lua 5.4 runtime"
    @Published var isRunning = false
    @Published var history: [String] = []
    @Published var requestedLine: Int?
    @Published var completionPrefix = ""
    @Published var completionChoice: String?
    private var executionControl: LuaExecutionControl?

    init() {
        let loadedScripts: [LuaScript]
        if let data = UserDefaults.standard.data(forKey: "LuaPad.scripts"),
           let saved = try? JSONDecoder().decode([LuaScript].self, from: data),
           !saved.isEmpty {
            loadedScripts = saved
        } else {
            loadedScripts = [LuaScript()]
        }
        let savedID = UserDefaults.standard.string(forKey: "LuaPad.selectedScriptID").flatMap(UUID.init(uuidString:))
        let activeID = loadedScripts.first(where: { $0.id == savedID })?.id ?? loadedScripts[0].id
        scripts = loadedScripts
        selectedScriptID = activeID
    }

    private func persistScripts() {
        guard let data = try? JSONEncoder().encode(scripts) else { return }
        UserDefaults.standard.set(data, forKey: "LuaPad.scripts")
    }

    var currentScript: LuaScript {
        scripts.first(where: { $0.id == selectedScriptID }) ?? scripts[0]
    }

    var source: String {
        currentScript.source
    }

    var fileName: String {
        currentScript.name
    }

    var isLuauScript: Bool {
        currentScript.name.lowercased().hasSuffix(".luau")
    }

    func updateSource(_ value: String) {
        guard let index = scripts.firstIndex(where: { $0.id == selectedScriptID }) else { return }
        scripts[index].source = value
    }

    func newScript() {
        let script = LuaScript(name: "Untitled\(scripts.count + 1).lua")
        scripts.append(script)
        selectedScriptID = script.id
        output = "Created \(script.name)"
    }

    func select(_ script: LuaScript) {
        selectedScriptID = script.id
    }

    func closeCurrentScript() {
        guard scripts.count > 1, let index = scripts.firstIndex(where: { $0.id == selectedScriptID }) else { return }
        scripts.remove(at: index)
        selectedScriptID = scripts[min(index, scripts.count - 1)].id
        output = "Closed script tab."
    }

    func renameCurrent(_ value: String) {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let index = scripts.firstIndex(where: { $0.id == selectedScriptID }) else { return }
        let fileExtension = currentScript.name.lowercased().hasSuffix(".luau") ? ".luau" : ".lua"
        let withoutExtension = trimmed.replacingOccurrences(of: ".lua", with: "", options: [.caseInsensitive, .anchored]).replacingOccurrences(of: ".luau", with: "", options: [.caseInsensitive, .anchored])
        scripts[index].name = withoutExtension + fileExtension
        output = "Renamed script to \(scripts[index].name)"
    }

    func duplicateCurrent() {
        let original = currentScript
        let isLuau = original.name.lowercased().hasSuffix(".luau")
        let suffix = isLuau ? ".luau" : ".lua"
        let base = original.name.lowercased().hasSuffix(suffix) ? String(original.name.dropLast(suffix.count)) : original.name
        let copy = LuaScript(name: base + " Copy" + suffix, source: original.source)
        scripts.append(copy)
        selectedScriptID = copy.id
        output = "Duplicated \(original.name)"
    }

    func replaceAll(_ find: String, with replacement: String) {
        guard !find.isEmpty, let index = scripts.firstIndex(where: { $0.id == selectedScriptID }) else { return }
        let before = scripts[index].source
        let count = before.components(separatedBy: find).count - 1
        scripts[index].source = before.replacingOccurrences(of: find, with: replacement)
        output = "Replaced \(count) occurrence(s)."
    }

    func goToLine(_ line: Int) {
        requestedLine = max(1, line)
    }

    func importScript(_ url: URL) {
        let accessed = url.startAccessingSecurityScopedResource()
        defer {
            if accessed {
                url.stopAccessingSecurityScopedResource()
            }
        }
        do {
            let content = try String(contentsOf: url, encoding: .utf8)
            if url.pathExtension.lowercased() == "json",
               let imported = try? JSONDecoder().decode([LuaScript].self, from: Data(content.utf8)),
               !imported.isEmpty {
                scripts.append(contentsOf: imported)
                selectedScriptID = imported[0].id
                output = "Imported \(imported.count) project script(s)."
            } else {
                let script = LuaScript(name: url.lastPathComponent, source: content)
                scripts.append(script)
                selectedScriptID = script.id
                output = "Imported \(script.name)"
            }
        } catch {
            output = "Import error: \(error.localizedDescription)"
        }
    }

    var projectJSON: String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        guard let data = try? encoder.encode(scripts) else { return "[]" }
        return String(decoding: data, as: UTF8.self)
    }

    func run() {
        guard !isRunning, !isLuauScript else {
            if isLuauScript {
                output = "Roblox Luau scripts cannot run in the embedded Lua 5.4 runtime. Export this .luau file and test it in Roblox Studio."
            }
            return
        }
        let control = LuaExecutionControl()
        executionControl = control
        isRunning = true
        output = "Running \(fileName)…"
        let code = source
        let name = fileName
        Task.detached(priority: .userInitiated) {
            let result = LuaRunner.execute(code, name: name, control: control)
            await MainActor.run {
                self.output = result
                self.history.insert("[\(Date.now.formatted(date: .numeric, time: .standard))] \(name)\n\(result)", at: 0)
                self.history = Array(self.history.prefix(50))
                self.isRunning = false
                self.executionControl = nil
            }
        }
    }

    func stop() {
        guard isRunning, let executionControl else { return }
        executionControl.cancel()
        output += "\nStop requested. Waiting for the next Lua interrupt check…"
    }

    func clear() {
        output = ""
    }
}

enum LuaRunner {
    static func execute(_ source: String, name: String, control: LuaExecutionControl) -> String {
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
        state.setHook(mask: [.count], count: 1000) { _, _, _ in
            if control.isCancelled {
                throw LuaExecutionStopped()
            }
        }
        do {
            try state.load(string: source, name: name)
            try state.pcall(nargs: 0, nret: 0)
            let printed = console.text()
            let completion = "[\(Date.now.formatted(date: .omitted, time: .standard))] Execution completed successfully."
            return printed.isEmpty ? completion : printed + "\n" + completion
        } catch {
            let printed = console.text()
            let timestamp = Date.now.formatted(date: .omitted, time: .standard)
            if control.isCancelled {
                let message = "[\(timestamp)] Execution stopped."
                return printed.isEmpty ? message : printed + "\n" + message
            }
            let description = error.localizedDescription
            let pattern = ":(\\d+):"
            let line = try? NSRegularExpression(pattern: pattern).firstMatch(in: description, range: NSRange(location: 0, length: (description as NSString).length)).flatMap {
                Range($0.range(at: 1), in: description).flatMap { Int(description[$0]) }
            }
            let detail = line.map { "Lua error at line \($0): \(description)" } ?? "Lua error: \(description)"
            let message = "[\(timestamp)] \(detail)"
            return printed.isEmpty ? message : printed + "\n" + message
        }
    }
}

struct LuaCodeEditor: UIViewRepresentable {
    @Binding var text: String
    @Binding var requestedLine: Int?
    @Binding var completionPrefix: String
    @Binding var completionChoice: String?

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    func makeUIView(context: Context) -> LuaEditorContainer {
        let view = LuaEditorContainer()
        view.textView.delegate = context.coordinator
        view.textView.font = .monospacedSystemFont(ofSize: 14, weight: .regular)
        view.textView.autocorrectionType = .no
        view.textView.autocapitalizationType = .none
        view.textView.smartQuotesType = .no
        view.textView.smartDashesType = .no
        view.textView.backgroundColor = .secondarySystemBackground
        view.textView.textContainerInset = UIEdgeInsets(top: 12, left: 10, bottom: 12, right: 10)
        view.textView.keyboardDismissMode = .interactive
        view.textView.alwaysBounceVertical = true
        view.textView.text = text
        view.updateLineNumbers()
        Self.highlight(view.textView)
        return view
    }

    func updateUIView(_ view: LuaEditorContainer, context: Context) {
        context.coordinator.parent = self
        if let line = requestedLine {
            let lines = (text as NSString).components(separatedBy: "\n")
            let target = min(max(1, line), lines.count)
            let location = lines.prefix(target - 1).reduce(0) { $0 + ($1 as NSString).length + 1 }
            view.textView.selectedRange = NSRange(location: min(location, (text as NSString).length), length: 0)
            view.textView.scrollRangeToVisible(view.textView.selectedRange)
            DispatchQueue.main.async { requestedLine = nil }
        }
        if let choice = completionChoice, !choice.isEmpty {
            let selection = view.textView.selectedRange
            let nsText = view.textView.text as NSString
            var start = selection.location
            while start > 0 {
                let scalar = nsText.substring(with: NSRange(location: start - 1, length: 1))
                if scalar.rangeOfCharacter(from: CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "_"))) == nil { break }
                start -= 1
            }
            let range = NSRange(location: start, length: selection.location - start)
            view.textView.textStorage.replaceCharacters(in: range, with: choice)
            view.textView.selectedRange = NSRange(location: start + (choice as NSString).length, length: 0)
            text = view.textView.text
            completionPrefix = ""
            DispatchQueue.main.async { completionChoice = nil }
            Self.highlight(view.textView, caret: view.textView.selectedRange.location)
            view.updateLineNumbers()
        }
        guard view.textView.text != text else {
            view.updateLineNumbers()
            return
        }
        let selection = view.textView.selectedRange
        view.textView.text = text
        Self.highlight(view.textView)
        view.textView.selectedRange = NSRange(location: min(selection.location, (text as NSString).length), length: 0)
        view.updateLineNumbers()
    }

    static func dismantleUIView(_ view: LuaEditorContainer, coordinator: Coordinator) {
        view.textView.delegate = nil
    }

    static func highlight(_ view: UITextView, caret: Int? = nil) {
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
        if let caret, !text.isEmpty {
            let pairs: [Character: Character] = ["(": ")", "[": "]", "{": "}"]
            let reverse: [Character: Character] = [")": "(", "]": "[", "}": "{"]
            let chars = Array(text)
            let position = min(max(0, caret), chars.count)
            let candidate = position > 0 ? position - 1 : position
            if candidate < chars.count {
                let current = chars[candidate]
                if let closing = pairs[current] {
                    var depth = 0
                    for index in candidate..<chars.count {
                        if chars[index] == current { depth += 1 }
                        if chars[index] == closing {
                            depth -= 1
                            if depth == 0 {
                                let openingLocation = (String(chars.prefix(candidate)) as NSString).length
                                let closingLocation = (String(chars.prefix(index)) as NSString).length
                                let tint = UIColor.systemYellow.withAlphaComponent(0.25)
                                storage.addAttribute(.backgroundColor, value: tint, range: NSRange(location: openingLocation, length: 1))
                                storage.addAttribute(.backgroundColor, value: tint, range: NSRange(location: closingLocation, length: 1))
                                break
                            }
                        }
                    }
                } else if let opening = reverse[current] {
                    var depth = 0
                    if candidate >= 0 {
                        for index in stride(from: candidate, through: 0, by: -1) {
                            if chars[index] == current { depth += 1 }
                            if chars[index] == opening {
                                depth -= 1
                                if depth == 0 {
                                    let openingLocation = (String(chars.prefix(index)) as NSString).length
                                    let closingLocation = (String(chars.prefix(candidate)) as NSString).length
                                    let tint = UIColor.systemYellow.withAlphaComponent(0.25)
                                    storage.addAttribute(.backgroundColor, value: tint, range: NSRange(location: openingLocation, length: 1))
                                    storage.addAttribute(.backgroundColor, value: tint, range: NSRange(location: closingLocation, length: 1))
                                    break
                                }
                            }
                        }
                    }
                }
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
            LuaCodeEditor.highlight(textView, caret: selection.location)
            textView.selectedRange = selection
            updateCompletionPrefix(textView)
            (textView.superview as? LuaEditorContainer)?.updateLineNumbers()
        }

        func textViewDidChangeSelection(_ textView: UITextView) {
            LuaCodeEditor.highlight(textView, caret: textView.selectedRange.location)
            updateCompletionPrefix(textView)
        }

        func updateCompletionPrefix(_ textView: UITextView) {
            let nsText = textView.text as NSString
            var start = textView.selectedRange.location
            while start > 0 {
                let character = nsText.substring(with: NSRange(location: start - 1, length: 1))
                if character.rangeOfCharacter(from: CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "_"))) == nil { break }
                start -= 1
            }
            parent.completionPrefix = nsText.substring(with: NSRange(location: start, length: textView.selectedRange.location - start))
        }

        func textView(_ textView: UITextView, shouldChangeTextIn range: NSRange, replacementText text: String) -> Bool {
            if text == "\t" {
                textView.insertText("    ")
                return false
            }
            return true
        }

        func scrollViewDidScroll(_ scrollView: UIScrollView) {
            (scrollView.superview as? LuaEditorContainer)?.updateLineNumbers()
        }
    }
}

final class LuaEditorContainer: UIView {
    let textView = UITextView()
    private let gutter = UIView()
    private let lineNumbers = UILabel()

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .secondarySystemBackground
        gutter.backgroundColor = .tertiarySystemBackground
        gutter.clipsToBounds = true
        lineNumbers.font = .monospacedSystemFont(ofSize: 14, weight: .regular)
        lineNumbers.textColor = .secondaryLabel
        lineNumbers.textAlignment = .right
        lineNumbers.numberOfLines = 0
        gutter.addSubview(lineNumbers)
        addSubview(gutter)
        addSubview(textView)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        gutter.frame = CGRect(x: 0, y: 0, width: 42, height: bounds.height)
        textView.frame = CGRect(x: 42, y: 0, width: bounds.width - 42, height: bounds.height)
        updateLineNumbers()
    }

    func updateLineNumbers() {
        let source = textView.text ?? ""
        let layout = textView.layoutManager
        let container = textView.textContainer
        layout.ensureLayout(for: container)
        let glyphRange = layout.glyphRange(for: container)
        var visualNumbers: [String] = []
        var previousLine = 0
        if glyphRange.length > 0 {
            layout.enumerateLineFragments(forGlyphRange: glyphRange) { _, _, _, fragmentRange, _ in
                let characterRange = layout.characterRange(forGlyphRange: fragmentRange, actualGlyphRange: nil)
                let lineNumber = (source as NSString).substring(to: min(characterRange.location, (source as NSString).length)).components(separatedBy: "\n").count
                visualNumbers.append(lineNumber == previousLine ? "" : String(lineNumber))
                previousLine = lineNumber
            }
        }
        if visualNumbers.isEmpty {
            visualNumbers = ["1"]
        }
        let lineHeight = textView.font?.lineHeight ?? 17
        lineNumbers.font = textView.font
        lineNumbers.text = visualNumbers.joined(separator: "\n")
        lineNumbers.frame = CGRect(
            x: 4,
            y: 12 - textView.contentOffset.y,
            width: 30,
            height: max(bounds.height, CGFloat(visualNumbers.count) * lineHeight + 24)
        )
    }
}

struct ContentView: View {
    @StateObject private var model = EditorModel()
    @State private var showImporter = false
    @State private var showExporter = false
    @State private var showProjectExporter = false
    @State private var showRename = false
    @State private var showFindReplace = false
    @State private var showGoToLine = false
    @State private var showHistory = false
    @State private var renameText = ""
    @State private var findText = ""
    @State private var replaceText = ""
    @State private var lineText = ""

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                tabBar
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
                    .accessibilityLabel("Export current Lua script")
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 10)

                LuaCodeEditor(
                    text: Binding(get: { model.source }, set: { model.updateSource($0) }),
                    requestedLine: $model.requestedLine,
                    completionPrefix: $model.completionPrefix,
                    completionChoice: $model.completionChoice
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                if !model.completionPrefix.isEmpty {
                    let suggestions = completionSuggestions
                    if !suggestions.isEmpty {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                ForEach(suggestions, id: \.self) { suggestion in
                                    Button(suggestion) { model.completionChoice = suggestion }
                                        .font(.system(.caption, design: .monospaced))
                                        .buttonStyle(.bordered)
                                }
                            }
                            .padding(.horizontal, 10)
                        }
                        .padding(.vertical, 5)
                    }
                }

                HStack(spacing: 12) {
                    Button {
                        if model.isLuauScript {
                            showExporter = true
                        } else {
                            model.run()
                        }
                    } label: {
                        Label(model.isLuauScript ? "Export for Studio" : (model.isRunning ? "Running" : "Run"), systemImage: model.isLuauScript ? "square.and.arrow.up" : (model.isRunning ? "hourglass" : "play.fill"))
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

                if model.isLuauScript {
                    Text("Roblox Luau editor mode · Export this .luau file and open it in Roblox Studio to run it in your experience.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 14)
                }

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
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Menu {
                        Button("Rename Script") {
                            renameText = model.fileName
                            showRename = true
                        }
                        Button("Duplicate Script", action: model.duplicateCurrent)
                        Button("Find and Replace") { showFindReplace = true }
                        Button("Go to Line") { showGoToLine = true }
                        Button("Execution History") { showHistory = true }
                        Button("Export All Scripts") { showProjectExporter = true }
                    } label: {
                        Image(systemName: "ellipsis.circle")
                    }
                }
                ToolbarItemGroup(placement: .keyboard) {
                    Button("Done") {
                        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
                    }
                }
            }
            .fileImporter(
                isPresented: $showImporter,
                allowedContentTypes: [.plainText, .sourceCode, .json],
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
                    model.output = "Exported \(model.fileName)"
                } else if case .failure(let error) = result {
                    model.output = "Export error: \(error.localizedDescription)"
                }
            }
            .fileExporter(
                isPresented: $showProjectExporter,
                document: LuaDocument(text: model.projectJSON),
                contentType: .json,
                defaultFilename: "LuaPad-Project.json"
            ) { result in
                if case .success = result {
                    model.output = "Exported \(model.scripts.count) scripts."
                } else if case .failure(let error) = result {
                    model.output = "Project export error: \(error.localizedDescription)"
                }
            }
            .alert("Rename Script", isPresented: $showRename) {
                TextField("Script name", text: $renameText)
                Button("Cancel", role: .cancel) {}
                Button("Rename") { model.renameCurrent(renameText) }
            }
            .sheet(isPresented: $showFindReplace) {
                NavigationStack {
                    Form {
                        TextField("Find", text: $findText)
                        TextField("Replace with", text: $replaceText)
                        Button("Replace All") {
                            model.replaceAll(findText, with: replaceText)
                            showFindReplace = false
                        }
                        .disabled(findText.isEmpty)
                    }
                    .navigationTitle("Find and Replace")
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button("Close") { showFindReplace = false }
                        }
                    }
                }
            }
            .sheet(isPresented: $showGoToLine) {
                NavigationStack {
                    Form {
                        TextField("Line number", text: $lineText)
                            .keyboardType(.numberPad)
                        Button("Go") {
                            model.goToLine(Int(lineText) ?? 1)
                            showGoToLine = false
                        }
                    }
                    .navigationTitle("Go to Line")
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button("Close") { showGoToLine = false }
                        }
                    }
                }
                .presentationDetents([.medium])
            }
            .sheet(isPresented: $showHistory) {
                NavigationStack {
                    List {
                        if model.history.isEmpty {
                            Text("No executions yet.")
                                .foregroundStyle(.secondary)
                        } else {
                            ForEach(Array(model.history.enumerated()), id: \.offset) { _, item in
                                Text(item)
                                    .font(.system(size: 12, design: .monospaced))
                                    .textSelection(.enabled)
                            }
                        }
                    }
                    .navigationTitle("Execution History")
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button("Close") { showHistory = false }
                        }
                    }
                }
            }
            .background {
                Group {
                    Button("New Script") { model.newScript() }
                        .keyboardShortcut("n", modifiers: [.command])
                    Button("New Script (Windows)") { model.newScript() }
                        .keyboardShortcut("n", modifiers: [.control])
                    Button("Run (Windows)") { model.run() }
                        .keyboardShortcut("r", modifiers: [.control])
                    Button("Save (Windows)") { showExporter = true }
                        .keyboardShortcut("s", modifiers: [.control])
                    Button("Close Tab") { model.closeCurrentScript() }
                        .keyboardShortcut("w", modifiers: [.command, .option])
                    Button("Close Tab (Windows)") { model.closeCurrentScript() }
                        .keyboardShortcut("w", modifiers: [.control])
                }
                .hidden()
            }
        }
    }

    private var completionSuggestions: [String] {
        let luaWords = ["and", "break", "do", "else", "elseif", "end", "false", "for", "function", "if", "in", "local", "nil", "not", "or", "repeat", "return", "then", "true", "until", "while", "assert", "collectgarbage", "dofile", "error", "getmetatable", "ipairs", "load", "next", "pairs", "pcall", "print", "rawequal", "rawget", "rawlen", "rawset", "require", "select", "setmetatable", "tonumber", "tostring", "type", "warn", "xpcall", "math", "string", "table", "utf8", "coroutine"]
        let luauWords = ["continue", "export", "typeof", "game", "workspace", "script", "plugin", "Instance", "Vector2", "Vector3", "CFrame", "Color3", "UDim", "UDim2", "Enum", "task", "Players", "RunService", "ReplicatedStorage", "ServerStorage", "StarterGui", "StarterPlayer", "TweenService", "UserInputService", "ContextActionService", "CollectionService", "HttpService", "DataStoreService", "MarketplaceService", "Lighting", "SoundService", "Humanoid", "HumanoidRootPart", "PlayerGui", "GetService", "Connect", "WaitForChild", "FindFirstChild", "FindFirstChildOfClass", "Clone", "Destroy"]
        let words = model.isLuauScript ? luaWords + luauWords : luaWords
        let source = model.source
        let expression = try? NSRegularExpression(pattern: "\\b[A-Za-z_][A-Za-z0-9_]*\\b")
        let matches = expression?.matches(in: source, range: NSRange(location: 0, length: (source as NSString).length)) ?? []
        let scriptNames = matches.compactMap { Range($0.range, in: source).map { String(source[$0]) } }
        let prefix = model.completionPrefix.lowercased()
        let candidates = Array(Set(words + scriptNames)).sorted()
        return candidates.filter { $0.lowercased().hasPrefix(prefix) && $0 != model.completionPrefix }.prefix(7).map { $0 }
    }

    private var tabBar: some View {
        HStack(spacing: 8) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(model.scripts) { script in
                        HStack(spacing: 6) {
                            Button {
                                model.select(script)
                            } label: {
                                Text(script.name)
                                    .font(.system(size: 12, weight: script.id == model.selectedScriptID ? .semibold : .regular, design: .monospaced))
                                    .lineLimit(1)
                                    .padding(.leading, 10)
                                    .padding(.vertical, 8)
                            }
                            .buttonStyle(.plain)
                            if script.id == model.selectedScriptID {
                                Button {
                                    model.closeCurrentScript()
                                } label: {
                                    Image(systemName: "xmark")
                                        .font(.system(size: 9, weight: .bold))
                                        .frame(width: 22, height: 28)
                                }
                                .buttonStyle(.plain)
                                .disabled(model.scripts.count == 1)
                                .accessibilityLabel("Close \(script.name)")
                                .padding(.trailing, 3)
                            }
                        }
                        .background(script.id == model.selectedScriptID ? Color.accentColor.opacity(0.18) : Color(uiColor: .tertiarySystemBackground))
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                    }
                }
            }
            Button(action: model.newScript) {
                Image(systemName: "plus")
                    .font(.system(size: 14, weight: .semibold))
                    .frame(width: 32, height: 32)
            }
            .buttonStyle(.bordered)
            .accessibilityLabel("New Lua script")
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(Color(uiColor: .secondarySystemBackground))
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
