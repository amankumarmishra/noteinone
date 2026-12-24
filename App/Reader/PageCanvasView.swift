import NoteinoneCore
import PDFKit
import PencilKit
import SwiftUI

/// PDFKit pages with a PencilKit canvas over each visible page. PDFKit creates a page's canvas when it
/// scrolls in and drops it when it scrolls out, so memory stays flat however long the document is.
struct PageCanvasView: UIViewRepresentable {
    /// Owned by the reader, which also asks it to insert pages.
    let coordinator: InkCoordinator
    let markup: MarkupController
    let pdf: PDFDocument
    let isDrawing: Bool
    let isHorizontal: Bool
    let showsThumbnails: Bool
    let hasWideMargin: Bool
    /// Passed so a notebook page added while the margin is wide gets widened too.
    let pageCount: Int

    func makeCoordinator() -> InkCoordinator {
        coordinator
    }

    func makeUIView(context: Context) -> ReaderContainerView {
        let container = ReaderContainerView()
        let pdfView = container.pdfView
        pdfView.pageOverlayViewProvider = context.coordinator
        pdfView.document = pdf
        context.coordinator.pdfView = pdfView
        markup.attach(to: pdfView)
        return container
    }

    func updateUIView(_ container: ReaderContainerView, context: Context) {
        let pdfView = container.pdfView
        let direction: PDFDisplayDirection = isHorizontal ? .horizontal : .vertical
        if pdfView.displayDirection != direction {
            pdfView.displayDirection = direction
            pdfView.layoutDocumentView()
        }
        container.thumbnailView.isHidden = !showsThumbnails
        context.coordinator.setWideMargin(hasWideMargin)
        context.coordinator.setDrawing(isDrawing, responder: container)
    }

    static func dismantleUIView(_ container: ReaderContainerView, coordinator: InkCoordinator) {
        coordinator.saveAll()
    }
}

/// Hosts the page view and its thumbnail strip. It is also the tool picker's first responder,
/// so the picker stays up while page canvases come and go during scrolling.
final class ReaderContainerView: UIView {
    let pdfView = MarkupPDFView()
    let thumbnailView = PDFThumbnailView()

    override init(frame: CGRect) {
        super.init(frame: frame)
        pdfView.autoScales = true
        pdfView.displayMode = .singlePageContinuous
        pdfView.backgroundColor = .secondarySystemBackground
        thumbnailView.pdfView = pdfView
        thumbnailView.layoutMode = .vertical
        thumbnailView.thumbnailSize = CGSize(width: 72, height: 96)
        thumbnailView.backgroundColor = .systemBackground
        thumbnailView.widthAnchor.constraint(equalToConstant: 104).isActive = true

        let stack = UIStackView(arrangedSubviews: [thumbnailView, pdfView])
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: topAnchor),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor),
            stack.leadingAnchor.constraint(equalTo: leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor)
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    override var canBecomeFirstResponder: Bool { true }
}

@MainActor
final class InkCoordinator: NSObject, @preconcurrency PDFPageOverlayViewProvider, PKCanvasViewDelegate {
    private let documentID: UUID
    private let library: LibraryModel
    private let toolPicker = PKToolPicker()
    weak var pdfView: PDFView?
    private var isDrawing = false
    private var hasWideMargin = false
    /// Pages on screen and their canvases. Keyed by page object, not number, so inserting a page
    /// doesn't attach ink to the wrong page; the page number is looked up when saving.
    private var visible: [ObjectIdentifier: (page: PDFPage, canvas: PKCanvasView)] = [:]
    /// Unsaved pages, each with a short debounce so a save doesn't run on every stroke.
    private var pendingSaves: [ObjectIdentifier: Task<Void, Never>] = [:]
    /// Each page's own boxes, kept so the wide margin can be removed again.
    private var originalBoxes: [ObjectIdentifier: (media: CGRect, crop: CGRect)] = [:]
    /// When the current ink stroke began, so the next drawing change is known to be that stroke and not an undo.
    private var inkStrokeBegan: Date?

    init(documentID: UUID, library: LibraryModel) {
        self.documentID = documentID
        self.library = library
        super.init()
        NotificationCenter.default.addObserver(
            self, selector: #selector(saveAll), name: UIScene.didEnterBackgroundNotification, object: nil
        )
    }

    // MARK: Overlays

    func pdfView(_ view: PDFView, overlayViewFor page: PDFPage) -> UIView? {
        guard let index = view.document?.index(for: page) else { return nil }
        let canvas = PKCanvasView()
        canvas.backgroundColor = .clear
        canvas.isOpaque = false
        canvas.drawingPolicy = .default
        canvas.isScrollEnabled = false
        do {
            if let data = try library.files.loadInk(for: documentID, page: index) {
                canvas.drawing = try PKDrawing(data: data)
            }
        } catch {
            library.errorMessage = "The ink on page \(index + 1) couldn't be loaded: \(error.localizedDescription)"
        }
        canvas.delegate = self // after loading, so loading isn't mistaken for an edit
        canvas.tool = currentTool
        canvas.isUserInteractionEnabled = isDrawing
        toolPicker.addObserver(canvas)
        visible[ObjectIdentifier(page)] = (page, canvas)
        return canvas
    }

