import SwiftUI
import UniformTypeIdentifiers

@main
struct BedrockToolkitApp: App {
    var body: some Scene {
        WindowGroup {
            ContentView()
        }
    }
}

struct ClientProfile: Identifiable, Codable, Equatable {
    var id = UUID()
    var name: String
    var targetFPS = 60
    var renderDistance = 12
    var showCoordinates = true
    var showFPS = true
}

struct PackFile: Identifiable, Equatable {
    var name: String
    var url: URL
    var id: String { url.absoluteString }
    var fileSize: String {
        let bytes = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
        return ByteCountFormatter.string(fromByteCount: Int64(bytes), countStyle: .file)
    }
    var modifiedDate: Date {
        (try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
    }
}

struct ProfileBackupDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.json] }
    var data: Data
    init(data: Data) { self.data = data }
    init(configuration: ReadConfiguration) throws { data = configuration.file.regularFileContents ?? Data() }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper { FileWrapper(regularFileWithContents: data) }
}

@MainActor
final class ToolkitModel: ObservableObject {
    @Published var profiles: [ClientProfile] {
        didSet { saveProfiles() }
    }
    @Published var selectedProfileID: UUID {
        didSet { UserDefaults.standard.set(selectedProfileID.uuidString, forKey: "BedrockToolkit.selectedProfile") }
    }
    @Published var packFiles: [PackFile] = []

    private let folder: URL

    init() {
        let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        folder = documents.appendingPathComponent("ImportedPacks", isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let saved = UserDefaults.standard.data(forKey: "BedrockToolkit.profiles")
        let decoded = saved.flatMap { try? JSONDecoder().decode([ClientProfile].self, from: $0) }
        let loaded = decoded?.isEmpty == false ? decoded! : [ClientProfile(name: "Default")]
        profiles = loaded
        let savedID = UserDefaults.standard.string(forKey: "BedrockToolkit.selectedProfile").flatMap(UUID.init(uuidString:))
        selectedProfileID = loaded.first(where: { $0.id == savedID })?.id ?? loaded[0].id
        refreshPacks()
    }

    var selectedProfile: ClientProfile {
        profiles.first(where: { $0.id == selectedProfileID }) ?? profiles[0]
    }

    private func saveProfiles() {
        guard let data = try? JSONEncoder().encode(profiles) else { return }
        UserDefaults.standard.set(data, forKey: "BedrockToolkit.profiles")
    }

    func addProfile() {
        let profile = ClientProfile(name: "Profile \(profiles.count + 1)")
        profiles.append(profile)
        selectedProfileID = profile.id
    }

    func exportProfiles() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(profiles)
    }

    func importProfiles(from data: Data) throws {
        let imported = try JSONDecoder().decode([ClientProfile].self, from: data)
        guard !imported.isEmpty, imported.count <= 100 else { throw ToolkitError.invalidProfileBackup }
        var normalized: [ClientProfile] = []
        var usedIDs = Set<UUID>()
        for var profile in imported {
            let name = profile.name.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !name.isEmpty, name.count <= 60 else { throw ToolkitError.invalidProfileBackup }
            if !usedIDs.insert(profile.id).inserted {
                profile.id = UUID()
                usedIDs.insert(profile.id)
            }
            profile.name = name
            profile.targetFPS = [0, 30, 60, 90, 120].contains(profile.targetFPS) ? profile.targetFPS : 60
            profile.renderDistance = min(max(profile.renderDistance, 4), 32)
            normalized.append(profile)
        }
        profiles = normalized
        selectedProfileID = normalized[0].id
    }

    func updateSelected(_ update: (inout ClientProfile) -> Void) {
        guard let index = profiles.firstIndex(where: { $0.id == selectedProfileID }) else { return }
        update(&profiles[index])
    }

    func updateProfile(_ profile: ClientProfile) {
        guard let index = profiles.firstIndex(where: { $0.id == profile.id }) else { return }
        profiles[index] = profile
        if selectedProfileID == profile.id {
            UserDefaults.standard.set(profile.id.uuidString, forKey: "BedrockToolkit.selectedProfile")
        }
    }

