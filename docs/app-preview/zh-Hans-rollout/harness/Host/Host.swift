import SwiftUI
/// Test-only host required by Xcode. The test explicitly opens the existing VoiLog app.
@main struct PreviewHost: App {
    var body: some Scene { WindowGroup { Text("Capture harness") } }
}
