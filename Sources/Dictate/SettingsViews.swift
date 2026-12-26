import AVFoundation
import AppKit
import ServiceManagement
import SwiftUI
import UniformTypeIdentifiers

/// SwiftUI's `@State`, written this way because recent SDKs also have a macro of that name, which
/// only full Xcode can expand.
private typealias ViewState = SwiftUI.State

struct GeneralSettings: View {
    @ObservedObject var controller: DictationController
    @ViewState private var loginStatus = SMAppService.mainApp.status
    @ViewState private var loginProblem: String?
    @ViewState private var microphones: [AVCaptureDevice] = []

    var body: some View {
        Form {
            Section {
                Toggle("Launch at login", isOn: launchAtLogin)
                if loginStatus == .requiresApproval {
                    LabeledContent("Allow Dictate in System Settings to finish.") {
                        Button("Open Login Items…") { SMAppService.openSystemSettingsLoginItems() }
                    }
                }
                if let loginProblem { Problem(loginProblem) }
            }
            Section {
                Picker("Microphone", selection: $controller.microphoneID) {
                    Text("System default").tag(String?.none)
                    ForEach(microphones, id: \.uniqueID) { Text($0.localizedName).tag(String?.some($0.uniqueID)) }
                    if let missing = missingMicrophone {
                        Text("Chosen microphone (not connected)").tag(String?.some(missing))
                    }
                }
            } footer: {
                if missingMicrophone != nil { Note("Dictate uses the system default until it is connected again.") }
            }
        }
        .formStyle(.grouped)
        .onAppear(perform: refresh)
        // The user may have come back from System Settings.
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in refresh() }
        .onReceive(NotificationCenter.default.publisher(for: AVCaptureDevice.wasConnectedNotification)) { _ in refresh() }
        .onReceive(NotificationCenter.default.publisher(for: AVCaptureDevice.wasDisconnectedNotification)) { _ in refresh() }
    }

    private var missingMicrophone: String? {
        controller.microphoneID.flatMap { id in microphones.contains { $0.uniqueID == id } ? nil : id }
    }

    private var launchAtLogin: Binding<Bool> {
        Binding {
            loginStatus == .enabled || loginStatus == .requiresApproval
        } set: { isOn in
            loginProblem = nil
            do {
                if isOn { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            } catch {
                loginProblem = error.localizedDescription
            }
            loginStatus = SMAppService.mainApp.status
        }
    }

    private func refresh() {
        loginStatus = SMAppService.mainApp.status
        microphones = AVCaptureDevice.DiscoverySession(
            deviceTypes: [.microphone, .external], mediaType: .audio, position: .unspecified
        ).devices
    }
}

struct ShortcutSettings: View {
    @ObservedObject var controller: DictationController

    var body: some View {
        Form {
            Section {
                Picker("Dictate key", selection: $controller.dictateKey) {
                    ForEach(DictateKey.allCases, id: \.self) { Text($0.name).tag($0) }
                }
                if controller.dictateKey == .function {
                    LabeledContent {
                        Button("Open Keyboard Settings…") {
                            NSWorkspace.shared.open(
                                URL(string: "x-apple.systempreferences:com.apple.Keyboard-Settings.extension")!)
                        }
                    } label: {
                        Text("Set “Press 🌐 key to” to “Do Nothing”, or macOS also reacts to this key.")
                    }
                }
            } footer: {
                Note("Hold it, speak, and let go.")
            }
            Section {
                Toggle("Hands-free", isOn: $controller.allowsHandsFree)
            } footer: {
                Note("Double-tap \(controller.dictateKey.name) to start, and tap it once to finish.")
            }
        }
        .formStyle(.grouped)
    }
}

// MARK: Words

struct WordSettings: View {
    /// The word being edited, or a new one if `original` is nil.
    private struct Draft: Identifiable {
        let id = UUID()
        var original: CustomWord?
    }

