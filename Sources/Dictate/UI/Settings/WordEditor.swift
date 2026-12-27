import SwiftUI

struct WordEditor: View {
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
