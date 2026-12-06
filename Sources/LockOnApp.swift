import SwiftUI

@main
struct LockOnApp: App {
    @StateObject private var camera = CameraViewModel()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(camera)
                .preferredColorScheme(.dark)
        }
    }
}
