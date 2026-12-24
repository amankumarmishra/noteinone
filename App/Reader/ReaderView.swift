import NoteinoneCore
import PDFKit
import PencilKit
import SwiftUI

/// One document pane: a header row with its controls, then the pages. Two panes sit side by side in split view.
struct ReaderView: View {
    @Environment(LibraryModel.self) private var library
    let documentID: UUID
    @State private var document: Document?
    @State private var pdf: PDFDocument?
    @State private var ink: InkCoordinator?
    @State private var forms: FormCoordinator?
    @State private var placingSignature: PKDrawing?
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
        .onDisappear { forms?.save() }
    }

    @ViewBuilder
    private var content: some View {
        if let document, let pdf, let ink {
            PageCanvasView(
                coordinator: ink, forms: forms, pdf: pdf, isDrawing: isDrawing, isHorizontal: isHorizontal,
                showsThumbnails: showsThumbnails, hasWideMargin: document.hasWideMargin, pageCount: document.pageCount
            )
            .ignoresSafeArea(edges: .bottom)
            .overlay { SignaturePlacementOverlay(signature: $placingSignature, ink: ink) }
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
                Menu {
                    Button("Add Page at End", systemImage: "plus.rectangle.portrait") { addPage(afterCurrentPage: false) }
                    Button("Insert Page After This One", systemImage: "rectangle.portrait.badge.plus") {
                        addPage(afterCurrentPage: true)
                    }
                } label: {
                    Label("Add Page", systemImage: "plus")
                } primaryAction: {
                    addPage(afterCurrentPage: false)
                }
            }
            Menu {
                Toggle("Scroll Horizontally", systemImage: "arrow.left.and.right", isOn: $isHorizontal)
                Toggle("Wide Margin", systemImage: "rectangle.righthalf.inset.filled", isOn: wideMargin)
            } label: {
                Label("View Options", systemImage: "ellipsis.circle")
            }
            SignaturesButton { placingSignature = $0 }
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
            let loaded = try ReaderDocument.load(found, files: library.files)
            forms = FormCoordinator(pdf: loaded, documentID: found.id, library: library)
            pdf = loaded
            ink = InkCoordinator(documentID: found.id, library: library)
            document = found
            library.markOpened(found)
        } catch {
            loadError = error.localizedDescription
        }
    }

    /// The "+" button appends; holding it offers inserting after the page on screen.
    private func addPage(afterCurrentPage: Bool) {
        guard let document, let count = ink?.addNotebookPage(document, afterCurrentPage: afterCurrentPage) else { return }
        self.document?.pageCount = count
    }
}
