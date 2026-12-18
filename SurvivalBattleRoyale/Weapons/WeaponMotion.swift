import Foundation

struct WeaponMotion {
    var tilt: Float = 0
    var roll: Float = 0
    var dip: Float = 0
    var recoil: Float = 0
    var action: Float = 0
    var magazine: Float = 0
    var magazineVisible = true
    var feed: Float = 0
    var support: Float = 0

    static func sample(_ weapon: Weapon, reload: Float, sinceShot: Float) -> WeaponMotion {
        var pose = WeaponMotion()
        let flashDuration: Float = weapon == .sniper || weapon == .shotgun ? 0.24 : 0.145
        let fired = max(0, sinceShot)
        pose.recoil = (1 - smooth(0, flashDuration, fired)) * (weapon.firearm ? 1 : 0.76)
        pose.action = (1 - smooth(0.018, flashDuration * 0.68, fired)) * (weapon.firearm ? 1 : 0)
        guard reload > 0, weapon.stats.reload > 0 else { return pose }

        let phase = bounded(1 - reload / weapon.stats.reload, 0, 1)
        let lowers = smooth(0, 0.23, phase) * (1 - smooth(0.73, 1, phase))
        pose.tilt = -(weapon == .shotgun ? 0.34 : weapon == .sniper ? 0.28 : 0.46) * lowers
        pose.roll = (weapon == .pistol ? -0.23 : -0.31) * lowers
        pose.dip = 0.18 * lowers
        if weapon == .shotgun || weapon == .sniper {
            let cycle = bounded((phase - 0.22) / 0.51, 0, 1)
            pose.feed = sin(cycle * .pi) * (weapon == .shotgun ? 0.96 : 0.64)
            pose.support = smooth(0.13, 0.32, phase) * (1 - smooth(0.73, 0.92, phase))
        } else if weapon.firearm {
            let withdraw = smooth(0.16, 0.39, phase)
            let insert = smooth(0.52, 0.78, phase)
            pose.magazine = withdraw * (1 - insert)
            pose.magazineVisible = phase < 0.39 || phase >= 0.52
            pose.support = smooth(0.10, 0.26, phase) * (1 - smooth(0.77, 0.96, phase))
        } else {
            pose.feed = 1 - smooth(0.47, 0.81, phase)
            pose.support = lowers
        }
        pose.action += smooth(0.72, 0.82, phase) * (1 - smooth(0.83, 0.96, phase))
        return pose
    }

    private static func smooth(_ start: Float, _ end: Float, _ value: Float) -> Float {
        let t = bounded((value - start) / (end - start), 0, 1)
        return t * t * (3 - 2 * t)
    }
}
