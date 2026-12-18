import AVFoundation
import UIKit

final class MatchAudio {
    private var bank: [String: [AVAudioPlayer]] = [:]
    private var lastPlay: [String: Float] = [:]
    private let haptic = UIImpactFeedbackGenerator(style: .light)
    var enabled = true
    var haptics = true

    func process(_ events: [GameEvent], player: Actor, actors: [Actor], time: Float) {
        for event in events {
            switch event {
            case let .shot(shot):
                let actor = shot.actor
                let weapon = shot.weapon
                let distance = magnitude(player.position - actors[actor].position)
                guard distance < 43 else { continue }
                play(weapon.rawValue, time: time, volume: actor == 0 ? 0.71 : 0.38 * max(0.12, 1 - distance / 43))
                if actor == 0 && haptics && weapon.stats.interval >= 0.27 { haptic.impactOccurred(intensity: 0.48) }
            case let .reload(actor, _):
                if actor == 0 { play("reload", time: time, volume: 0.55) }
            case let .explosion(position):
                let distance = magnitude(position - player.position)
                if distance < 45 { play("nova", time: time, volume: max(0.12, 0.8 - distance / 53)) }
            case .damage:
                play("damage", time: time, volume: 0.38)
            case .pickup:
                play("pickup", time: time, volume: 0.53)
                if haptics { haptic.impactOccurred(intensity: 0.65) }
            }
        }
    }

    func stop() {
        for voices in bank.values {
            for player in voices where player.isPlaying { player.stop() }
        }
    }

    private func play(_ cue: String, time: Float, volume: Float) {
        guard enabled, time - (lastPlay[cue] ?? -10) >= 0.052 else { return }
        if bank[cue] == nil, let url = Bundle.main.url(forResource: cue, withExtension: "wav") {
            bank[cue] = (0..<3).compactMap { _ in
                guard let voice = try? AVAudioPlayer(contentsOf: url) else { return nil }
                voice.prepareToPlay()
                return voice
            }
        }
        guard let voice = bank[cue]?.first(where: { !$0.isPlaying }) else { return }
        lastPlay[cue] = time
        voice.currentTime = 0
        voice.volume = volume
        voice.play()
    }
}
