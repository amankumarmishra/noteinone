import NoteinoneCore
import SwiftUI
import UniformTypeIdentifiers

enum LibraryLayout: String {
    case grid, list
}

struct DocumentsView: View {
    @Environment(LibraryModel.self) private var library
    @Environment(Workspace.self) private var workspace
    @AppStorage("libraryLayout") private var layout = LibraryLayout.grid
    @State private var isCreatingNotebook = false
    @State private var isImporting = false
    @State private var renaming: Document?
    @State private var taggingWithNewTag: Document?
    @State private var deleting: Document?
    @State private var nameField = ""

    var body: some View {
        content
            .navigationTitle(library.title)
            .toolbar {
                if !workspace.tabs.isEmpty {
                    ToolbarItem {
                        Button("Open Tabs", systemImage: "square.on.square") { workspace.isPresented = true }
                    }
                }
                ToolbarItem {
                    Picker("View as", selection: $layout) {
                        Label("Grid", systemImage: "square.grid.2x2").tag(LibraryLayout.grid)
                        Label("List", systemImage: "list.bullet").tag(LibraryLayout.list)
                    }
                    .pickerStyle(.segmented)
                }
                ToolbarItem {
                    Menu {
                        Button("Notebook…", systemImage: "book.closed") { isCreatingNotebook = true }
                        Button("Import PDF…", systemImage: "doc.badge.plus") { isImporting = true }
                    } label: {
                        Label("New", systemImage: "plus")
                    }
                }
            }
            .sheet(isPresented: $isCreatingNotebook) { NewNotebookSheet() }
            .fileImporter(isPresented: $isImporting, allowedContentTypes: [.pdf], allowsMultipleSelection: true) { result in
                switch result {
                case .success(let urls): library.importPDFs(urls)
                case .failure(let error): library.errorMessage = error.localizedDescription
                }
            }
            .alert("Rename", isPresented: .presence(of: $renaming), presenting: renaming) { document in
                TextField("Title", text: $nameField)
                Button("Cancel", role: .cancel) {}
                Button("Rename") { library.rename(document, to: nameField) }
            }
            .alert("New tag", isPresented: .presence(of: $taggingWithNewTag), presenting: taggingWithNewTag) { document in
                TextField("Name", text: $nameField)
                Button("Cancel", role: .cancel) {}
                Button("Add") { library.createTag(named: nameField, for: document) }
            }
            .confirmationDialog(
                "Delete “\(deleting?.title ?? "")”?",
                isPresented: .presence(of: $deleting),
                titleVisibility: .visible,
                presenting: deleting
            ) { document in
                Button("Delete", role: .destructive) {
                    workspace.close(document.id)
                    library.delete(document)
                }
            } message: { _ in
                Text("This removes the document and its notes from this iPad. It can't be undone.")
            }
    }

    @ViewBuilder
    private var content: some View {
        if library.items.isEmpty {
            ContentUnavailableView {
                Label("Nothing here yet", systemImage: "books.vertical")
            } description: {
                Text("Create a notebook or import a PDF to get started.")
            } actions: {
                Button("New Notebook") { isCreatingNotebook = true }.buttonStyle(.borderedProminent)
                Button("Import PDF") { isImporting = true }
            }
        } else if layout == .grid {
            ScrollView {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 180, maximum: 200), spacing: 24)], spacing: 28) {
                    ForEach(library.items) { item in
                        Button { workspace.open(item.document) } label: { DocumentCard(item: item) }
                            .buttonStyle(.plain)
                            .contextMenu { menu(for: item) }
                    }
                }
                .padding(32)
            }
        } else {
            List(library.items) { item in
                Button { workspace.open(item.document) } label: { DocumentRow(item: item) }
                    .tint(.primary)
                    .contextMenu { menu(for: item) }
            }
        }
    }

    @ViewBuilder
    private func menu(for item: LibraryEntry) -> some View {
        let document = item.document
        Button(
            document.isFavorite ? "Remove from Favourites" : "Add to Favourites",
            systemImage: document.isFavorite ? "star.slash" : "star"
        ) {
            library.setFavorite(document, !document.isFavorite)
        }
        Button("Rename…", systemImage: "pencil") {
            nameField = document.title
            renaming = document
        }
        Menu("Move to", systemImage: "folder") {
            Button("Unfiled") { library.move(document, to: nil) }
            ForEach(library.folders) { folder in
                Button(folder.name) { library.move(document, to: folder.id) }
            }
        }
        Menu("Tags", systemImage: "tag") {
            ForEach(library.tags) { tag in
                Toggle(tag.name, isOn: Binding(
                    get: { item.tags.contains(tag) },
                    set: { library.setTag(tag, on: document, $0) }
                ))
            }
            Divider()
            Button("New Tag…", systemImage: "plus") {
                nameField = ""
                taggingWithNewTag = document
            }
        }
        ShareLink(
            item: ExportedPDF(document: document, files: library.files, watermark: ""), preview: SharePreview(document.title)
        ) {
            Label("Export PDF", systemImage: "square.and.arrow.up")
        }
        Divider()
        Button("Delete", systemImage: "trash", role: .destructive) { deleting = document }
    }
}

private struct DocumentCard: View {
    let item: LibraryEntry

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            CoverView(document: item.document)
                .frame(width: 180, height: 240)
            Text(item.document.title)
                .font(.headline)
                .lineLimit(2)
            MetaLine(item: item)
            RecognitionStatus(documentID: item.document.id)
        }
        .frame(width: 180, alignment: .leading)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }
}

private struct DocumentRow: View {
    let item: LibraryEntry

    var body: some View {
        HStack(spacing: 16) {
            CoverView(document: item.document, showsLabel: false)
                .frame(width: 42, height: 56)
            Text(item.document.title)
                .font(.body)
                .frame(maxWidth: .infinity, alignment: .leading)
            RecognitionStatus(documentID: item.document.id)
            MetaLine(item: item)
        }
        .accessibilityElement(children: .combine)
    }
}

private struct MetaLine: View {
    let item: LibraryEntry

    var body: some View {
        HStack(spacing: 4) {
            Text(item.document.kind == .pdf ? "PDF" : "Notebook")
            Text("·")
            Text("^[\(item.document.pageCount) page](inflect: true)")
            ForEach(item.tags) { tag in
                Circle()
                    .fill(tag.color.color)
                    .frame(width: 8, height: 8)
                    .accessibilityLabel(tag.name)
            }
        }
        .font(.footnote)
        .foregroundStyle(.secondary)
    }
}
