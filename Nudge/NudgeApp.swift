import SwiftUI

@main
struct NudgeApp: App {
    var body: some Scene {
        WindowGroup {
            MainView()
                .onTapGesture {
                    UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
                }
        }
    }
}
