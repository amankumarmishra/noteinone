import NoteinoneCore
import PDFKit
import PencilKit
import SwiftUI

/// The header's signature button: a popover with the saved signatures. Picking one hands it to the reader to place.
struct SignaturesButton: View {
    let onPick: (PKDrawing) -> Void
    @State private var isPresented = false

    var body: some View {
        Button { isPresented = true } label: {
            Label("Signatures", systemImage: "signature")
        }
        .popover(isPresented: $isPresented) {
            SignatureLibraryView { drawing in
                isPresented = false
                onPick(drawing)
            }
        }
    }
}

private struct SavedSignature: Identifiable {
    let id: UUID
    let drawing: PKDrawing
}

private struct SignatureLibraryView: View {
    @Environment(LibraryModel.self) private var library
    @Environment(\.displayScale) private var displayScale
    let onPick: (PKDrawing) -> Void
    @State private var signatures: [SavedSignature] = []
    @State private var isDrawingNew = false

    var body: some View {
        NavigationStack {
            List {
                ForEach(Array(signatures.enumerated()), id: \.element.id) { number, signature in
                    Button { onPick(signature.drawing) } label: {
                        Image(uiImage: signature.drawing.image(from: signature.drawing.bounds, scale: displayScale))
                            .resizable()
                            .scaledToFit()
                            .frame(maxWidth: .infinity, maxHeight: 64)
                            .padding(.vertical, 4)
                    }
                    .accessibilityLabel("Signature \(number + 1)")
                    .accessibilityHint("Places this signature on a page")
                }
                .onDelete(perform: delete)
            }
            .overlay {
                if signatures.isEmpty {
                    ContentUnavailableView(
                        "No Signatures", systemImage: "signature",
                        description: Text("Draw your signature once, then sign any page.")
                    )
                }
            }
            .navigationTitle("Signatures")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                Button("New Signature", systemImage: "plus") { isDrawingNew = true }
            }
        }
        .frame(minWidth: 320, minHeight: 360)
        .sheet(isPresented: $isDrawingNew) {
            SignaturePad(onSave: save)
        }
        .task { reload() }
    }

    private func reload() {
        let files = library.files
        do {
            signatures = try files.signatureIDs().compactMap { id in
                do {
                    return SavedSignature(id: id, drawing: try PKDrawing(data: files.loadSignature(id)))
                } catch {
                    library.errorMessage = "A saved signature couldn't be loaded: \(error.localizedDescription)"
                    return nil
                }
            }
        } catch {
            library.errorMessage = "Your signatures couldn't be loaded: \(error.localizedDescription)"
        }
    }

    private func save(_ drawing: PKDrawing) {
        do {
            try library.files.saveSignature(drawing.dataRepresentation(), as: UUID())
        } catch {
            library.errorMessage = "The signature couldn't be saved: \(error.localizedDescription)"
        }
        reload()
    }

    private func delete(at offsets: IndexSet) {
        for index in offsets {
            do {
                try library.files.removeSignature(signatures[index].id)
            } catch {
                library.errorMessage = "The signature couldn't be deleted: \(error.localizedDescription)"
            }
        }
        reload()
    }
}

/// A blank pad to sign on with the Pencil.
private struct SignaturePad: View {
    @Environment(\.dismiss) private var dismiss
    let onSave: (PKDrawing) -> Void
    @State private var drawing = PKDrawing()

    var body: some View {
        NavigationStack {
            SignatureCanvas(drawing: $drawing)
                .background(alignment: .bottom) {
                    VStack(spacing: 8) {
                        Rectangle().fill(.secondary).frame(height: 1)
                        Text("Sign above the line").font(.footnote).foregroundStyle(.secondary)
                    }
                    .padding(.horizontal, 40)
                    .padding(.bottom, 80)
                    .accessibilityHidden(true)
                }
                .navigationTitle("New Signature")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Cancel") { dismiss() }
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Save") {
                            onSave(drawing)
                            dismiss()
                        }
                        .disabled(drawing.strokes.isEmpty)
                    }
                    ToolbarItem(placement: .bottomBar) {
                        Button("Clear", systemImage: "trash") { drawing = PKDrawing() }
                            .disabled(drawing.strokes.isEmpty)
                    }
                }
        }
    }
}

private struct SignatureCanvas: UIViewRepresentable {
    @Binding var drawing: PKDrawing

    func makeCoordinator() -> Coordinator {
        Coordinator(drawing: $drawing)
    }

    func makeUIView(context: Context) -> PKCanvasView {
        let canvas = PKCanvasView()
        canvas.backgroundColor = .clear
        canvas.isOpaque = false
        canvas.isScrollEnabled = false
        canvas.drawingPolicy = .default
        canvas.tool = PKInkingTool(.pen, color: .black, width: 4)
        canvas.delegate = context.coordinator
        canvas.accessibilityLabel = "Signature pad"
        canvas.accessibilityHint = "Sign here with Apple Pencil"
        return canvas
    }

    func updateUIView(_ canvas: PKCanvasView, context: Context) {
        if drawing.strokes.isEmpty, !canvas.drawing.strokes.isEmpty {
            canvas.drawing = drawing
        }
    }

    @MainActor
    final class Coordinator: NSObject, PKCanvasViewDelegate {
        private let drawing: Binding<PKDrawing>

        init(drawing: Binding<PKDrawing>) {
            self.drawing = drawing
        }

        func canvasViewDrawingDidChange(_ canvasView: PKCanvasView) {
            drawing.wrappedValue = canvasView.drawing
        }
    }
}

/// While a signature is picked, covers the pages so the next tap places it where the finger lands.
struct SignaturePlacementOverlay: View {
    @Binding var signature: PKDrawing?
    let ink: InkCoordinator?

    var body: some View {
        if let drawing = signature {
            Color.clear
                .contentShape(.rect)
                .onTapGesture(coordinateSpace: .global) { point in
                    if ink?.place(drawing, atWindowPoint: point) == true { signature = nil }
                }
                .accessibilityLabel("Pages")
                .accessibilityHint("Places the signature where you tap")
                .accessibilityAddTraits(.isButton)
                .overlay(alignment: .top) {
                    HStack(spacing: 12) {
                        Text("Tap where the signature goes")
                        Button("Cancel") { signature = nil }
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .background(.regularMaterial, in: .capsule)
                    .padding(.top, 12)
                }
        }
    }
}

extension InkCoordinator {
    /// Adds the signature's strokes to the ink of the page under `point`, given in window coordinates, so it is saved,
    /// erased and lassoed like any other ink. Returns false when the point isn't on a page.
    func place(_ signature: PKDrawing, atWindowPoint point: CGPoint) -> Bool {
        guard let pdfView, let page = pdfView.page(for: pdfView.convert(point, from: nil), nearest: false),
              let canvas = visible[ObjectIdentifier(page)]?.canvas else { return false }
        let fit = SignaturePlacement.fit(signature.bounds, at: canvas.convert(point, from: nil), in: canvas.bounds)
        let transform = CGAffineTransform(a: fit.scale, b: 0, c: 0, d: fit.scale, tx: fit.offset.x, ty: fit.offset.y)
        // Setting the drawing reports a change to the canvas delegate, which saves the page's ink as usual.
        canvas.drawing.append(signature.transformed(using: transform))
        return true
    }
}
