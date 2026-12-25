import SwiftUI

struct CopyButton: View {
    let title: String
    let copy: () -> Void

    @State private var copies = 0
    @State private var isCopied = false

    var body: some View {
        Button {
            copy()
            isCopied = true
            copies += 1
        } label: {
            Label(isCopied ? "Copied" : title, systemImage: isCopied ? "checkmark" : "doc.on.doc")
                .contentTransition(.symbolEffect(.replace))
        }
        .buttonStyle(FilledButtonStyle())
        .keyboardShortcut("c")
        .help("Copy the list with its measurements and marked pictures (⌘C)")
        .task(id: copies) {
            guard isCopied else { return }
            try? await Task.sleep(for: .seconds(1.5))
            if !Task.isCancelled { isCopied = false }
        }
    }
}
