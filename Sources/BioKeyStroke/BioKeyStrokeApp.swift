import SwiftUI

@main
struct BioKeyStrokeApp: App {
    var body: some Scene {
        MenuBarExtra("BioKeyStroke", systemImage: "key.fill") {
            Text("Development build — password typing disabled")
            Divider()
            Button("Quit") { NSApplication.shared.terminate(nil) }
        }
    }
}
