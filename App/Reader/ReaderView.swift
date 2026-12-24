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
    @State private var markup: MarkupController?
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
        if let document, let pdf, let ink, let markup {
            HStack(spacing: 0) {
                if showsThumbnails {
                    PageSidebar(
                        coordinator: ink, pdf: pdf, pages: document.pages, hasWideMargin: document.hasWideMargin
                    ) { self.document = $0 }
                    Divider()
                }
                PageCanvasView(
                    coordinator: ink, forms: forms, markup: markup, pdf: pdf, isDrawing: isDrawing, isHorizontal: isHorizontal,
                    hasWideMargin: document.hasWideMargin, pageCount: document.pageCount
                )
                .overlay { SignaturePlacementOverlay(signature: $placingSignature, ink: ink) }
            }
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
            RecognitionStatus(documentID: documentID)
            Menu {
                Menu("Add Page at End", systemImage: "plus.rectangle.portrait") {
                    PageTemplateButtons { addPage($0, afterCurrentPage: false) }
                }
                Menu("Insert Page After This One", systemImage: "rectangle.portrait.badge.plus") {
                    PageTemplateButtons { addPage($0, afterCurrentPage: true) }
                }
            } label: {
                Label("Add Page", systemImage: "plus")
            } primaryAction: {
                addPage(document?.template ?? .blank, afterCurrentPage: false)
            }
            if let document {
                ExportButton(document: document, files: library.files) { ink?.saveAll() }
            }
            Menu {
                Toggle("Scroll Horizontally", systemImage: "arrow.left.and.right", isOn: $isHorizontal)
                Toggle("Wide Margin", systemImage: "rectangle.righthalf.inset.filled", isOn: wideMargin)
            } label: {
                Label("View Options", systemImage: "ellipsis.circle")
            }
            SignaturesButton { placingSignature = $0 }
            if let markup {
                MarkupMenu(markup: markup)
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
            let loaded = try ReaderDocument.load(found, files: library.files)
            forms = FormCoordinator(pdf: loaded, documentID: found.id, library: library)
            pdf = loaded
            ink = InkCoordinator(documentID: found.id, library: library)
            markup = MarkupController(documentID: found.id, library: library)
            document = found
            library.markOpened(found)
            library.textRecognizer.enqueue(found.id)
        } catch {
            loadError = error.localizedDescription
        }
    }

    /// The "+" button appends a page in the notebook's template; holding it offers a template and inserting
    /// after the page on screen.
    private func addPage(_ template: PageTemplate, afterCurrentPage: Bool) {
        guard let ink, let pdf else { return }
        let index = afterCurrentPage ? (ink.currentPageIndex ?? pdf.pageCount - 1) + 1 : pdf.pageCount
        if let updated = ink.insertPage(template, at: index) { document = updated }
    }
}
