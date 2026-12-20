import NoteinoneCore
import SwiftUI

struct NewNotebookSheet: View {
    @Environment(LibraryModel.self) private var library
    @Environment(\.dismiss) private var dismiss
    @State private var title = ""
    @State private var cover = Swatch.slate
    @State private var template = PageTemplate.ruled

    var body: some View {
        NavigationStack {
            Form {
                Section("Name") {
                    TextField("Notebook name", text: $title)
                }
                Section("Cover") {
                    HStack(spacing: 12) {
                        ForEach(Swatch.allCases, id: \.self) { swatch in
                            choice(isSelected: cover == swatch, label: swatch.name) { cover = swatch } content: {
                                RoundedRectangle(cornerRadius: 6).fill(swatch.color).frame(width: 40, height: 54)
                            }
                        }
                    }
                }
                Section("Page template") {
                    HStack(spacing: 16) {
                        ForEach(PageTemplate.allCases, id: \.self) { option in
                            choice(isSelected: template == option, label: option.name) { template = option } content: {
                                VStack(spacing: 6) {
                                    TemplatePage(template: option)
                                        .frame(width: 76, height: 100)
                                        .clipShape(.rect(cornerRadius: 6))
                                    Text(option.name).font(.footnote)
                                }
                            }
                        }
                    }
                }
            }
            .navigationTitle("New notebook")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Create") {
                        library.createNotebook(title: title, cover: cover, template: template)
                        dismiss()
                    }
                    .disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
    }

    private func choice<Content: View>(
        isSelected: Bool, label: String, select: @escaping () -> Void, @ViewBuilder content: () -> Content
    ) -> some View {
        Button(action: select) {
            content()
                .padding(3)
                .overlay {
                    RoundedRectangle(cornerRadius: 8).strokeBorder(isSelected ? Color.accentColor : .clear, lineWidth: 3)
                }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
