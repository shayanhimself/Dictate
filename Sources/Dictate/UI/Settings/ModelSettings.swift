import AppKit
import SwiftUI

struct ModelSettings: View {
    @ObservedObject var models: ModelLibrary
    /// Observed because it holds the state of the custom words model.
    @ObservedObject var corrector: CustomWordCorrector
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
        let state = models.state(of: model)
        return HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(model.name)
                Text(use).font(.callout).foregroundStyle(.secondary)
                if case .failed(let reason) = state { Problem(reason) }
            }
            Spacer()
            if case .loading(let fraction) = state {
                ModelProgress(fraction: fraction)
            } else if let folder {
                Text(SpeechModel.size(of: folder).formatted(.byteCount(style: .file))).foregroundStyle(.secondary)
                if case .failed = state { Button("Retry") { models.reload(model) } }
                if model.bundledFolder == nil {
                    Button("Delete…") { modelToDelete = model }
                } else {
                    Text("Included in the app").foregroundStyle(.secondary)
                }
            } else {
                Button("Download") { models.download(model) }
            }
        }
        .disabled(isImporting)
    }

    private func delete(_ model: SpeechModel) {
        Task {
            do { try await models.delete(model) } catch { message = error.localizedDescription }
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
            message = await models.importModels(from: folder)
            isImporting = false
        }
    }

    private func showInFinder() {
        let folder = SpeechModel.transcription.downloadFolder.deletingLastPathComponent()
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        NSWorkspace.shared.open(folder)
    }
}
