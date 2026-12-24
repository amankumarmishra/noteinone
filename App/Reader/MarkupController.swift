import NoteinoneCore
import PDFKit
import SwiftUI

/// Text markup, sticky notes, text boxes and callouts on the reader's pages. Every change is saved straight away
/// to the page's markup file, then shown by replacing that markup's PDF annotations; the imported PDF is never touched.
@MainActor @Observable
final class MarkupController: NSObject, UIGestureRecognizerDelegate {
    /// Colour of new markup.
    var colour: Swatch = .yellow

    @ObservationIgnored private let documentID: UUID
    @ObservationIgnored private let library: LibraryModel
    @ObservationIgnored private weak var pdfView: PDFView?
    @ObservationIgnored private var drag: Drag?

    /// A note, text box or callout being moved, or a callout's arrow tip being re-aimed.
    private struct Drag {
        let page: PDFPage
        let original: PageAnnotation
        /// In page space.
        let start: CGPoint
        let movesAnchor: Bool

        func moved(to point: CGPoint) -> PageAnnotation {
            let across = point.x - start.x, down = point.y - start.y
            var moved = original
            if movesAnchor {
                moved.anchor = original.anchor.map { CGPoint(x: $0.x + across, y: $0.y + down) }
            } else {
                moved.bounds = original.bounds.offsetBy(dx: across, dy: down)
            }
            return moved
        }
    }

    init(documentID: UUID, library: LibraryModel) {
        self.documentID = documentID
        self.library = library
        super.init()
    }

