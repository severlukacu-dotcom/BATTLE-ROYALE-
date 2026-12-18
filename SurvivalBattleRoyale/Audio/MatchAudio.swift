import AVFoundation
import UIKit
import simd

final class MatchAudio {
    private let queue = DispatchQueue(label: "vip.match.audio", qos: .userInitiated)
    private let mixer = MatchMixer()
    private let haptic = UIImpactFeedbackGenerator(style: .light)
    var enabled = true
    var haptics = true

    func warmUp() {
        guard enabled else { return }
        queue.async { [weak mixer] in mixer?.warmUp() }
    }

    func process(_ events: [GameEvent], player: Actor, arena: Arena, time: Float, busy: Bool) {
        guard !events.isEmpty else { return }
        if haptics {
            for event in events {
                switch event {
                case let .shot(shot) where shot.actor == 0 && shot.weapon.stats.interval >= 0.27:
                    haptic.impactOccurred(intensity: 0.48)
                case .pickup:
                    haptic.impactOccurred(intensity: 0.65)
                default: break
                }
            }
        }
        guard enabled else { return }
        let deadline = DispatchTime.now() + .milliseconds(120)
        queue.async { [weak mixer] in
            guard DispatchTime.now() < deadline else { return }
            mixer?.process(events, player: player, arena: arena, time: time, busy: busy)
        }
    }

    func stop() {
        queue.async { [mixer] in mixer.stop() }
    }
}

// All players and their playback state are confined to the serial audio queue.
private final class MatchMixer {
    private var bank: [String: [AVAudioPlayer]] = [:]
    private var lastPlay: [String: Float] = [:]
    private var variation = MatchRandom(seed: 580343)
    private var remote: [ShotVisual] = []

    func warmUp() {
        let shots = Weapon.allCases.filter(\.firearm).flatMap { weapon in
            [weapon.rawValue, weapon.rawValue + "_alt", weapon.rawValue + "_distant"]
        }
        for cue in shots + ["reload", "reload_sniper", "reload_pump", "impact", "nova",
                            "damage", "pickup", "grenade", "melee"] {
            bank[cue] = Self.voices(for: cue)
        }
    }

    func process(_ events: [GameEvent], player: Actor, arena: Arena, time: Float, busy: Bool) {
        remote.removeAll(keepingCapacity: true)
        for event in events {
            switch event {
            case let .shot(shot):
                if shot.actor == player.id {
                    playShot(shot, player: player, arena: arena, time: time)
                } else {
                    remote.append(shot)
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
            }
        }
        let ear = SIMD3(player.position.x, player.eye, player.position.y)
        let limit = busy ? 3 : 6
        if remote.count > limit {
            remote.sort { simd_distance_squared($0.origin, ear) < simd_distance_squared($1.origin, ear) }
        }
        for shot in remote.prefix(limit) {
            playShot(shot, player: player, arena: arena, time: time)
        }
    }

    func stop() {
        for voices in bank.values {
            for player in voices where player.isPlaying { player.stop() }
        }
    }

    private func playShot(_ shot: ShotVisual, player: Actor, arena: Arena, time: Float) {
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
        guard volume > 0.015, time - (lastPlay[cue] ?? -10) >= 0.034 else { return }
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
