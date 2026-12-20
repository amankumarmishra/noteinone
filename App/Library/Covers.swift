import NoteinoneCore
import SwiftUI

/// Library cover: a coloured notebook with its title label, or the first page of a PDF.
struct CoverView: View {
    let document: Document
    var showsLabel = true

    var body: some View {
        Group {
            switch document.kind {
            case .notebook:
                NotebookCover(title: document.title, color: (document.cover ?? .slate).color, showsLabel: showsLabel)
            case .pdf:
                PDFThumbnail(id: document.id)
            }
        }
        .clipShape(.rect(cornerRadius: showsLabel ? 10 : 6))
        .overlay {
            RoundedRectangle(cornerRadius: showsLabel ? 10 : 6).strokeBorder(Color(.separator))
        }
        .accessibilityHidden(true)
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
    @State private var image: UIImage?

    var body: some View {
        ZStack {
            Color.paper
            if let image {
                Image(uiImage: image).resizable().scaledToFill()
            } else {
                Image(systemName: "doc.text").font(.largeTitle).foregroundStyle(.tertiary)
            }
        }
        .task(id: id) { image = await library.thumbnail(for: id) }
    }
}
