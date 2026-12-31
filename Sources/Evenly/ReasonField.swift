import SwiftUI

/// Where the person writes why a gap is meant. It is saved with Return, or when they go elsewhere.
struct ReasonField: View {
    @Binding var reason: String

    @State private var text = ""
    @FocusState private var isFocused: Bool

    var body: some View {
        TextField("Reason", text: $text, prompt: Text("Why is it meant?"))
            .textFieldStyle(.plain)
            .labelsHidden()
            .font(.callout)
            .foregroundStyle(.secondary)
            .truncationMode(.tail)
            .focused($isFocused)
            .onSubmit { isFocused = false }
            .onChange(of: isFocused) { if !isFocused { reason = text } }
            .onChange(of: reason, initial: true) { text = reason }
            // The panel may close with the field in use.
            .onDisappear { reason = text }
            .help(text)
    }
}
