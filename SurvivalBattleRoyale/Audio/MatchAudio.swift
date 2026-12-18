import AVFoundation
import UIKit
import simd

final class MatchAudio {
    private var bank: [String: [AVAudioPlayer]] = [:]
    private var lastPlay: [String: Float] = [:]
    private var variation = MatchRandom(seed: 580343)
    private let haptic = UIImpactFeedbackGenerator(style: .light)
    var enabled = true
    var haptics = true

    func warmUp() {
        guard enabled else { return }
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let firearmSounds = Weapon.allCases.filter(\.firearm).flatMap { weapon in
                [weapon.rawValue, weapon.rawValue + "_alt", weapon.rawValue + "_distant"]
            }
            var preloaded: [String: [AVAudioPlayer]] = [:]
            for cue in firearmSounds + ["reload", "reload_sniper", "reload_pump", "impact", "nova"] {
                preloaded[cue] = Self.voices(for: cue)
            }
            let prepared = preloaded
            DispatchQueue.main.async { [weak self] in
                self?.bank.merge(prepared, uniquingKeysWith: { current, _ in current })
            }
        }
    }

    func process(_ events: [GameEvent], player: Actor, arena: Arena, time: Float) {
        for event in events {
            switch event {
            case let .shot(shot):
                playShot(shot, player: player, arena: arena, time: time)
                if shot.actor == 0 && haptics && shot.weapon.stats.interval >= 0.27 {
                    haptic.impactOccurred(intensity: 0.48)
                }
            case let .reload(actor, weapon):
                if actor == 0 {
                    let cue = weapon == .sniper ? "reload_sniper" : weapon == .shotgun ? "reload_pump" : "reload"
                    play(cue, time: time, volume: 0.43, fits: TimeInterval(weapon.stats.reload))
                }
            case let .explosion(position):
                let source = SIMD3(position.x, Float(0.3), position.y)
                let occluded = coverBetween(source, listener: player, arena: arena)
                if let mix = ShotAcoustics.mix(origin: source, listener: player, local: false, occluded: occluded) {
                    play("nova", time: time, volume: min(0.76, mix.gain * 1.28), pan: mix.pan)
                }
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

    private func playShot(_ shot: ShotVisual, player: Actor, arena: Arena, time: Float) {
        guard enabled else { return }
        let local = shot.actor == player.id
        let covered = !local && coverBetween(shot.origin, listener: player, arena: arena)
        guard let mix = ShotAcoustics.mix(origin: shot.origin, listener: player, local: local, occluded: covered) else { return }
        let weapon = shot.weapon
        var cue = weapon.rawValue
        if weapon.firearm {
            if mix.distant {
                cue += "_distant"
            } else if variation.next().isMultiple(of: 2) {
                cue += "_alt"
            }
        }
        play(cue, time: time, volume: mix.gain, pan: mix.pan)
        if let contact = shot.traces.first(where: { $0.contact == .surface }),
           simd_distance(contact.end, SIMD3(player.position.x, player.eye, player.position.y)) < 12,
           let close = ShotAcoustics.mix(origin: contact.end, listener: player, local: false, occluded: covered) {
            play("impact", time: time, volume: close.gain * 0.37, pan: close.pan)
        }
    }

    private func coverBetween(_ source: SIMD3<Float>, listener: Actor, arena: Arena) -> Bool {
        let ear = SIMD3(listener.position.x, listener.eye, listener.position.y)
        let offset = source - ear
        let distance = simd_length(offset)
        return distance > 0.6 && distance < 119 &&
            arena.obstruction(from: ear, direction: offset / distance, limit: distance) < distance - 0.32
    }

    private func play(_ cue: String, time: Float, volume: Float, pan: Float = 0, fits duration: TimeInterval? = nil) {
        guard enabled, volume > 0.015, time - (lastPlay[cue] ?? -10) >= 0.034 else { return }
        if bank[cue] == nil { bank[cue] = Self.voices(for: cue) }
        guard let voice = bank[cue]?.first(where: { !$0.isPlaying }) else { return }
        lastPlay[cue] = time
        voice.currentTime = 0
        voice.volume = volume
        voice.pan = pan
        voice.rate = duration.flatMap { $0 > 0 ? bounded(Float(voice.duration / $0), 0.65, 1.55) : nil } ?? 1
        voice.play()
    }

    private static func voices(for cue: String) -> [AVAudioPlayer] {
        guard let url = Bundle.main.url(forResource: cue, withExtension: "wav") else { return [] }
        let count = cue.hasPrefix("reload") || cue == "nova" ? 1 : 3
        return (0..<count).compactMap { _ in
            guard let voice = try? AVAudioPlayer(contentsOf: url) else { return nil }
            voice.enableRate = true
            voice.prepareToPlay()
            return voice
        }
    }
}
