import SwiftUI

@main
struct EnglishCoachApp: App {
    @State private var router = AppRouter()
    @State private var mistakeStore: MistakeBookStore
    @State private var folders: LearningFolderStore
    @State private var homeworkLibrary: HomeworkLibrary

    init() {
        let shared = LearningFolderStore()
        _folders = State(initialValue: shared)
        _mistakeStore = State(initialValue: MistakeBookStore(folders: shared))
        let library = HomeworkLibrary(folders: shared)
        #if DEBUG && targetEnvironment(simulator)
        if ProcessInfo.processInfo.arguments.contains("-importWorksheet") {
            library.importLocalWorksheet()
        }
        #endif
        _homeworkLibrary = State(initialValue: library)
    }

    var body: some Scene {
        WindowGroup {
            RootTabView(router: router)
                .environment(mistakeStore)
                .environment(homeworkLibrary)
                .environment(folders)
        }
    }
}
