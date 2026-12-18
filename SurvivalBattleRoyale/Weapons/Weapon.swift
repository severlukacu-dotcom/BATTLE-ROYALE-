import Foundation

enum Weapon: String, CaseIterable, Codable, Identifiable {
    case rifle, sniper, smg, shotgun, pistol, grenade, melee

    var id: String { rawValue }
    var firearm: Bool { self != .grenade && self != .melee }
    var optic: WeaponOptic? {
        switch self {
        case .rifle: return .tube
        case .sniper: return .scope
        case .smg: return .reflex
        case .shotgun: return .ring
        case .pistol: return .compact
        case .grenade, .melee: return nil
        }
    }

    struct Stats {
        let name: String
        let code: String
        let damage: Float
        let interval: Float
        let reach: Float
        let kick: Float
        let spread: Float
        let capacity: Int
        let reserve: Int
        let reload: Float
        let pellets: Int
    }

    var stats: Stats {
        switch self {
        case .rifle: return .init(name: "Kestrel AR", code: "AR", damage: 23, interval: 0.16, reach: 85, kick: 0.032, spread: 0.035, capacity: 24, reserve: 72, reload: 1.45, pellets: 1)
        case .sniper: return .init(name: "Meridian S9", code: "SR", damage: 74, interval: 1.15, reach: 145, kick: 0.093, spread: 0.013, capacity: 5, reserve: 15, reload: 2.1, pellets: 1)
        case .smg: return .init(name: "Pulse SMG", code: "SMG", damage: 15, interval: 0.095, reach: 46, kick: 0.022, spread: 0.057, capacity: 30, reserve: 90, reload: 1.3, pellets: 1)
        case .shotgun: return .init(name: "Breaker SG", code: "SG", damage: 13, interval: 0.72, reach: 29, kick: 0.076, spread: 0.14, capacity: 6, reserve: 24, reload: 1.8, pellets: 7)
        case .pistol: return .init(name: "Vector P7", code: "HG", damage: 19, interval: 0.29, reach: 42, kick: 0.041, spread: 0.05, capacity: 10, reserve: 40, reload: 1.15, pellets: 1)
        case .grenade: return .init(name: "Nova Orb", code: "ORB", damage: 78, interval: 0.85, reach: 24, kick: 0.02, spread: 0, capacity: 1, reserve: 3, reload: 0.65, pellets: 1)
        case .melee: return .init(name: "Arc Baton", code: "CQ", damage: 35, interval: 0.58, reach: 2.35, kick: 0.029, spread: 0, capacity: 0, reserve: 0, reload: 0, pellets: 1)
        }
    }
}

enum WeaponOptic: CaseIterable {
    case tube, scope, reflex, ring, compact

    var fieldOfView: Float {
        switch self {
        case .tube: return 36
        case .scope: return 20.5
        case .reflex: return 46
        case .ring: return 51
        case .compact: return 48
        }
    }

    // Local coordinates shared by the physical housing and first-person placement.
    struct Mount {
        let height: Float
        let rearZ: Float
        let depth: Float
        let radius: Float
        let aspect: Float
        let rim: Float
        let eyeRelief: Float

        func cameraOffset(scale: Float, recoil: Float) -> SIMD3<Float> {
            SIMD3(0, -height * scale, -rearZ * scale - eyeRelief + recoil * 0.008)
        }
    }

    var mount: Mount? {
        switch self {
        case .tube: return Mount(height: 0.215, rearZ: -0.030, depth: 0.085, radius: 0.063,
                                 aspect: 1, rim: 0.014, eyeRelief: 0.18)
        case .reflex: return Mount(height: 0.202, rearZ: -0.018, depth: 0.038, radius: 0.052,
                                   aspect: 1.34, rim: 0.012, eyeRelief: 0.15)
        case .ring: return Mount(height: 0.215, rearZ: -0.025, depth: 0.031, radius: 0.067,
                                 aspect: 1, rim: 0.013, eyeRelief: 0.16)
        case .compact: return Mount(height: 0.137, rearZ: 0.01, depth: 0.020, radius: 0.035,
                                    aspect: 1.24, rim: 0.008, eyeRelief: 0.13)
        case .scope: return nil  // The long scope fills the screen with its eyepiece.
        }
    }
}

struct WeaponSlot: Codable, Equatable {
    let weapon: Weapon
    var ammo: Int
    var reserve: Int

    init(_ weapon: Weapon) {
        self.weapon = weapon
        ammo = weapon.stats.capacity
        reserve = weapon.stats.reserve
    }
}
