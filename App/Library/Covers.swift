import NoteinoneCore
import SwiftUI

/// Library cover: a coloured notebook with its title label, or the first page of a PDF at its real shape.
/// Covers sit on the bottom of their slot, so portrait and landscape cards line up along one edge.
struct CoverView: View {
    let document: Document
    var showsLabel = true

    var body: some View {
        Group {
            switch document.kind {
            case .notebook:
                NotebookCover(title: document.title, color: (document.cover ?? .slate).color, showsLabel: showsLabel)
                    .framedCover(radius: radius)
            case .pdf:
                PDFThumbnail(id: document.id, radius: radius)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
        .accessibilityHidden(true)
    }

    private var radius: CGFloat { showsLabel ? 10 : 6 }
}

private extension View {
    func framedCover(radius: CGFloat) -> some View {
        clipShape(.rect(cornerRadius: radius))
            .overlay { RoundedRectangle(cornerRadius: radius).strokeBorder(Color(.separator)) }
    }
}

private struct NotebookCover: View {
    let title: String
    let color: Color
    let showsLabel: Bool

    var body: some View {
        ZStack(alignment: .topLeading) {
            color
            Color.black.opacity(0.18).frame(width: showsLabel ? 14 : 5)
            if showsLabel {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color(hex: 0x1D1D1F))
                    .multilineTextAlignment(.center)
                    .lineLimit(3)
                    .padding(10)
                    .frame(maxWidth: .infinity)
                    .background(Color.white.opacity(0.94), in: .rect(cornerRadius: 6))
                    .padding(.top, 40)
                    .padding(.leading, 30)
                    .padding(.trailing, 16)
            }
        }
    }
}

private struct PDFThumbnail: View {
    @Environment(LibraryModel.self) private var library
    let id: UUID
    let radius: CGFloat
    @State private var image: UIImage?

    var body: some View {
        Group {
            if let image {
                // White behind the page: PDFs with a transparent background would otherwise look blank in dark mode.
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
                    .background(Color.paper)
                    .framedCover(radius: radius)
            } else {
                ZStack {
                    Color.paper
                    Image(systemName: "doc.text").font(.largeTitle).foregroundStyle(.tertiary)
                }
                .framedCover(radius: radius)
            }
        }
        .task(id: id) { image = await library.thumbnail(for: id) }
    }
}
