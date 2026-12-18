import Foundation

typealias Point = SIMD2<Float>

func magnitude(_ point: Point) -> Float {
    sqrt(point.x * point.x + point.y * point.y)
}

func normalized(_ point: Point) -> Point {
    point / max(magnitude(point), 0.0001)
}

func facing(_ yaw: Float) -> Point {
    Point(sin(yaw), -cos(yaw))
}

func bounded(_ value: Float, _ lower: Float, _ upper: Float) -> Float {
    min(max(value, lower), upper)
}

struct MatchRandom: RandomNumberGenerator, Codable {
    private var state: UInt64

    init(seed: UInt64) { state = max(seed, 1) }

    mutating func next() -> UInt64 {
        state = state &* 2862933555777941757 &+ 3037000493
        return state
    }

    mutating func value(_ lower: Float, _ upper: Float) -> Float {
        Float.random(in: lower...upper, using: &self)
    }
}

enum PlayMode: String, CaseIterable, Codable, Identifiable {
    case solo = "Solo Battle Royale", duo = "Duo", squad = "Squad"
    case deathmatch = "Team Deathmatch", training = "Training Mode"

    var id: String { rawValue }
    var allies: Int {
        switch self {
        case .duo: return 1
        case .squad: return 3
        case .deathmatch: return 3
        default: return 0
        }
    }
    var opponents: Int {
        switch self {
        case .solo: return 15
        case .duo, .squad: return 14
        case .deathmatch: return 4
        case .training: return 4
        }
    }
    var battleRoyale: Bool { self == .solo || self == .duo || self == .squad }
    var hasRespawns: Bool { !battleRoyale }
    var teamSize: Int { self == .duo ? 2 : self == .squad ? 4 : 1 }
}

enum Difficulty: String, CaseIterable, Codable, Identifiable {
    case casual = "Tân binh", regular = "Đặc vụ", veteran = "Tinh nhuệ"
    var id: String { rawValue }
    var detection: Float { self == .casual ? 28 : self == .regular ? 41 : 57 }
    var error: Float { self == .casual ? 0.22 : self == .regular ? 0.12 : 0.07 }
    var cadence: Float { self == .casual ? 1.9 : self == .regular ? 1.45 : 1.10 }
    var damage: Float { self == .casual ? 0.42 : self == .regular ? 0.62 : 0.80 }
}

enum Outfit: String, Codable, CaseIterable, Identifiable {
    case atlas = "Atlas", ember = "Ember", ion = "Ion"
    var id: String { rawValue }
    var detail: String {
        switch self {
        case .atlas: return "Xanh biển · Đội khảo sát"
        case .ember: return "Đỏ đồng · Đội tiền tiêu"
        case .ion: return "Tím tro · Đội tín hiệu"
        }
    }
}

enum ArenaID: String, Codable, CaseIterable, Identifiable {
    case frost = "Frostline", basin = "Glass Basin"
    var id: String { rawValue }
    var detail: String {
        switch self {
        case .frost: return "Đảo phương bắc và các trạm radar bỏ hoang"
        case .basin: return "Bồn địa khô với kho hàng và các khe đá"
        }
    }
}

struct MatchConfig: Codable, Equatable {
    var mode: PlayMode = .solo
    var difficulty: Difficulty = .regular
    var outfit: Outfit = .atlas
    var arena: ArenaID = .frost
}

enum Stance: String, Codable {
    case standing, crouching, prone
    var speed: Float { self == .standing ? 7.3 : self == .crouching ? 4.4 : 2.55 }
    var height: Float { self == .standing ? 1.72 : self == .crouching ? 1.15 : 0.60 }
}

enum Item: Codable, Equatable {
    case weapon(Weapon)
    case ammo, armor, medkit

    var title: String {
        switch self {
        case let .weapon(weapon): return weapon.stats.name
        case .ammo: return "Đạn"
        case .armor: return "Giáp"
        case .medkit: return "Túi hồi phục"
        }
    }
}

struct Drop: Codable, Identifiable {
    let id: Int
    let position: Point
    let item: Item
}

