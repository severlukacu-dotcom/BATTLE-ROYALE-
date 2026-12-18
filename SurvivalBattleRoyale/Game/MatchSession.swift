import SwiftUI
import UIKit

final class MatchSession: ObservableObject {
    @Published private(set) var readout: MatchState
    @Published private(set) var pickup: Drop?
    @Published private(set) var paused = false
    @Published private(set) var firstPerson: Bool

    let simulation: Simulation
    let world: ArenaScene
    let preferences: Preferences
    let audio = MatchAudio()
    private let store: MatchStore
    private var controls = Controls()
    private var queuedFire = false
    private var lastTick: CFTimeInterval?
    private var accumulator: Double = 0
    private var lastReadout: Float = -1
    private var lastSave: Float
    private var didFinish = false
    var onFinish: ((MatchResult) -> Void)?

    init(simulation: Simulation, store: MatchStore) {
        self.simulation = simulation
        self.store = store
        preferences = store.preferences
        firstPerson = store.preferences.firstPerson
        readout = simulation.state
        pickup = simulation.nearby
        lastSave = simulation.state.elapsed
        world = ArenaScene(simulation: simulation)
        audio.enabled = preferences.audio
        audio.haptics = preferences.haptics
    }

    func setMovement(_ point: Point) {
        guard !paused else { return }
        controls.move = point
    }

    func look(delta: CGPoint) {
        guard !paused else { return }
        let sensitivity = preferences.sensitivity * (simulation.state.aiming ? 0.67 : 1)
        controls.look += Point(Float(delta.x), Float(-delta.y)) * (0.0046 * sensitivity)
    }

    func firing(_ held: Bool) {
        guard !paused else { return }
        if held { queuedFire = true }
        controls.fire = held
    }

    func action(_ action: MatchAction) {
        guard !paused else { return }
        simulation.perform(action)
        publish()
    }

    func toggleCamera() {
        firstPerson.toggle()
        world.render(simulation.state, events: [], firstPerson: firstPerson, delta: 0)
    }

    func pause() {
        guard simulation.state.outcome == nil else { return }
        if !paused {
            paused = true
            controls = Controls()
            queuedFire = false
            lastTick = nil
            accumulator = 0
            audio.stop()
        }
        store.save(simulation.state)
    }

    func resume() {
        lastTick = nil
        paused = false
    }

    func tick(_ timestamp: CFTimeInterval) {
        guard !paused, !didFinish else { return }
        let previous = lastTick ?? timestamp
        lastTick = timestamp
        let frameDelta = min(0.067, timestamp - previous)
        accumulator += frameDelta
        let step = 1.0 / 30.0
        var input = controls
        input.fire = input.fire || queuedFire
        while accumulator >= step {
            simulation.update(Float(step), controls: input)
            input.look = .zero
            controls.look = .zero
            input.fire = controls.fire
            queuedFire = false
            accumulator -= step
        }
        let events = simulation.events
        simulation.events.removeAll(keepingCapacity: true)
        let state = simulation.state
        world.render(state, events: events, firstPerson: firstPerson, delta: Float(frameDelta))
        audio.process(events, player: simulation.player, actors: state.actors, time: state.elapsed)
        if state.elapsed - lastReadout >= 0.09 { publish() }

        if state.outcome != nil {
            didFinish = true
            let result = store.finish(state)
            onFinish?(result)
        } else if state.elapsed - lastSave >= 5 {
            store.save(state, publish: false)
            lastSave = state.elapsed
        }
    }

    private func publish() {
        readout = simulation.state
        pickup = simulation.nearby
        lastReadout = readout.elapsed
    }
}
