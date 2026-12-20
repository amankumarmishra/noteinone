import NoteinoneCore
import PDFKit
import SwiftUI

/// One document pane: a header row with its controls, then the pages. Two panes sit side by side in split view.
struct ReaderView: View {
    @Environment(LibraryModel.self) private var library
    let documentID: UUID
    @State private var document: Document?
    @State private var pdf: PDFDocument?
    @State private var loadError: String?
    @State private var isDrawing = false
    @AppStorage("readerShowsThumbnails") private var showsThumbnails = false
    @AppStorage("readerScrollsHorizontally") private var isHorizontal = false

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            content
        }
        .task(id: documentID) { load() }
    }

    @ViewBuilder
    private var content: some View {
        if let document, let pdf {
            PageCanvasView(
                documentID: document.id, pdf: pdf, isDrawing: isDrawing, isHorizontal: isHorizontal,
                showsThumbnails: showsThumbnails, hasWideMargin: document.hasWideMargin,
                pageCount: document.pageCount, library: library
            )
            .ignoresSafeArea(edges: .bottom)
        } else if let loadError {
            ContentUnavailableView("Can't open this document", systemImage: "doc.questionmark", description: Text(loadError))
        } else {
            ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private var header: some View {
        HStack(spacing: 16) {
            Toggle(isOn: $showsThumbnails) {
                Label("Pages", systemImage: "sidebar.left")
            }
            Text(document?.title ?? "")
                .font(.headline)
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)
            if document?.kind == .notebook {
                Button("Add Page", systemImage: "plus.rectangle.portrait", action: addPage)
            }
            Menu {
                Toggle("Scroll Horizontally", systemImage: "arrow.left.and.right", isOn: $isHorizontal)
                Toggle("Wide Margin", systemImage: "rectangle.righthalf.inset.filled", isOn: wideMargin)
            } label: {
                Label("View Options", systemImage: "ellipsis.circle")
            }
            Toggle(isOn: $isDrawing) {
                Label("Draw", systemImage: "pencil.tip.crop.circle")
            }
        }
        .toggleStyle(.button)
        .labelStyle(.iconOnly)
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .disabled(pdf == nil)
    }

    private var wideMargin: Binding<Bool> {
        Binding(
            get: { document?.hasWideMargin ?? false },
            set: { isOn in
                guard let id = document?.id, library.setWideMargin(id, isOn) else { return }
                document?.hasWideMargin = isOn
            }
        )
    }

    private func load() {
        guard let found = library.document(documentID) else {
            loadError = "This document is no longer in your library."
            return
        }
        do {
            pdf = try ReaderDocument.load(found, files: library.files)
            document = found
            library.markOpened(found)
        } catch {
            loadError = error.localizedDescription
        }
    }

    private func addPage() {
        guard let document, let pdf, let count = library.addNotebookPage(document.id) else { return }
        pdf.insert(ReaderDocument.notebookPage(document), at: pdf.pageCount)
        self.document?.pageCount = count
    }
}
