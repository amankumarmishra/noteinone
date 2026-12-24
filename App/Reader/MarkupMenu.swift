import NoteinoneCore
import SwiftUI

/// Header menu: mark the selected text, add a sticky note, text box or callout, and pick the colour of new markup.
struct MarkupMenu: View {
    @Bindable var markup: MarkupController

    var body: some View {
        Menu {
            Section("Selected Text") {
                ForEach(PageAnnotation.Kind.textMarkup, id: \.self) { kind in
                    Button(kind.title, systemImage: kind.symbol) { markup.markSelection(kind) }
                }
            }
            Section {
                ForEach(PageAnnotation.Kind.placed, id: \.self) { kind in
                    Button("Add \(kind.title)", systemImage: kind.symbol) { markup.add(kind) }
                }
            }
            Picker("Colour", systemImage: "paintpalette", selection: $markup.colour) {
                ForEach(Swatch.allCases, id: \.self) { swatch in
                    Label {
                        Text(swatch.name)
                    } icon: {
                        Image(systemName: "circle.fill").foregroundStyle(swatch.color)
                    }
                }
            }
            .pickerStyle(.menu)
        } label: {
            Label("Markup", systemImage: "highlighter")
        }
    }
}
