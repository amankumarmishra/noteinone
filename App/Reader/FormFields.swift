import NoteinoneCore
import PDFKit
import UIKit

/// Keeps what the user fills into a PDF's form fields in `form.json` beside the original, which is never rewritten.
/// Saved values are applied when the document opens; changes are saved shortly after the user taps or finishes typing,
/// when the reader closes and when the app goes to the background.
@MainActor
final class FormCoordinator: NSObject, UIGestureRecognizerDelegate {
    /// The PDF name for an unchecked box, stored for buttons that are off.
    private static let off = "Off"

    private let documentID: UUID
    private let library: LibraryModel
    private let fields: [PDFAnnotation]
    /// The values on disk, so a save only writes when something changed.
    private var saved: [String: String]
    private var pendingSave: Task<Void, Never>?

    /// Returns nil when the PDF has no fillable fields, or when its saved values can't be read,
    /// so a later save can't overwrite them.
    init?(pdf: PDFDocument, documentID: UUID, library: LibraryModel) {
        let fields = Self.fields(in: pdf)
        guard !fields.isEmpty else { return nil }
        do {
            Self.apply(try library.files.loadFormValues(for: documentID), to: fields)
        } catch {
            library.errorMessage = "The filled-in form couldn't be loaded: \(error.localizedDescription)"
            return nil
        }
        self.documentID = documentID
        self.library = library
        self.fields = fields
        saved = Self.values(of: fields)
        super.init()
        let center = NotificationCenter.default
        center.addObserver(self, selector: #selector(save), name: UIScene.didEnterBackgroundNotification, object: nil)
        center.addObserver(self, selector: #selector(scheduleSave), name: UITextField.textDidEndEditingNotification, object: nil)
        center.addObserver(self, selector: #selector(scheduleSave), name: UITextView.textDidEndEditingNotification, object: nil)
    }

    /// PDFKit has no change callback for widgets, so any tap on the pages (a box ticked, a field left) triggers a check.
    func observeEdits(in pdfView: PDFView) {
        let tap = UITapGestureRecognizer(target: self, action: #selector(scheduleSave))
        tap.cancelsTouchesInView = false
        tap.delegate = self
        pdfView.addGestureRecognizer(tap)
    }

    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
        // Fields can't be edited while drawing, so strokes are left alone.
        (gestureRecognizer.view as? PDFView)?.isInMarkupMode != true
    }

    func gestureRecognizer(
        _ gestureRecognizer: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer
    ) -> Bool {
        true
    }

    @objc private func scheduleSave() {
        pendingSave?.cancel()
        pendingSave = Task { [weak self] in
            try? await Task.sleep(for: .seconds(1))
            guard !Task.isCancelled else { return }
            self?.save()
        }
    }

    @objc func save() {
        pendingSave?.cancel()
        pendingSave = nil
        let values = Self.values(of: fields)
        guard values != saved else { return }
        do {
            try library.files.saveFormValues(values, for: documentID)
            saved = values
            library.markEdited(documentID)
        } catch {
            library.errorMessage = "The filled-in form couldn't be saved: \(error.localizedDescription)"
        }
    }

    // MARK: Field values

    private static func fields(in pdf: PDFDocument) -> [PDFAnnotation] {
        // Only a PDF with an AcroForm has fields, so other documents skip reading every page's annotations.
        var form: CGPDFDictionaryRef?
        guard let catalog = pdf.documentRef?.catalog, CGPDFDictionaryGetDictionary(catalog, "AcroForm", &form) else { return [] }
        return (0..<pdf.pageCount).compactMap(pdf.page(at:)).flatMap(\.annotations).filter { field in
            guard field.fieldName != nil else { return false }
            switch field.widgetFieldType {
            case .text, .choice: return true
            case .button: return field.widgetControlType != .pushButtonControl
            default: return false
            }
        }
    }

    /// Text and choice fields store their text. A checkbox or radio group stores the on-state name of its selected
    /// widget, which tells the buttons of one group apart, or "Off".
    private static func values(of fields: [PDFAnnotation]) -> [String: String] {
        var values: [String: String] = [:]
        for field in fields {
            guard let name = field.fieldName else { continue }
            if field.widgetFieldType == .button {
                if field.buttonWidgetState == .onState {
                    values[name] = field.buttonWidgetStateString
                } else if values[name] == nil {
                    values[name] = off
                }
            } else {
                values[name] = field.widgetStringValue ?? ""
            }
        }
        return values
    }

    private static func apply(_ values: [String: String], to fields: [PDFAnnotation]) {
        for field in fields {
            guard let name = field.fieldName, let value = values[name] else { continue }
            if field.widgetFieldType == .button {
                field.buttonWidgetState = value == field.buttonWidgetStateString ? .onState : .offState
            } else {
                field.widgetStringValue = value
            }
        }
    }
}