struct Actor: Codable, Identifiable {
    let id: Int
    let team: Int
    let outfit: Outfit
    var position: Point
    var spawn: Point
    var yaw: Float = 0
    // Optional so matches saved before weapon optics still decode.
    var sightOffset: Point?
    var altitude: Float = 0
    var verticalSpeed: Float = 0
    var parachute = false
    var stance: Stance = .standing
    var health: Float = 100
    var armor: Float = 0
    var medkits = 0
    var slots: [WeaponSlot] = [WeaponSlot(.melee)]
    var selected = 0
    var cooldown: Float = 0
    var reload: Float = 0
    var respawn: Float = 0
    var moving = false
    var kills = 0
    var botTarget: Point?
    var botEnemy: Int?
    var botThink: Float = 0

    var alive: Bool { health > 0 }
    var grounded: Bool { !parachute && verticalSpeed == 0 }
    var equipped: Weapon { slots[selected].weapon }
    var eye: Float { altitude + stance.height * 0.84 }
    var viewOffset: Point {
        alive && !parachute && reload <= 0 && equipped.firearm ? (sightOffset ?? .zero) : .zero
    }
    var viewYaw: Float { yaw + viewOffset.x }
}

struct Zone: Codable {
    var center: Point = .zero
    var radius: Float = 99
    var stage = 0
    var countdown: Float = 32

    static let radii: [Float] = [99, 73, 51, 32, 17, 7, 2]
    static let offsets = [Point.zero, Point(6, -4), Point(11, -6), Point(12, 1), Point(9, 3), Point(10, 1), Point(10, 1)]

    mutating func update(_ delta: Float) {
        countdown -= delta
        if countdown <= 0 && stage < Self.radii.count - 1 {
            stage += 1
            countdown = stage == Self.radii.count - 1 ? 0 : 32
        }
        let targetRadius = Self.radii[stage]
        radius = max(targetRadius, radius - delta * 2.1)
        let offset = Self.offsets[stage] - center
        center += normalized(offset) * min(magnitude(offset), delta * 0.58)
    }
}

struct Nova: Codable, Identifiable {
    let id: Int
    let owner: Int
    let origin: Point
    let target: Point
    var time: Float = 0
    var duration: Float { 0.70 }
}

enum MatchOutcome: String, Codable {
    case victory, defeat
}

struct MatchState: Codable {
    let id: UUID
    let config: MatchConfig
    let seed: UInt64
    var random: MatchRandom
    var actors: [Actor]
    var drops: [Drop]
    var zone = Zone()
    var novas: [Nova] = []
    var nextID = 1000
    var elapsed: Float = 0
    var pitch: Float = -0.09
    var aiming = false
    var blueScore = 0
    var redScore = 0
    var outcome: MatchOutcome?
}

struct MatchResult: Codable, Identifiable {
    let id: UUID
    let date: Date
    let mode: PlayMode
    let arena: ArenaID
    let outcome: MatchOutcome
    let kills: Int
    let seconds: Int
    let blue: Int
    let red: Int

    init(_ state: MatchState) {
        id = state.id
        date = Date()
        mode = state.config.mode
        arena = state.config.arena
        outcome = state.outcome ?? .defeat
        kills = state.actors[0].kills
        seconds = Int(state.elapsed)
        blue = state.blueScore
        red = state.redScore
    }
}

struct Controls {
    var move: Point = .zero
    var look: Point = .zero
    var fire = false
    var shotCamera: ShotCameraRequest?
}

enum MatchAction {
    case aim, jump, crouch, prone, reload, swap, interact, heal
}

enum ShotContact {
    case air, surface, actor
}

struct ShotTrace {
    let end: SIMD3<Float>
    let contact: ShotContact
}

struct ShotVisual {
    let actor: Int
    let weapon: Weapon
    let origin: SIMD3<Float>
    let direction: SIMD3<Float>
    let traces: [ShotTrace]
}

enum GameEvent {
    case shot(ShotVisual)
    case reload(Int, Weapon)
    case explosion(Point)
    case damage
    case pickup
}
