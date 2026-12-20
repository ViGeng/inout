#if os(macOS)
import AppKit
import SwiftUI

struct SearchableSidebar<Content: View>: View {
    @Binding var search: String
    var prompt = "Search"
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(spacing: 0) {
            SearchBar(text: $search, prompt: prompt)
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
            content()
        }
        .navigationSplitViewColumnWidth(min: 300, ideal: 350, max: 520)
    }
}

/// Keep search in the sidebar even when the window toolbar is occupied by tabs.
private struct SearchBar: NSViewRepresentable {
    @Binding var text: String
    let prompt: String

    func makeCoordinator() -> Coordinator { Coordinator(text: $text) }

    func makeNSView(context: Context) -> NSSearchField {
        let field = NSSearchField()
        field.placeholderString = prompt
        field.delegate = context.coordinator
        field.setContentHuggingPriority(.defaultLow, for: .horizontal)
        return field
    }

    func updateNSView(_ field: NSSearchField, context: Context) {
        if field.stringValue != text { field.stringValue = text }
    }

    final class Coordinator: NSObject, NSSearchFieldDelegate {
        @Binding var text: String

        init(text: Binding<String>) { _text = text }

        func controlTextDidChange(_ notification: Notification) {
            if let field = notification.object as? NSSearchField {
                text = field.stringValue
            }
        }
    }
}
#endif