    func duplicateProfile(_ profile: ClientProfile) {
        var copy = profile
        copy.id = UUID()
        copy.name = "\(profile.name) Copy"
        profiles.append(copy)
        selectedProfileID = copy.id
    }

    func deleteProfile(_ profile: ClientProfile) {
        guard profiles.count > 1, let index = profiles.firstIndex(where: { $0.id == profile.id }) else { return }
        profiles.remove(at: index)
        if selectedProfileID == profile.id {
            selectedProfileID = profiles[min(index, profiles.count - 1)].id
        }
    }

    func refreshPacks() {
        let urls = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        packFiles = urls.filter { ["mcpack", "mcaddon", "zip"].contains($0.pathExtension.lowercased()) }
            .sorted { $0.lastPathComponent.localizedCaseInsensitiveCompare($1.lastPathComponent) == .orderedAscending }
            .map { PackFile(name: $0.lastPathComponent, url: $0) }
    }

    func importPack(_ source: URL) throws {
        let accessed = source.startAccessingSecurityScopedResource()
        defer {
            if accessed { source.stopAccessingSecurityScopedResource() }
        }
        let ext = source.pathExtension.lowercased()
        guard ["mcpack", "mcaddon", "zip"].contains(ext) else {
            throw ToolkitError.unsupportedFile
        }
        let baseName = source.deletingPathExtension().lastPathComponent
        var destination = folder.appendingPathComponent(source.lastPathComponent)
        var suffix = 2
        while FileManager.default.fileExists(atPath: destination.path) {
            destination = folder.appendingPathComponent("\(baseName)-\(suffix).\(ext)")
            suffix += 1
        }
        try FileManager.default.copyItem(at: source, to: destination)
        refreshPacks()
    }

    func deletePack(_ pack: PackFile) {
        try? FileManager.default.removeItem(at: pack.url)
        refreshPacks()
    }
}

enum ToolkitError: LocalizedError {
    case unsupportedFile
    case invalidProfileBackup
    var errorDescription: String? {
        switch self {
        case .unsupportedFile: "Choose a .mcpack, .mcaddon, or .zip file."
        case .invalidProfileBackup: "This profile backup is empty, too large, or contains invalid profile data."
        }
    }
}

struct PackDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.data] }
    var data: Data

    init(data: Data) {
        self.data = data
    }

    init(configuration: ReadConfiguration) throws {
        data = configuration.file.regularFileContents ?? Data()
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}


struct ProfileEditor: View {
    @Environment(\.dismiss) private var dismiss
    @State var profile: ClientProfile
    var onSave: (ClientProfile) -> Void

    var body: some View {
        NavigationStack {
            Form {
                Section("Profile") {
                    TextField("Name", text: $profile.name)
                }
                Section("Performance preferences") {
                    Picker("Target FPS", selection: $profile.targetFPS) {
                        Text("Unlimited").tag(0)
                        Text("30 FPS").tag(30)
                        Text("60 FPS").tag(60)
                        Text("90 FPS").tag(90)
                        Text("120 FPS").tag(120)
                    }
                    Stepper("Render distance: \(profile.renderDistance)", value: $profile.renderDistance, in: 4...32)
                }
                Section("HUD preferences") {
                    Toggle("Show FPS", isOn: $profile.showFPS)
                    Toggle("Show coordinates", isOn: $profile.showCoordinates)
                }
            }
            .navigationTitle("Edit Profile")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        let clean = profile.name.trimmingCharacters(in: .whitespacesAndNewlines)
                        guard !clean.isEmpty else { return }
                        profile.name = clean
                        onSave(profile)
                        dismiss()
                    }
                    .disabled(profile.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
    }
}

struct ContentView: View {
    @StateObject private var model = ToolkitModel()
    @AppStorage("BedrockToolkit.targetFPS") private var targetFPS = 60
    @AppStorage("BedrockToolkit.showFPS") private var showFPS = true
    @AppStorage("BedrockToolkit.showCoordinates") private var showCoordinates = true
    @AppStorage("BedrockToolkit.compactHUD") private var compactHUD = false
    @AppStorage("BedrockToolkit.renderDistance") private var renderDistance = 12
    @State private var showPackImporter = false
    @State private var showPackExporter = false
    @State private var showProfileImporter = false
    @State private var showProfileExporter = false
    @State private var profileBackupDocument = ProfileBackupDocument(data: Data())
    @State private var packSearch = ""
    @State private var showNewProfile = false
    @State private var profileName = ""
    @State private var profileBeingEdited: ClientProfile?
    @State private var exportDocument = PackDocument(data: Data())
    @State private var exportName = "ResourcePack.mcpack"
    @State private var alertMessage = ""
    @State private var showAlert = false

