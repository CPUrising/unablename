import SwiftUI

@main
struct EnglishCoachApp: App {
    @State private var router = AppRouter()
    @State private var mistakeStore = MistakeBookStore()

    var body: some Scene {
        WindowGroup {
            RootTabView(router: router)
                .environment(mistakeStore)
        }
    }
}
