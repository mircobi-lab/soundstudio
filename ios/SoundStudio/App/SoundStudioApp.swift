import SwiftUI

@main
struct SoundStudioApp: App {
    @State private var library = LibraryStore()

    var body: some Scene {
        #if os(macOS)
        WindowGroup {
            LibraryView()
                .environment(library)
                .frame(minWidth: 820, minHeight: 560)
        }
        .defaultSize(width: 1100, height: 740)
        #else
        WindowGroup {
            LibraryView()
                .environment(library)
        }
        #endif
    }
}