    private let fpsOptions = [30, 60, 90, 120, 0]

    var body: some View {
        TabView {
            overview
                .tabItem { Label("Overview", systemImage: "square.grid.2x2") }
            profiles
                .tabItem { Label("Profiles", systemImage: "slider.horizontal.3") }
            packs
                .tabItem { Label("Packs", systemImage: "shippingbox") }
            settings
                .tabItem { Label("Settings", systemImage: "gearshape") }
        }
        .tint(.green)
        .fileImporter(
            isPresented: $showPackImporter,
            allowedContentTypes: [.item],
            allowsMultipleSelection: true
        ) { result in
            switch result {
            case .success(let urls):
                for url in urls {
                    do {
                        try model.importPack(url)
                    } catch {
                        alertMessage = error.localizedDescription
                        showAlert = true
                    }
                }
            case .failure(let error):
                alertMessage = error.localizedDescription
                showAlert = true
            }
        }
        .fileImporter(isPresented: $showProfileImporter, allowedContentTypes: [.json], allowsMultipleSelection: false) { result in
            do {
                let urls = try result.get()
                guard let url = urls.first else { throw ToolkitError.invalidProfileBackup }
                let accessed = url.startAccessingSecurityScopedResource()
                defer { if accessed { url.stopAccessingSecurityScopedResource() } }
                try model.importProfiles(from: Data(contentsOf: url))
                let selected = model.selectedProfile
                targetFPS = selected.targetFPS
                renderDistance = selected.renderDistance
                showFPS = selected.showFPS
                showCoordinates = selected.showCoordinates
                alertMessage = "Imported \(model.profiles.count) profiles."
                showAlert = true
            } catch {
                alertMessage = error.localizedDescription
                showAlert = true
            }
        }
        .fileExporter(isPresented: $showProfileExporter, document: profileBackupDocument, contentType: .json, defaultFilename: "BedrockToolkit-Profiles.json") { result in
            if case .failure(let error) = result {
                alertMessage = error.localizedDescription
                showAlert = true
            }
        }
        .fileExporter(
            isPresented: $showPackExporter,
            document: exportDocument,
            contentType: .data,
            defaultFilename: exportName
        ) { result in
            if case .failure(let error) = result {
                alertMessage = error.localizedDescription
                showAlert = true
            }
        }
        .alert("Bedrock Toolkit", isPresented: $showAlert) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(alertMessage)
        }
        .sheet(item: $profileBeingEdited) { profile in
            ProfileEditor(profile: profile) { updated in
                model.updateProfile(updated)
                if updated.id == model.selectedProfileID {
                    targetFPS = updated.targetFPS
                    renderDistance = updated.renderDistance
                    showFPS = updated.showFPS
                    showCoordinates = updated.showCoordinates
                }
            }
        }
        .sheet(isPresented: $showNewProfile) {
            NavigationStack {
                Form {
                    TextField("Profile name", text: $profileName)
                    Button("Create Profile") {
                        let clean = profileName.trimmingCharacters(in: .whitespacesAndNewlines)
                        guard !clean.isEmpty else { return }
                        let profile = ClientProfile(name: clean, targetFPS: targetFPS, renderDistance: renderDistance, showCoordinates: showCoordinates, showFPS: showFPS)
                        model.profiles.append(profile)
                        model.selectedProfileID = profile.id
                        showNewProfile = false
                    }
                    .disabled(profileName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
                .navigationTitle("New Profile")
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Cancel") { showNewProfile = false }
                    }
                }
            }
            .presentationDetents([.medium])
        }
    }

