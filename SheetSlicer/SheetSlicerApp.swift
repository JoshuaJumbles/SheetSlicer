import SwiftUI

@main
struct SheetSlicerApp: App {
    @State private var store = TemplateStore()

    var body: some Scene {
        WindowGroup {
            LibraryView()
                .environment(store)
        }
    }
}
