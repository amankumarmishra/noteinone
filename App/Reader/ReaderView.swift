import NoteinoneCore
import PDFKit
import SwiftUI

/// Minimal reader for the core shell. Milestone 2 replaces it with the tiled page scroller and ink canvas.
struct ReaderView: View {
    @Environment(LibraryModel.self) private var library
    let document: Document

    var body: some View {
        Group {
            switch document.kind {
            case .pdf:
                PDFKitView(url: library.files.pdfURL(for: document.id))
                    .ignoresSafeArea(edges: .bottom)
            case .notebook:
                ScrollView {
                    TemplatePage(template: document.template ?? .blank)
                        .aspectRatio(8.5 / 11, contentMode: .fit)
                        .frame(maxWidth: 760)
                        .border(Color(.separator))
                        .padding(32)
                        .frame(maxWidth: .infinity)
                }
                .background(Color(.secondarySystemBackground))
            }
        }
        .navigationTitle(document.title)
        .navigationBarTitleDisplayMode(.inline)
        .task { library.markOpened(document) }
    }
}

private struct PDFKitView: UIViewRepresentable {
    let url: URL

    func makeUIView(context: Context) -> PDFView {
        let view = PDFView()
        view.autoScales = true
        view.displayMode = .singlePageContinuous
        view.document = PDFDocument(url: url)
        return view
    }

    func updateUIView(_ view: PDFView, context: Context) {}
}
