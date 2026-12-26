import SwiftUI

@main
struct EnglishCoachApp: App {
    @State private var router = AppRouter()
    @State private var mistakeStore = MistakeBookStore()
    @State private var homeworkLibrary = HomeworkLibrary()

    var body: some Scene {
        WindowGroup {
            RootTabView(router: router)
                .environment(mistakeStore)
                .environment(homeworkLibrary)
        }
    }
}
