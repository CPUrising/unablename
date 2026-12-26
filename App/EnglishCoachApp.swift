import SwiftUI

@main
struct EnglishCoachApp: App {
    @State private var router = AppRouter()

    var body: some Scene {
        WindowGroup {
            RootTabView(router: router)
        }
    }
}
