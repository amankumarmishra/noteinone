import NoteinoneCore
import PDFKit
import PencilKit
import SwiftUI

/// PDFKit pages with a PencilKit canvas over each visible page. PDFKit creates a page's canvas when it
/// scrolls in and drops it when it scrolls out, so memory stays flat however long the document is.
struct PageCanvasView: UIViewRepresentable {
    let documentID: UUID
    let pdf: PDFDocument
    let isDrawing: Bool
    let isHorizontal: Bool
    let showsThumbnails: Bool
    let hasWideMargin: Bool
    /// Passed so a notebook page added while the margin is wide gets widened too.
    let pageCount: Int
    let library: LibraryModel

    func makeCoordinator() -> InkCoordinator {
        InkCoordinator(documentID: documentID, library: library)
    }

    func makeUIView(context: Context) -> ReaderContainerView {
        let container = ReaderContainerView()
        let pdfView = container.pdfView
        pdfView.pageOverlayViewProvider = context.coordinator
        pdfView.document = pdf
        context.coordinator.pdfView = pdfView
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
    let pdfView = PDFView()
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
    /// Canvases of the pages on screen, by page index.
    private var canvases: [Int: PKCanvasView] = [:]
    /// Unsaved pages, each with a short debounce so a save doesn't run on every stroke.
    private var pendingSaves: [Int: Task<Void, Never>] = [:]
    /// Each page's own boxes, kept so the wide margin can be removed again.
    private var originalBoxes: [Int: (media: CGRect, crop: CGRect)] = [:]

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
        canvas.tag = index // shortcut: page index identifies the ink file; revisit when pages can be reordered (M3).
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
        canvases[index] = canvas
        return canvas
    }

    func pdfView(_ view: PDFView, willEndDisplayingOverlayView overlayView: UIView, for page: PDFPage) {
        guard let canvas = overlayView as? PKCanvasView else { return }
        if pendingSaves[canvas.tag] != nil { save(page: canvas.tag) }
        toolPicker.removeObserver(canvas)
        canvases[canvas.tag] = nil
    }

    func canvasViewDrawingDidChange(_ canvasView: PKCanvasView) {
        let page = canvasView.tag
        pendingSaves[page]?.cancel()
        pendingSaves[page] = Task { [weak self] in
            try? await Task.sleep(for: .seconds(1))
            guard !Task.isCancelled else { return }
            self?.save(page: page)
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
        for page in pendingSaves.keys {
            save(page: page)
        }
    }

    private func save(page: Int) {
        pendingSaves.removeValue(forKey: page)?.cancel()
        guard let drawing = canvases[page]?.drawing else { return }
        do {
            try library.files.saveInk(drawing.strokes.isEmpty ? nil : drawing.dataRepresentation(), for: documentID, page: page)
            library.markEdited(documentID)
        } catch {
            library.errorMessage = "The ink on page \(page + 1) couldn't be saved: \(error.localizedDescription)"
        }
    }

    // MARK: Modes

    func setDrawing(_ isOn: Bool, responder: UIResponder) {
        guard isOn != isDrawing else { return }
        isDrawing = isOn
        pdfView?.isInMarkupMode = isOn
        for canvas in canvases.values {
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
            let original = originalBoxes[index] ?? (page.bounds(for: .mediaBox), page.bounds(for: .cropBox))
            originalBoxes[index] = original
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
}
