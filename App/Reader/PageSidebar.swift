import NoteinoneCore
import PDFKit
import SwiftUI

/// The page thumbnails beside the reader. Tapping a page goes to it; dragging reorders pages, and each page's
/// context menu inserts, moves or deletes pages.
struct PageSidebar: View {
    let coordinator: InkCoordinator
    let pdf: PDFDocument
    /// Changes with every page edit, so the list redraws.
    let pages: [PageSlot]
    let hasWideMargin: Bool
    let edited: (Document) -> Void
    @State private var currentIndex = 0
    @State private var deleting: Int?

    var body: some View {
        ScrollViewReader { proxy in
            List {
                ForEach(pages.indices, id: \.self) { index in
                    row(index)
                }
                .onMove(perform: move)
            }
            .listStyle(.plain)
            .onReceive(NotificationCenter.default.publisher(for: .PDFViewPageChanged)) { notification in
                guard notification.object as? PDFView === coordinator.pdfView,
                      let index = coordinator.currentPageIndex else { return }
                currentIndex = index
                withAnimation { proxy.scrollTo(index) }
            }
        }
        .frame(width: 120)
        .onAppear { currentIndex = coordinator.currentPageIndex ?? 0 }
        .confirmationDialog(
            "Delete page \((deleting ?? 0) + 1)?",
            isPresented: .presence(of: $deleting),
            titleVisibility: .visible,
            presenting: deleting
        ) { index in
            Button("Delete Page", role: .destructive) { apply(coordinator.deletePage(at: index)) }
        } message: { _ in
            Text("The page and everything written on it are removed. This can't be undone.")
        }
    }

    private func row(_ index: Int) -> some View {
        Button {
            if let page = pdf.page(at: index) { coordinator.pdfView?.go(to: page) }
        } label: {
            VStack(spacing: 4) {
                if let page = pdf.page(at: index) {
                    PageThumbnail(page: page, hasWideMargin: hasWideMargin)
                        .padding(2)
                        .overlay {
                            RoundedRectangle(cornerRadius: 3)
                                .strokeBorder(index == currentIndex ? Color.accentColor : .clear, lineWidth: 2)
                        }
                }
                Text("\(index + 1)").font(.caption2).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Page \(index + 1)")
        .accessibilityAddTraits(index == currentIndex ? .isSelected : [])
        .contextMenu { menu(for: index) }
    }

    @ViewBuilder
    private func menu(for index: Int) -> some View {
        Menu("Insert Page Before", systemImage: "rectangle.portrait.badge.plus") {
            PageTemplateButtons { apply(coordinator.insertPage($0, at: index)) }
        }
        Menu("Insert Page After", systemImage: "rectangle.portrait.badge.plus") {
            PageTemplateButtons { apply(coordinator.insertPage($0, at: index + 1)) }
        }
        Button("Move Up", systemImage: "arrow.up") { apply(coordinator.movePage(from: index, to: index - 1)) }
            .disabled(index == 0)
        Button("Move Down", systemImage: "arrow.down") { apply(coordinator.movePage(from: index, to: index + 1)) }
            .disabled(index == pages.count - 1)
        Divider()
        Button("Delete Page", systemImage: "trash", role: .destructive) { deleting = index }
            .disabled(pages.count == 1)
    }

    /// `onMove` gives the destination as an offset before removal; page edits use the final position.
    private func move(from source: IndexSet, to destination: Int) {
        guard let from = source.first else { return }
        let target = destination > from ? destination - 1 : destination
        guard target != from else { return }
        apply(coordinator.movePage(from: from, to: target))
    }

    private func apply(_ document: Document?) {
        guard let document else { return }
        currentIndex = coordinator.currentPageIndex ?? currentIndex
        edited(document)
    }
}

/// One button per page template, for choosing the template of an inserted page.
struct PageTemplateButtons: View {
    let action: (PageTemplate) -> Void

    var body: some View {
        ForEach(PageTemplate.allCases, id: \.self) { template in
            Button(template.name) { action(template) }
        }
    }
}

private struct PageThumbnail: View {
    let page: PDFPage
    let hasWideMargin: Bool
    @State private var image: UIImage?

    var body: some View {
        Group {
            if let image {
                Image(uiImage: image).resizable().scaledToFit()
            } else {
                Color.white.aspectRatio(0.77, contentMode: .fit)
            }
        }
        .shadow(color: .black.opacity(0.15), radius: 1)
        .task(id: TaskID(page: ObjectIdentifier(page), hasWideMargin: hasWideMargin)) {
            // shortcut: renders on the main actor; the list only renders visible rows, so this stays small.
            let size = PageGeometry.fittedSize(
                of: page.bounds(for: .cropBox).size, rotation: page.rotation, in: CGSize(width: 192, height: 256)
            )
            image = size == .zero ? nil : page.thumbnail(of: size, for: .cropBox)
        }
    }

    private struct TaskID: Hashable {
        let page: ObjectIdentifier
        let hasWideMargin: Bool
    }
}