    @ObservedObject var customWords: CustomWords
    @ViewState private var draft: Draft?
    @ViewState private var message: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Add names that Dictate gets wrong. With no words here, nothing extra is downloaded or run.")
                .fixedSize(horizontal: false, vertical: true)
            list
            status
            HStack {
                Button("Add Word…") { draft = Draft() }
                Spacer()
                Button("Import…", action: importWords)
                Button("Export…", action: exportWords).disabled(customWords.words.isEmpty)
            }
        }
        .padding(20)
        .sheet(item: $draft) { draft in
            WordEditor(
                entry: draft.original ?? CustomWord(word: ""), isNew: draft.original == nil,
                others: customWords.words.filter { $0 != draft.original }
            ) { save($0, replacing: draft.original) }
        }
        .alert("Custom words", isPresented: isPresented($message)) {} message: { Text(message ?? "") }
    }

    private var list: some View {
        List {
            ForEach(Array(customWords.words.enumerated()), id: \.offset) { _, entry in
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(entry.word)
                        if let details = details(of: entry) {
                            Text(details).font(.callout).foregroundStyle(.secondary).lineLimit(1)
                        }
                    }
                    Spacer()
                    Button("Edit \(entry.word)", systemImage: "pencil") { draft = Draft(original: entry) }
                    Button("Delete \(entry.word)", systemImage: "trash") { delete(entry) }
                }
                .labelStyle(.iconOnly)
                .buttonStyle(.borderless)
                .padding(.vertical, 2)
            }
        }
        .listStyle(.bordered(alternatesRowBackgrounds: true))
        .overlay {
            if customWords.words.isEmpty { Text("No words").foregroundStyle(.secondary) }
        }
    }

    @ViewBuilder private var status: some View {
        if let problem = customWords.fileProblem { Problem(problem) }
        switch customWords.modelState {
        case .loading(let fraction):
            ModelProgress(fraction: fraction)
        case .failed(let reason):
            HStack {
                Problem("Dictation works, but without your words. The custom words model failed to load: \(reason)")
                Spacer()
                Button("Retry") { customWords.reload() }
            }
        case .off where !customWords.words.isEmpty:
            HStack {
                Problem("The custom words model is not in use, so your words have no effect.")
                Spacer()
                Button("Load") { customWords.reload() }
            }
        case .off, .ready:
            Note("In English, words are matched by sound. In other languages, only the exact “sounds like” spellings are replaced.")
        }
    }

    private func details(of entry: CustomWord) -> String? {
        var parts: [String] = []
        if !entry.isLongEnough { parts.append("Too short to be matched by sound") }
        if !entry.aliases.isEmpty { parts.append("Sounds like: " + entry.aliases.joined(separator: ", ")) }
        if !entry.neverReplace.isEmpty { parts.append("Never replaces: " + entry.neverReplace.joined(separator: ", ")) }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    // These look the word up again, because the file may have changed since it was shown.

    private func save(_ entry: CustomWord, replacing original: CustomWord?) {
        customWords.change { words in
            if let index = words.firstIndex(where: { $0 == original }) {
                words[index] = entry
            } else {
                _ = words.merge([entry])
            }
        }
    }

    private func delete(_ entry: CustomWord) {
        customWords.change { words in
            if let index = words.firstIndex(of: entry) { words.remove(at: index) }
        }
    }

    private func importWords() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            let imported = try [CustomWord].load(from: url)
            var tooShort: [String] = []
            customWords.change { tooShort = $0.merge(imported) }
            if !tooShort.isEmpty {
                message = "Left out, because words need at least \(CustomWord.minimumLength) letters: "
                    + tooShort.joined(separator: ", ")
            }
        } catch {
            message = "“\(url.lastPathComponent)” is not a Dictate word list."
        }
    }

    private func exportWords() {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.json]
        panel.nameFieldStringValue = "Dictate words.json"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do { try customWords.words.save(to: url) } catch { message = error.localizedDescription }
    }
}

private struct WordEditor: View {
    let isNew: Bool
    let others: [CustomWord]
    let onSave: (CustomWord) -> Void

    @ViewState private var word: String
    @ViewState private var aliases: String
    @ViewState private var neverReplace: String
    @Environment(\.dismiss) private var dismiss

    init(entry: CustomWord, isNew: Bool, others: [CustomWord], onSave: @escaping (CustomWord) -> Void) {
        self.isNew = isNew
        self.others = others
        self.onSave = onSave
        _word = ViewState(initialValue: entry.word)
        _aliases = ViewState(initialValue: entry.aliases.joined(separator: ", "))
        _neverReplace = ViewState(initialValue: entry.neverReplace.joined(separator: ", "))
    }

    private var entry: CustomWord {
        CustomWord(
            word: word, aliases: aliases.components(separatedBy: ","),
            neverReplace: neverReplace.components(separatedBy: ","))
    }

    private var problem: String? {
        if entry.word.isEmpty { return nil }
        if !entry.isLongEnough { return "Words need at least \(CustomWord.minimumLength) letters." }
        if others.contains(where: entry.isSameWord) { return "This word is already in the list." }
        return nil
    }

    var body: some View {
        VStack(spacing: 0) {
            Form {
                Section {
                    TextField("Word", text: $word, prompt: Text("Qwen"))
                } footer: {
                    if let problem { Problem(problem) }
                }
                Section {
                    TextField("Sounds like", text: $aliases, prompt: Text("kwen, q wen"))
                    TextField("Never replace", text: $neverReplace, prompt: Text("queen, when"))
                } footer: {
                    Note("Both are optional. Separate with commas. “Never replace” protects ordinary words that sound similar.")
                }
            }
            .formStyle(.grouped)
            HStack {
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }.keyboardShortcut(.cancelAction)
                Button(isNew ? "Add" : "Save") {
                    onSave(entry)
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
                .disabled(entry.word.isEmpty || problem != nil)
            }
            .padding([.horizontal, .bottom], 20)
        }
        .frame(width: 440, height: 290)
    }
}

