import SwiftUI

/// Minimal host app for the UI-testing bundle. The tests never drive this app;
/// they launch the Lens apps by bundle identifier.
@main
struct LensHarnessHostApp: App {
    var body: some Scene {
        WindowGroup {
            Text("Lens harness host")
                .padding()
        }
    }
}