    private var overview: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("BEDROCK TOOLKIT")
                            .font(.caption.weight(.bold))
                            .tracking(2)
                            .foregroundStyle(.green)
                        Text("Your Minecraft companion")
                            .font(.largeTitle.bold())
                        Text("Free tools and profiles for Minecraft Bedrock on iOS.")
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, 8)

                    HStack(spacing: 12) {
                        metricCard(title: "Display limit", value: "\(UIScreen.main.maximumFramesPerSecond) Hz", detail: "iOS-reported maximum")
                        metricCard(title: "Thermal state", value: thermalState, detail: "Current device status")
                    }

                    VStack(alignment: .leading, spacing: 10) {
                        Label("FPS unlock status", systemImage: "speedometer")
                            .font(.headline)
                        Text("Not available through public iOS APIs")
                            .font(.title3.weight(.semibold))
                        Text("This app cannot change the official Minecraft app's frame-rate limit. The display figure above is a hardware/system capability, not Minecraft's live FPS.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                    .padding()
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 18))

                    VStack(alignment: .leading, spacing: 10) {
                        Label("Active profile", systemImage: "person.crop.rectangle")
                            .font(.headline)
                        Text(model.selectedProfile.name)
                            .font(.title2.bold())
                        Text("Target preference: \(targetFPS == 0 ? "Unlimited" : "\(targetFPS) FPS")")
                            .foregroundStyle(.secondary)
                        Text("These are saved preferences for reference; they do not modify Minecraft settings.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                    .padding()
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.green.opacity(0.10), in: RoundedRectangle(cornerRadius: 18))

                    Button {
                        showPackImporter = true
                    } label: {
                        Label("Import Resource Packs", systemImage: "plus.square.on.square")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.green)
                }
                .padding()
            }
            .navigationTitle("Overview")
        }
    }

    private var profiles: some View {
        NavigationStack {
            Form {
                Section("Saved profiles") {
                    ForEach(model.profiles) { profile in
                        Button {
                            model.selectedProfileID = profile.id
                            targetFPS = profile.targetFPS
                            renderDistance = profile.renderDistance
                            showFPS = profile.showFPS
                            showCoordinates = profile.showCoordinates
                        } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(profile.name)
                                        .foregroundStyle(.primary)
                                    Text("\(profile.targetFPS == 0 ? "Unlimited" : "\(profile.targetFPS) FPS") · Render distance \(profile.renderDistance)")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                                if profile.id == model.selectedProfileID {
                                    Image(systemName: "checkmark.circle.fill")
                                        .foregroundStyle(.green)
                                }
                            }
                        }
                        .contextMenu {
                            Button {
                                profileBeingEdited = profile
                            } label: {
                                Label("Edit", systemImage: "pencil")
                            }
                            Button {
                                model.duplicateProfile(profile)
                            } label: {
                                Label("Duplicate", systemImage: "plus.square.on.square")
                            }
                            Button(role: .destructive) {
                                model.deleteProfile(profile)
                            } label: {
                                Label("Delete", systemImage: "trash")
                            }
                            .disabled(model.profiles.count == 1)
                        }
                    }
                }
                Section("Profile backup") {
                    Button {
                        do {
                            profileBackupDocument = ProfileBackupDocument(data: try model.exportProfiles())
                            showProfileExporter = true
                        } catch {
                            alertMessage = error.localizedDescription
                            showAlert = true
                        }
                    } label: {
                        Label("Export Profiles", systemImage: "square.and.arrow.up")
                    }
                    Button { showProfileImporter = true } label: {
                        Label("Import Profiles", systemImage: "square.and.arrow.down")
                    }
                    Text("Importing a backup replaces the profiles currently saved in this app.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                Section {
                    Button {
                        profileName = ""
                        showNewProfile = true
                    } label: {
                        Label("Create Profile", systemImage: "plus")
                    }
                    Button("Save Current Settings to Selected Profile") {
                        model.updateSelected {
                            $0.targetFPS = targetFPS
                            $0.renderDistance = renderDistance
                            $0.showFPS = showFPS
                            $0.showCoordinates = showCoordinates
                        }
                    }
                }
            }
            .navigationTitle("Profiles")
        }
    }

    private var packs: some View {
        NavigationStack {
            List {
                Section {
                    Button {
                        showPackImporter = true
                    } label: {
                        Label("Import .mcpack / .mcaddon", systemImage: "plus")
                    }
                }
                Section("Imported files") {
                    if !model.packFiles.isEmpty {
                        TextField("Search imported packs", text: $packSearch)
                    }
                    if filteredPacks.isEmpty {
                        VStack(spacing: 10) {
                            Image(systemName: "shippingbox")
                                .font(.largeTitle)
                                .foregroundStyle(.secondary)
                            Text("No resource packs yet")
                                .font(.headline)
                            Text("Import a .mcpack, .mcaddon, or .zip file to keep a copy in this app.")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                                .multilineTextAlignment(.center)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 28)
                    } else {
                        ForEach(filteredPacks) { pack in
                            HStack {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(pack.name)
                                        .lineLimit(1)
                                    Text("\(pack.url.pathExtension.uppercased()) · \(pack.fileSize)")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                    Text(pack.modifiedDate, style: .date)
                                        .font(.caption2)
                                        .foregroundStyle(.tertiary)
                                }
                                Spacer()
                                Button {
                                    do {
                                        exportDocument = PackDocument(data: try Data(contentsOf: pack.url))
                                        exportName = pack.name
                                        showPackExporter = true
                                    } catch {
                                        alertMessage = error.localizedDescription
                                        showAlert = true
                                    }
                                } label: {
                                    Image(systemName: "square.and.arrow.up")
                                }
                                .accessibilityLabel("Export \(pack.name)")
                                Button(role: .destructive) {
                                    model.deletePack(pack)
                                } label: {
                                    Image(systemName: "trash")
                                }
                                .accessibilityLabel("Delete \(pack.name)")
                            }
                        }
                    }
                }
                Section {
                    Text("Export a pack to Files, then open the exported file with Minecraft if iOS offers it. This app stores and organizes pack files; it does not install them directly into Minecraft.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Resource Packs")
            .onAppear { model.refreshPacks() }
        }
    }

    private var filteredPacks: [PackFile] {
        let query = packSearch.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return model.packFiles }
        return model.packFiles.filter { $0.name.localizedCaseInsensitiveContains(query) }
    }

    private var settings: some View {
        NavigationStack {
            Form {
                Section("Performance preferences") {
                    Picker("Target FPS preference", selection: $targetFPS) {
                        ForEach(fpsOptions, id: \.self) { value in
                            Text(value == 0 ? "Unlimited" : "\(value) FPS").tag(value)
                        }
                    }
                    Stepper("Render distance preference: \(renderDistance)", value: $renderDistance, in: 4...32)
                    Text("These preferences are stored in this companion app. iOS does not provide a public API for applying them to Minecraft.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                Section("HUD preferences") {
                    Toggle("Show FPS indicator in profile", isOn: $showFPS)
                    Toggle("Show coordinates in profile", isOn: $showCoordinates)
                    Toggle("Compact HUD preference", isOn: $compactHUD)
                    Text("HUD preferences are profile notes for now; they do not draw over the official Minecraft app.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                Section("Device information") {
                    LabeledContent("Maximum reported refresh rate", value: "\(UIScreen.main.maximumFramesPerSecond) Hz")
                    LabeledContent("Thermal state", value: thermalState)
                    LabeledContent("Low Power Mode", value: ProcessInfo.processInfo.isLowPowerModeEnabled ? "On" : "Off")
                }
                Section("Project") {
                    LabeledContent("Version", value: "0.1.0")
                    LabeledContent("Platform", value: "iOS / iPadOS")
                    Text("Open-source companion toolkit. No subscriptions or paid feature locks.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Settings")
        }
    }

    private var thermalState: String {
        switch ProcessInfo.processInfo.thermalState {
        case .nominal: "Nominal"
        case .fair: "Fair"
        case .serious: "Serious"
        case .critical: "Critical"
        @unknown default: "Unknown"
        }
    }

    private func metricCard(title: String, value: String, detail: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
            Text(value)
                .font(.title2.bold())
            Text(detail)
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
        .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 16))
    }
}
