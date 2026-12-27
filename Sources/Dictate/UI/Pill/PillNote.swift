import SwiftUI

/// The content of the small pill: how the dictation ended, or why it could not start.
struct PillNote: View {
    let state: PillState
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let colors = PillColors(colorScheme)
        HStack(spacing: 8) {
            switch state {
            case .pasted:
                Image(systemName: "checkmark").foregroundStyle(colors.accent)
                Text("Pasted")
            case .copied:
                Image(systemName: "doc.on.doc").foregroundStyle(colors.accent)
                Text("Copied. Press")
                HStack(spacing: 4) {
                    key("⌘")
                    key("V")
                }
                Text("to paste")
            case .message(let text):
                Text(text).truncationMode(.tail)
            case .hidden, .listening, .transcribing:
                EmptyView()
            }
        }
        .font(Font(PillModel.font))
        .lineLimit(1)
    }

    private func key(_ name: String) -> some View {
        let colors = PillColors(colorScheme)
        return Text(name)
            .font(.system(size: 12))
            .foregroundStyle(colors.soft)
            .frame(minWidth: 19, minHeight: 18)
            .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(colors.line, lineWidth: 0.5))
    }
}
