import SwiftUI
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
    @Published var output = "LuaPad 0.1.0\nEmbedded Lua 5.4 runtime"
    @Published var isRunning = false
    @Published var fileName = "Untitled.lua"

    func run() {
        guard !isRunning else { return }
        isRunning = true
        output = "Running…"
        let code = source
        Task.detached(priority: .userInitiated) {
            let result = LuaRunner.execute(code)
            await MainActor.run {
                self.output = result
                self.isRunning = false
            }
        }
    }

    func stop() {
        isRunning = false
        output += "\nStop requested. The current Lua operation may finish before the app can respond."
    }

    func clear() {
        output = ""
    }

    func importScript(_ url: URL) {
        guard url.startAccessingSecurityScopedResource() else {
            output = "Unable to access the selected file."
            return
        }
        defer { url.stopAccessingSecurityScopedResource() }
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
    static func execute(_ source: String) -> String {
        let state = LuaState(libraries: .all)
        defer { state.close() }
        do {
            state.getglobal("load")
            try state.pcall(source)
            try state.pcall()
            return "Execution completed successfully.\n\nLua print output will be added in a later build."
        } catch {
            return "Lua error: \(error.localizedDescription)"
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

                TextEditor(text: $model.source)
                    .font(.system(size: 14, design: .monospaced))
                    .autocorrectionDisabled()
                    .textInputAutocapitalization(.never)
                    .padding(.horizontal, 8)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color(uiColor: .secondarySystemBackground))

                HStack(spacing: 12) {
                    Button {
                        model.run()
                    } label: {
                        Label("Run", systemImage: "play.fill")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.green)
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
                contentType: .plainText,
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
