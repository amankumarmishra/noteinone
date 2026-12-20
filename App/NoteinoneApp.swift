import NoteinoneCore
import SwiftUI

@main
struct NoteinoneApp: App {
    @State private var library = Result { try LibraryModel.openDefault() }

    var body: some Scene {
        WindowGroup {
            switch library {
            case .success(let model):
                LibraryView().environment(model)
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
