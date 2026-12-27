import SwiftUI

struct ModelProgress: View {
    let fraction: Double?

    var body: some View {
        HStack(spacing: 8) {
            ProgressView().controlSize(.small)
            Text(fraction.map { "Downloading… \(Int($0 * 100))%" } ?? "Preparing…").foregroundStyle(.secondary)
        }
    }
}

struct Note: View {
    let text: String
    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
    }
}

struct Problem: View {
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
func isPresented<Value: Sendable>(_ value: Binding<Value?>) -> Binding<Bool> {
    Binding { value.wrappedValue != nil } set: { if !$0 { value.wrappedValue = nil } }
}