    func attach(to pdfView: MarkupPDFView) {
        self.pdfView = pdfView
        pdfView.markup = self
        let tap = UITapGestureRecognizer(target: self, action: #selector(tapped))
        let press = UILongPressGestureRecognizer(target: self, action: #selector(pressed))
        // Shorter than PDFKit's text-selection press, so pressing on markup moves it instead of selecting text under it.
        press.minimumPressDuration = 0.25
        for gesture in [tap, press] as [UIGestureRecognizer] {
            gesture.delegate = self
            pdfView.addGestureRecognizer(gesture)
        }
    }

    // MARK: Adding

    /// Marks the selected text with one annotation per page, holding a rect for each line.
    func markSelection(_ kind: PageAnnotation.Kind) {
        guard let pdfView, let selection = pdfView.currentSelection, selection.string?.isEmpty == false else {
            library.errorMessage = "Select some text in the PDF first."
            return
        }
        let lines = selection.selectionsByLine()
            .flatMap { line in line.pages.map { page in (page: page, rect: line.bounds(for: page)) } }
            .filter { !$0.rect.isEmpty }
        for pageLines in Dictionary(grouping: lines, by: { ObjectIdentifier($0.page) }).values {
            guard let page = pageLines.first?.page, let first = pageLines.first?.rect else { continue }
            let rects = pageLines.map(\.rect)
            save(PageAnnotation(kind: kind, colour: colour, bounds: rects.reduce(first) { $0.union($1) }, lines: rects), on: page)
        }
        pdfView.clearSelection()
    }

    /// Asks for the text of a new note, text box or callout, then places it in the middle of the page on screen.
    func add(_ kind: PageAnnotation.Kind) {
        guard let pdfView, let page = pdfView.currentPage, let index = pdfView.document?.index(for: page) else { return }
        let pageBounds = page.bounds(for: pdfView.displayBox)
        let centre = pdfView.convert(CGPoint(x: pdfView.bounds.midX, y: pdfView.bounds.midY), to: page)
        let size = kind == .note ? CGSize(width: 24, height: 24) : CGSize(width: 200, height: 32)
        // Clamped so it lands on the page even when the middle of the screen is between pages.
        let bounds = CGRect(
            x: min(max(centre.x - size.width / 2, pageBounds.minX), pageBounds.maxX - size.width),
            y: min(max(centre.y - size.height / 2, pageBounds.minY), pageBounds.maxY - size.height),
            width: size.width, height: size.height
        )
        let anchor = kind == .callout
            ? CGPoint(x: max(bounds.minX - 40, pageBounds.minX), y: max(bounds.minY - 40, pageBounds.minY))
            : nil
        editText(of: PageAnnotation(kind: kind, colour: colour, bounds: bounds, anchor: anchor), onPage: index)
    }

    // MARK: Gestures

    func gestureRecognizerShouldBegin(_ gesture: UIGestureRecognizer) -> Bool {
        guard let pdfView, let hit = markup(at: gesture.location(in: pdfView)) else { return false }
        return gesture is UITapGestureRecognizer || !hit.annotation.kind.isTextMarkup
    }

    /// Tapping markup offers to edit its text or delete it; a sticky note shows its text here.
    @objc private func tapped(_ gesture: UITapGestureRecognizer) {
        guard let pdfView, let (page, annotation) = markup(at: gesture.location(in: pdfView)),
              let index = pdfView.document?.index(for: page) else { return }
        let sheet = UIAlertController(
            title: annotation.kind.title, message: annotation.text.isEmpty ? nil : annotation.text, preferredStyle: .actionSheet
        )
        if !annotation.kind.isTextMarkup {
            sheet.addAction(UIAlertAction(title: "Edit Text", style: .default) { [weak self] _ in
                self?.editText(of: annotation, onPage: index)
            })
        }
        sheet.addAction(UIAlertAction(title: "Delete", style: .destructive) { [weak self] _ in
            guard let self, let page = pdfView.document?.page(at: index) else { return }
            delete(annotation, on: page)
        })
        sheet.addAction(UIAlertAction(title: "Cancel", style: .cancel))
        sheet.popoverPresentationController?.sourceView = pdfView
        sheet.popoverPresentationController?.sourceRect = CGRect(origin: gesture.location(in: pdfView), size: .zero)
        present(sheet)
    }

    /// Press and drag moves a note, text box or callout; starting on a callout's arrow tip re-aims the arrow.
    @objc private func pressed(_ gesture: UILongPressGestureRecognizer) {
        guard let pdfView else { return }
        let point = gesture.location(in: pdfView)
        switch gesture.state {
        case .began:
            guard let (page, annotation) = markup(at: point) else { return }
            let start = pdfView.convert(point, to: page)
            let tipDistance = annotation.anchor.map { hypot($0.x - start.x, $0.y - start.y) } ?? .infinity
            drag = Drag(page: page, original: annotation, start: start, movesAnchor: tipDistance < 24)
        case .changed:
            guard let drag else { return }
            show(drag.moved(to: pdfView.convert(point, to: drag.page)), on: drag.page)
        case .ended:
            guard let drag else { return }
            self.drag = nil
            if !save(drag.moved(to: pdfView.convert(point, to: drag.page)), on: drag.page) {
                show(drag.original, on: drag.page)
            }
        default:
            if let drag { show(drag.original, on: drag.page) }
            drag = nil
        }
    }

    /// The user's markup under a point in the PDF view. Nothing is hit while drawing, so the Pencil only inks.
    private func markup(at point: CGPoint) -> (page: PDFPage, annotation: PageAnnotation)? {
        guard let pdfView, !pdfView.isInMarkupMode, let page = pdfView.page(for: point, nearest: false),
              let id = page.annotation(at: pdfView.convert(point, to: page))?.markupID,
              let index = pdfView.document?.index(for: page),
              let annotation = try? library.files.loadAnnotations(for: documentID, page: index).first(where: { $0.id == id })
        else { return nil }
        return (page, annotation)
    }

    // MARK: Text

    private func editText(of annotation: PageAnnotation, onPage index: Int) {
        let alert = UIAlertController(title: annotation.kind.title, message: nil, preferredStyle: .alert)
        alert.addTextField { field in
            field.text = annotation.text
            field.placeholder = "Text"
            field.autocapitalizationType = .sentences
        }
        alert.addAction(UIAlertAction(title: "Cancel", style: .cancel))
        alert.addAction(UIAlertAction(title: "Done", style: .default) { [weak self, weak alert] _ in
            self?.commitText(alert?.textFields?.first?.text ?? "", of: annotation, onPage: index)
        })
        present(alert)
    }

    private func commitText(_ text: String, of annotation: PageAnnotation, onPage index: Int) {
        guard let page = pdfView?.document?.page(at: index) else { return }
        var edited = annotation
        edited.text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        // A text box without text would be invisible, with no way to find it again.
        guard !edited.text.isEmpty || edited.kind == .note else { return delete(annotation, on: page) }
        if edited.kind != .note {
            edited.bounds = Self.fitting(edited.text, in: edited.bounds)
        }
        save(edited, on: page)
    }

    /// The box resized to the height of its text, keeping its top edge (page space has a bottom-left origin).
    private static func fitting(_ text: String, in box: CGRect) -> CGRect {
        let textHeight = (text as NSString).boundingRect(
            with: CGSize(width: box.width - 8, height: .greatestFiniteMagnitude),
            options: .usesLineFragmentOrigin, attributes: [.font: PageAnnotation.textFont], context: nil
        ).height
        let height = textHeight.rounded(.up) + 12
        return CGRect(x: box.minX, y: box.maxY - height, width: box.width, height: height)
    }

    private func present(_ controller: UIViewController) {
        var presenter = pdfView?.window?.rootViewController
        while let presented = presenter?.presentedViewController {
            presenter = presented
        }
        presenter?.present(controller, animated: true)
    }

    // MARK: Storage

    /// Adds the markup, or replaces its stored version, and shows it. Returns false when it couldn't be saved.
    @discardableResult
    private func save(_ annotation: PageAnnotation, on page: PDFPage) -> Bool {
        let saved = update(page) { stored in
            if let index = stored.firstIndex(where: { $0.id == annotation.id }) {
                stored[index] = annotation
            } else {
                stored.append(annotation)
            }
        }
        if saved { show(annotation, on: page) }
        return saved
    }

    private func delete(_ annotation: PageAnnotation, on page: PDFPage) {
        guard update(page, { $0.removeAll { $0.id == annotation.id } }) else { return }
        hide(annotation.id, on: page)
    }

    /// Reads the page's markup file, applies `change` and writes it back. The file is the only copy kept,
    /// so page numbers are looked up at save time and stay right after pages are inserted.
    private func update(_ page: PDFPage, _ change: (inout [PageAnnotation]) -> Void) -> Bool {
        guard let index = page.document?.index(for: page) else { return false }
        do {
            var stored = try library.files.loadAnnotations(for: documentID, page: index)
            change(&stored)
            try library.files.saveAnnotations(stored, for: documentID, page: index)
            library.markEdited(documentID)
            return true
        } catch {
            library.errorMessage = "The markup on page \(index + 1) couldn't be saved: \(error.localizedDescription)"
            return false
        }
    }

    private func show(_ annotation: PageAnnotation, on page: PDFPage) {
        hide(annotation.id, on: page)
        for shown in annotation.pdfAnnotations {
            page.addAnnotation(shown)
        }
    }

    private func hide(_ id: UUID, on page: PDFPage) {
        for shown in page.annotations where shown.markupID == id {
            page.removeAnnotation(shown)
        }
    }
}

/// The reader's PDF view. Adds the text markup commands to the menu shown over selected text.
final class MarkupPDFView: PDFView {
    weak var markup: MarkupController?

    override func buildMenu(with builder: any UIMenuBuilder) {
        super.buildMenu(with: builder)
        guard builder.system == .context, let markup else { return }
        let actions = PageAnnotation.Kind.textMarkup.map { kind in
            UIAction(title: kind.title, image: UIImage(systemName: kind.symbol)) { _ in markup.markSelection(kind) }
        }
        builder.insertChild(UIMenu(options: .displayInline, children: actions), atStartOfMenu: .root)
    }
}
