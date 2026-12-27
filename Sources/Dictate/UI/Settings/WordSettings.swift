import AppKit
import SwiftUI
import UniformTypeIdentifiers

struct WordSettings: View {
    /// The word being edited, or a new one if `original` is nil.
    private struct Draft: Identifiable {
        let id = UUID()
        var original: CustomWord?
    }

    @ObservedObject var list: CustomWordList
    @ObservedObject var corrector: CustomWordCorrector
    @ViewState private var draft: Draft?
    @ViewState private var message: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Add names that Dictate gets wrong. With no words here, nothing extra is downloaded or run.")
                .fixedSize(horizontal: false, vertical: true)
            words
            status
            HStack {
                Button("Add Word…") { draft = Draft() }
                Spacer()
                Button("Import…", action: importWords)
                Button("Export…", action: exportWords).disabled(list.words.isEmpty)
            }
        }
        .padding(20)
        .sheet(item: $draft) { draft in
            WordEditor(
                entry: draft.original ?? CustomWord(word: ""), isNew: draft.original == nil,
                others: list.words.filter { $0 != draft.original }
            ) { save($0, replacing: draft.original) }
        }
        .alert("Custom words", isPresented: isPresented($message)) {} message: { Text(message ?? "") }
    }

    private var words: some View {
        List {
            ForEach(Array(list.words.enumerated()), id: \.offset) { _, entry in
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
            if list.words.isEmpty { Text("No words").foregroundStyle(.secondary) }
        }
    }

    @ViewBuilder private var status: some View {
        if let problem = list.fileProblem { Problem(problem) }
        switch corrector.modelState {
        case .loading(let fraction):
            ModelProgress(fraction: fraction)
        case .failed(let reason):
            HStack {
                Problem("Dictation works, but without your words. The custom words model failed to load: \(reason)")
                Spacer()
                Button("Retry") { corrector.reload() }
            }
        case .off where !list.words.isEmpty:
            HStack {
                Problem("The custom words model is not in use, so your words have no effect.")
                Spacer()
                Button("Load") { corrector.reload() }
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
        list.change { words in
            if let index = words.firstIndex(where: { $0 == original }) {
                words[index] = entry
            } else {
                _ = words.merge([entry])
            }
        }
    }

    private func delete(_ entry: CustomWord) {
        list.change { words in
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
            list.change { tooShort = $0.merge(imported) }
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
        do { try list.words.save(to: url) } catch { message = error.localizedDescription }
    }
}
