import NoteinoneCore
import SwiftUI

struct WorkspaceView: View {
    @Environment(Workspace.self) private var workspace
    @Environment(LibraryModel.self) private var library

    var body: some View {
        @Bindable var library = library
        VStack(spacing: 0) {
            tabBar
            Divider()
            HStack(spacing: 0) {
                if let active = workspace.activeID {
                    ReaderView(documentID: active).id(active)
                }
                if let split = workspace.splitID {
                    Divider()
                    ReaderView(documentID: split).id(split)
                }
            }
        }
        .errorAlert($library.errorMessage)
    }

    private var tabBar: some View {
        HStack(spacing: 8) {
            Button("Library", systemImage: "books.vertical") { workspace.isPresented = false }
                .labelStyle(.iconOnly)
                .padding(.trailing, 8)
            ScrollView(.horizontal) {
                HStack(spacing: 6) {
                    ForEach(workspace.tabs) { TabButton(document: $0) }
                }
            }
            .scrollIndicators(.hidden)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
    }
}

private struct TabButton: View {
    @Environment(Workspace.self) private var workspace
    let document: Document

    private var isActive: Bool { workspace.activeID == document.id }
    private var isSplit: Bool { workspace.splitID == document.id }

    var body: some View {
        HStack(spacing: 6) {
            Button {
                workspace.activate(document.id)
            } label: {
                HStack(spacing: 6) {
                    if isSplit { Image(systemName: "rectangle.split.2x1").accessibilityHidden(true) }
                    Text(document.title).lineLimit(1)
                }
            }
            .accessibilityAddTraits(isActive ? .isSelected : [])
            Button("Close \(document.title)", systemImage: "xmark") { workspace.close(document.id) }
                .labelStyle(.iconOnly)
                .font(.caption.weight(.semibold))
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(isActive || isSplit ? Color.accentColor.opacity(0.15) : Color(.secondarySystemBackground), in: .capsule)
        .contextMenu {
            if !isActive {
                Button(isSplit ? "Close Side by Side" : "Open Side by Side", systemImage: "rectangle.split.2x1") {
                    workspace.toggleSplit(document.id)
                }
            }
            Button("Close Tab", systemImage: "xmark") { workspace.close(document.id) }
        }
    }
}
