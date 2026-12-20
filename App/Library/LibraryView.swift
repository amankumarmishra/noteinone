import NoteinoneCore
import SwiftUI

struct LibraryView: View {
    @Environment(LibraryModel.self) private var library
    @Environment(Workspace.self) private var workspace

    var body: some View {
        @Bindable var library = library
        @Bindable var workspace = workspace
        NavigationSplitView {
            SidebarView()
        } detail: {
            NavigationStack {
                DocumentsView()
            }
        }
        .fullScreenCover(isPresented: $workspace.isPresented) { WorkspaceView() }
        // While the workspace covers the library, the workspace shows errors instead.
        .errorAlert(workspace.isPresented ? .constant(nil) : $library.errorMessage)
    }
}

extension View {
    func errorAlert(_ message: Binding<String?>) -> some View {
        alert("Something went wrong", isPresented: .presence(of: message)) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(message.wrappedValue ?? "")
        }
    }
}

extension Binding where Value == Bool {
    /// True while `value` is non-nil; setting false clears it. Drives alerts and dialogs from optional state.
    static func presence<T: Sendable>(of value: Binding<T?>) -> Binding<Bool> {
        Binding(get: { value.wrappedValue != nil }, set: { if !$0 { value.wrappedValue = nil } })
    }
}