    func pdfView(_ view: PDFView, willEndDisplayingOverlayView overlayView: UIView, for page: PDFPage) {
        let key = ObjectIdentifier(page)
        if pendingSaves[key] != nil { save(key) }
        if let canvas = overlayView as? PKCanvasView { toolPicker.removeObserver(canvas) }
        visible[key] = nil
    }

    func canvasViewDidBeginUsingTool(_ canvasView: PKCanvasView) {
        inkStrokeBegan = canvasView.tool is PKInkingTool ? .now : nil
    }

    func canvasViewDrawingDidChange(_ canvasView: PKCanvasView) {
        guard let key = visible.first(where: { $0.value.canvas === canvasView })?.key else { return }
        if let began = inkStrokeBegan {
            inkStrokeBegan = nil
            straightenHeldStroke(on: canvasView, begunAt: began)
        }
        pendingSaves[key]?.cancel()
        pendingSaves[key] = Task { [weak self] in
            try? await Task.sleep(for: .seconds(1))
            guard !Task.isCancelled else { return }
            self?.save(key)
        }
    }

    /// Hold-to-snap: a pen or marker stroke that ended with the Pencil held still becomes a straight line.
    private func straightenHeldStroke(on canvas: PKCanvasView, begunAt began: Date) {
        // The stroke's creation date is the touch's, a moment before the delegate hears of it.
        guard let stroke = canvas.drawing.strokes.last, stroke.path.creationDate > began.addingTimeInterval(-1),
              let straight = canvas.drawing.straighteningLastStroke(liftedAt: .now) else { return }
        replaceDrawing(of: canvas, with: straight)
    }

    /// Undoing puts the previous drawing back, so the first undo after a snap restores the freehand stroke.
    private func replaceDrawing(of canvas: PKCanvasView, with drawing: PKDrawing) {
        let previous = canvas.drawing
        canvas.drawing = drawing
        canvas.undoManager?.registerUndo(withTarget: canvas) { [weak self] canvas in
            self?.replaceDrawing(of: canvas, with: previous)
        }
    }

    /// The picker's selection. A canvas added as an observer only hears about later changes, so new canvases start from this.
    private var currentTool: any PKTool {
        switch toolPicker.selectedToolItem {
        case let item as PKToolPickerInkingItem: item.inkingTool
        case let item as PKToolPickerEraserItem: item.eraserTool
        case let item as PKToolPickerLassoItem: item.lassoTool
        default: PKInkingTool(.pen)
        }
    }

    // MARK: Saving

    @objc func saveAll() {
        for key in pendingSaves.keys {
            save(key)
        }
    }

    private func save(_ key: ObjectIdentifier) {
        pendingSaves.removeValue(forKey: key)?.cancel()
        guard let (page, canvas) = visible[key], let pdf = page.document else { return }
        let index = pdf.index(for: page)
        let drawing = canvas.drawing
        do {
            try library.files.saveInk(drawing.strokes.isEmpty ? nil : drawing.dataRepresentation(), for: documentID, page: index)
            library.markEdited(documentID)
        } catch {
            library.errorMessage = "The ink on page \(index + 1) couldn't be saved: \(error.localizedDescription)"
        }
    }

    // MARK: Modes

    func setDrawing(_ isOn: Bool, responder: UIResponder) {
        guard isOn != isDrawing else { return }
        isDrawing = isOn
        pdfView?.isInMarkupMode = isOn
        for (_, canvas) in visible.values {
            canvas.isUserInteractionEnabled = isOn
        }
        toolPicker.setVisible(isOn, forFirstResponder: responder)
        if isOn { responder.becomeFirstResponder() } else { responder.resignFirstResponder() }
    }

    /// Widens every page to the right by half its width. Ink coordinates don't move, because the left edge stays put.
    func setWideMargin(_ isOn: Bool) {
        guard let pdfView, let pdf = pdfView.document,
              isOn != hasWideMargin || (isOn && originalBoxes.count != pdf.pageCount) else { return }
        hasWideMargin = isOn
        for index in 0..<pdf.pageCount {
            guard let page = pdf.page(at: index) else { continue }
            let key = ObjectIdentifier(page)
            let original = originalBoxes[key] ?? (page.bounds(for: .mediaBox), page.bounds(for: .cropBox))
            originalBoxes[key] = original
            if isOn {
                var crop = original.crop
                crop.size.width *= 1.5
                page.setBounds(original.media.union(crop), for: .mediaBox)
                page.setBounds(crop, for: .cropBox)
            } else {
                page.setBounds(original.media, for: .mediaBox)
                page.setBounds(original.crop, for: .cropBox)
            }
        }
        pdfView.layoutDocumentView()
    }

    // MARK: Notebook pages

    /// Adds a page in the notebook's style at the end, or right after the page on screen,
    /// and scrolls to it. Returns the new page count, or nil when it couldn't be saved.
    func addNotebookPage(_ document: Document, afterCurrentPage: Bool) -> Int? {
        guard let pdfView, let pdf = pdfView.document else { return nil }
        var index = pdf.pageCount
        if afterCurrentPage, let current = pdfView.currentPage {
            index = pdf.index(for: current) + 1
        }
        guard let count = library.insertNotebookPage(document.id, at: index, pageCount: pdf.pageCount) else { return nil }
        let page = ReaderDocument.notebookPage(document)
        pdf.insert(page, at: index)
        pdfView.go(to: page)
        return count
    }
}