// MARK: Models

struct ModelSettings: View {
    private enum Status {
        case installed, notInstalled
        case loading(Double?), failed(String)
    }

    @ObservedObject var controller: DictationController
    @ObservedObject var customWords: CustomWords
    @ViewState private var isImporting = false
    @ViewState private var message: String?
    @ViewState private var modelToDelete: SpeechModel?

    var body: some View {
        Form {
            Section {
                row(.transcription, use: "Speech to text")
                row(.customWords, use: "Custom words. Needed only if you add words.")
            }
            Section {
                HStack {
                    Button("Import from Folder…", action: importModels)
                    Button("Show in Finder", action: showInFinder)
                    if isImporting { ProgressView().controlSize(.small) }
                }
                .disabled(isImporting)
            } footer: {
                Note("Import model folders you already have instead of downloading them.")
            }
        }
        .formStyle(.grouped)
        .alert("Import models", isPresented: isPresented($message)) {} message: { Text(message ?? "") }
        .confirmationDialog(
            "Delete \(modelToDelete?.name ?? "")?", isPresented: isPresented($modelToDelete), presenting: modelToDelete
        ) { model in
            Button("Delete", role: .destructive) { delete(model) }
        } message: { model in
            Text(
                model == .transcription
                    ? "Dictation stops working until you download or import it again."
                    : "Your words stay in the list, but have no effect until you download or import it again.")
        }
    }

    private func row(_ model: SpeechModel, use: String) -> some View {
        let folder = model.installedFolder
        return HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(model.name)
                Text(use).font(.callout).foregroundStyle(.secondary)
                if case .failed(let reason) = status(of: model) { Problem(reason) }
            }
            Spacer()
            if case .loading(let fraction) = status(of: model) {
                ModelProgress(fraction: fraction)
            } else if let folder {
                Text(SpeechModel.size(of: folder).formatted(.byteCount(style: .file))).foregroundStyle(.secondary)
                if case .failed = status(of: model) { Button("Retry") { controller.reload(model) } }
                if model.bundledFolder == nil {
                    Button("Delete…") { modelToDelete = model }
                } else {
                    Text("Included in the app").foregroundStyle(.secondary)
                }
            } else {
                Button("Download") { download(model) }
            }
        }
        .disabled(isImporting)
    }

    private func status(of model: SpeechModel) -> Status {
        switch model {
        case .transcription:
            switch controller.modelState {
            case .loading(let fraction): .loading(fraction)
            case .failed(let reason): .failed(reason)
            case .ready: .installed
            }
        case .customWords:
            switch customWords.modelState {
            case .loading(let fraction): .loading(fraction)
            case .failed(let reason): .failed(reason)
            case .ready: .installed
            case .off: model.installedFolder == nil ? .notInstalled : .installed
            }
        }
    }

    private func download(_ model: SpeechModel) {
        switch model {
        case .transcription: controller.loadModel()
        case .customWords: customWords.download()
        }
    }

    private func delete(_ model: SpeechModel) {
        Task {
            do { try await controller.delete(model) } catch { message = error.localizedDescription }
        }
    }

    private func importModels() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.prompt = "Import"
        guard panel.runModal() == .OK, let folder = panel.url else { return }
        isImporting = true
        Task {
            message = await controller.importModels(from: folder)
            isImporting = false
        }
    }

    private func showInFinder() {
        let folder = SpeechModel.transcription.downloadFolder.deletingLastPathComponent()
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        NSWorkspace.shared.open(folder)
    }
}

// MARK: Shared pieces

private struct ModelProgress: View {
    let fraction: Double?

    var body: some View {
        HStack(spacing: 8) {
            ProgressView().controlSize(.small)
            Text(fraction.map { "Downloading… \(Int($0 * 100))%" } ?? "Preparing…").foregroundStyle(.secondary)
        }
    }
}

private struct Note: View {
    let text: String
    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
    }
}

private struct Problem: View {
    let text: String
    init(_ text: String) { self.text = text }

    var body: some View {
        Label(text, systemImage: "exclamationmark.triangle")
            .font(.callout)
            .foregroundStyle(.orange)
            .fixedSize(horizontal: false, vertical: true)
    }
}

/// True while there is a value; setting it to false clears the value.
@MainActor
private func isPresented<Value: Sendable>(_ value: Binding<Value?>) -> Binding<Bool> {
    Binding { value.wrappedValue != nil } set: { if !$0 { value.wrappedValue = nil } }
}
