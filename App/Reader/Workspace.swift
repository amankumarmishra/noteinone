import Foundation
import NoteinoneCore
import Observation

/// Open documents as tabs, with an optional second document shown beside the active one.
@MainActor @Observable
final class Workspace {
    private(set) var tabs: [Document] = []
    private(set) var activeID: UUID?
    private(set) var splitID: UUID?
    var isPresented = false

    func open(_ document: Document) {
        if !tabs.contains(where: { $0.id == document.id }) {
            tabs.append(document)
        }
        activate(document.id)
        isPresented = true
    }

    /// Selecting the document in the split pane swaps the two panes.
    func activate(_ id: UUID) {
        if splitID == id { splitID = activeID }
        activeID = id
    }

    func toggleSplit(_ id: UUID) {
        guard id != activeID else { return }
        splitID = splitID == id ? nil : id
    }

    func close(_ id: UUID) {
        tabs.removeAll { $0.id == id }
        if splitID == id { splitID = nil }
        if activeID == id { activeID = splitID ?? tabs.last?.id }
        if splitID == activeID { splitID = nil }
        if tabs.isEmpty { isPresented = false }
    }
}
