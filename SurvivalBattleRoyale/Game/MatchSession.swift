import SwiftUI
import UIKit

final class MatchAimOverlay: ObservableObject {
    struct Display: Equatable {
        var blocked = false
        var optic: WeaponOptic?
    }

    @Published private(set) var display = Display()

    func update(blocked: Bool, optic: WeaponOptic?) {
        let next = Display(blocked: blocked, optic: optic)
        if display != next { display = next }
    }
}

final class MatchSession: ObservableObject {
    @Published private(set) var readout: MatchState
    @Published private(set) var pickup: Drop?
    @Published private(set) var paused = false
    @Published private(set) var firstPerson: Bool

    let simulation: Simulation
    let world: ArenaScene
    let preferences: Preferences
    let audio = MatchAudio()
    let aimOverlay = MatchAimOverlay()
    private let store: MatchStore
    private var input = TouchInput()
    private var lastTick: CFTimeInterval?
    private var accumulator: Double = 0
    private var lastReadout: Float = -1
    private var lastSave: Float
    private var didFinish = false
    var onFinish: ((MatchResult) -> Void)?
    var presentationTime: TimeInterval { Double(simulation.state.elapsed) + accumulator }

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
        audio.warmUp()
    }

    func setMovement(_ point: Point) {
        guard !paused else { return }
        input.movement = point
    }

    func beginLook() { input.beginLook() }

    func look(delta: CGPoint, onFireButton: Bool) {
        guard !paused else { return }
        input.drag(Point(Float(delta.x), Float(delta.y)), sensitivity: preferences.sensitivity,
                   aiming: simulation.state.aiming, optic: world.optic, onFireButton: onFireButton)
    }

    func firing(_ held: Bool) {
        guard !paused else { return }
        input.fire(held)
    }

    func action(_ action: MatchAction) {
        guard !paused else { return }
        simulation.perform(action, sight: firstPerson ? nil : world.sight)
        publish()
    }

    func toggleCamera() {
        firstPerson.toggle()
        world.render(simulation.state, events: [], firstPerson: firstPerson, delta: 0)
        updateAimIndicator()
    }

    func pause() {
        guard simulation.state.outcome == nil else { return }
        if !paused {
            paused = true
            input = TouchInput()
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
        let frameDelta = min(0.067, max(0, timestamp - previous))
        accumulator += frameDelta
        let step = 1.0 / 30.0
        // The view consumes touch movement on every display frame. Movement,
        // bots and weapon cadence continue on the fixed simulation clock.
        simulation.applyLook(input.takeLook())
        while accumulator >= step {
            var controls = input.takeControls()
            if controls.fire { controls.shotCamera = world.shotCamera(firstPerson: firstPerson) }
            simulation.update(Float(step), controls: controls)
            accumulator -= step
        }
        let events = simulation.events
        simulation.events.removeAll(keepingCapacity: true)
        let state = simulation.state
        world.render(state, events: events, firstPerson: firstPerson, delta: Float(frameDelta),
                     interpolation: Float(accumulator))
        updateAimIndicator()
        audio.process(events, player: simulation.player, arena: simulation.arena, time: state.elapsed, busy: world.budget.busy)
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

    private func updateAimIndicator() {
        let player = simulation.player
        guard player.alive, !player.parachute, player.equipped.firearm, let sight = world.sight else {
            aimOverlay.update(blocked: false, optic: nil)
            return
        }
        let eye = SIMD3(player.position.x, player.eye, player.position.y)
        let blocked = simulation.centeredAim(from: eye, through: sight, weapon: player.equipped).blocked
        aimOverlay.update(blocked: blocked, optic: world.optic)
    }

    private func publish() {
        readout = simulation.state
        pickup = simulation.nearby
        lastReadout = readout.elapsed
    }
}
