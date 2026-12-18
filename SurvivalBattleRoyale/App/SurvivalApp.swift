import AVFoundation
import SwiftUI

@main
struct SurvivalApp: App {
    @StateObject private var store = MatchStore()

    init() {
        try? AVAudioSession.sharedInstance().setCategory(.ambient, options: [.mixWithOthers])
        try? AVAudioSession.sharedInstance().setActive(true)
    }

    var body: some Scene {
        WindowGroup {
            GameRoot(store: store)
                .preferredColorScheme(.dark)
        }
    }
}
