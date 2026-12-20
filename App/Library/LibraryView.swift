import NoteinoneCore
import SwiftUI

struct LibraryView: View {
    @Environment(LibraryModel.self) private var library

    var body: some View {
        @Bindable var library = library
        NavigationSplitView {
            SidebarView()
        } detail: {
            NavigationStack {
                DocumentsView()
            }
        }
        .alert("Something went wrong", isPresented: .presence(of: $library.errorMessage)) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(library.errorMessage ?? "")
        }
    }
}

extension Binding where Value == Bool {
    /// True while `value` is non-nil; setting false clears it. Drives alerts and dialogs from optional state.
    static func presence<T: Sendable>(of value: Binding<T?>) -> Binding<Bool> {
        Binding(get: { value.wrappedValue != nil }, set: { if !$0 { value.wrappedValue = nil } })
    }
}
