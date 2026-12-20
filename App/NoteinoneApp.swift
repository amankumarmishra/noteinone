import NoteinoneCore
import SwiftUI

@main
struct NoteinoneApp: App {
    @State private var library = Result { try LibraryModel.openDefault() }
    @State private var workspace = Workspace()

    var body: some Scene {
        WindowGroup {
            switch library {
            case .success(let model):
                LibraryView().environment(model).environment(workspace)
                    .task {
                        // UI-test hook, kept on the ui-tests branch only: imports a PDF without Apple's file picker.
                        if let path = ProcessInfo.processInfo.environment["NOTEINONE_UITEST_IMPORT"] {
                            model.importPDFs([URL(filePath: path)])
                        }
                    }
            case .failure(let error):
                ContentUnavailableView(
                    "Can't open your library",
                    systemImage: "exclamationmark.triangle",
                    description: Text(error.localizedDescription)
                )
            }
        }
    }
}
