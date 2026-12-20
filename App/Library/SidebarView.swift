import NoteinoneCore
import SwiftUI

struct SidebarView: View {
    @Environment(LibraryModel.self) private var library
    /// Parent of the folder being created; `.some(nil)` creates a top-level folder.
    @State private var newFolderParent: UUID??
    @State private var renamingFolder: Folder?
    @State private var deletingFolder: Folder?
    @State private var deletingTag: Tag?
    @State private var nameField = ""

    var body: some View {
        List(selection: selection) {
            Section("Library") {
                Label("All documents", systemImage: "tray.full").tag(LibraryFilter.all)
                Label("Recent", systemImage: "clock").tag(LibraryFilter.recent)
                Label("Favourites", systemImage: "star").tag(LibraryFilter.favorites)
                Label("Unfiled", systemImage: "tray").tag(LibraryFilter.unfiled)
            }
            Section("Folders") {
                OutlineGroup(library.folderTree, children: \.children) { node in
                    Label(node.folder.name, systemImage: "folder")
                        .tag(LibraryFilter.folder(node.folder.id))
                        .contextMenu { folderMenu(node.folder) }
                }
            }
            if !library.tags.isEmpty {
                Section("Tags") {
                    ForEach(library.tags) { tag in
                        Label {
                            Text(tag.name)
                        } icon: {
                            Circle().fill(tag.color.color).frame(width: 10, height: 10)
                        }
                        .tag(LibraryFilter.tag(tag.id))
                        .contextMenu {
                            Button("Delete Tag", systemImage: "trash", role: .destructive) { deletingTag = tag }
                        }
                    }
                }
            }
        }
        .navigationTitle("Noteinone")
        .toolbar {
            Button("New Folder", systemImage: "folder.badge.plus") { startNewFolder(in: nil) }
        }
        .alert("New folder", isPresented: .presence(of: $newFolderParent), presenting: newFolderParent) { parent in
            TextField("Name", text: $nameField)
            Button("Cancel", role: .cancel) {}
            Button("Create") { library.createFolder(named: nameField, in: parent) }
        }
        .alert("Rename folder", isPresented: .presence(of: $renamingFolder), presenting: renamingFolder) { folder in
            TextField("Name", text: $nameField)
            Button("Cancel", role: .cancel) {}
            Button("Rename") { library.renameFolder(folder, to: nameField) }
        }
        .confirmationDialog(
            "Delete “\(deletingFolder?.name ?? "")” and its subfolders?",
            isPresented: .presence(of: $deletingFolder),
            titleVisibility: .visible,
            presenting: deletingFolder
        ) { folder in
            Button("Delete Folder", role: .destructive) { library.deleteFolder(folder) }
        } message: { _ in
            Text("Documents inside are kept and moved to Unfiled.")
        }
        .confirmationDialog(
            "Delete the tag “\(deletingTag?.name ?? "")”?",
            isPresented: .presence(of: $deletingTag),
            titleVisibility: .visible,
            presenting: deletingTag
        ) { tag in
            Button("Delete Tag", role: .destructive) { library.deleteTag(tag) }
        } message: { _ in
            Text("Documents keep their content; only the tag is removed.")
        }
    }

    private var selection: Binding<LibraryFilter?> {
        Binding(get: { library.filter }, set: { if let filter = $0 { library.filter = filter } })
    }

    @ViewBuilder
    private func folderMenu(_ folder: Folder) -> some View {
        Button("New Subfolder", systemImage: "folder.badge.plus") { startNewFolder(in: folder.id) }
        Button("Rename", systemImage: "pencil") {
            nameField = folder.name
            renamingFolder = folder
        }
        Button("Delete", systemImage: "trash", role: .destructive) { deletingFolder = folder }
    }

    private func startNewFolder(in parent: UUID?) {
        nameField = ""
        newFolderParent = .some(parent)
    }
}
