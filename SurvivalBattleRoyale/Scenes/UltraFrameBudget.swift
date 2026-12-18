import Foundation
#if canImport(CoreGraphics)
import CoreGraphics
#endif

struct UltraFrameBudget {
    private static let widths = [3840, 3456, 3072, 2688, 2304, 1920]
    private var level = 0
    private var overBudget = 0
    private var cleanFrames = 0
    private var smoothed: Double = 1.0 / 34.0
    private var lastChange: TimeInterval = -10

    var width: Int { Self.widths[level] }
    var reduced: Bool { level >= 2 }

    mutating func prepareForCombat(at timestamp: TimeInterval) {
        // Reduce fill cost as the fight starts, without waiting for five misses.
        if level < 2 {
            level = 2
            lastChange = timestamp
            interrupt()
        }
        cleanFrames = 0
    }

    func drawable(for viewport: CGSize) -> CGSize {
        guard viewport.width > 0, viewport.height > 0 else { return .zero }
        let aspect = viewport.width / viewport.height
        let maximumWidth = CGFloat(width)
        let maximumHeight = (maximumWidth * 9 / 16).rounded()
        return CGSize(width: min(maximumWidth, (maximumHeight * aspect).rounded()),
                      height: min(maximumHeight, (maximumWidth / aspect).rounded()))
    }

    mutating func completed(cost measured: TimeInterval, at timestamp: TimeInterval) {
        guard measured.isFinite, measured > 0, timestamp.isFinite else { return }
        let cost = min(measured, 0.12)
        smoothed += (cost - smoothed) * 0.19
        if cost > 0.030 || smoothed > 0.030 {
            overBudget += 1
            cleanFrames = 0
        } else {
            overBudget = max(0, overBudget - 1)
            cleanFrames = cost < 0.023 && smoothed < 0.023 ? cleanFrames + 1 : 0
        }
        adjust(at: timestamp)
    }

    mutating func missedFrame(at timestamp: TimeInterval) {
        overBudget += 2
        cleanFrames = 0
        adjust(at: timestamp)
    }

    mutating func interrupt() {
        overBudget = 0
        cleanFrames = 0
        smoothed = 1.0 / 34.0
    }

    private mutating func adjust(at timestamp: TimeInterval) {
        if overBudget >= 5, level < Self.widths.count - 1, timestamp - lastChange >= 0.42 {
            level += 1
        } else if cleanFrames >= 120, level > 0, timestamp - lastChange >= 4.5 {
            level -= 1
        } else {
            return
        }
        lastChange = timestamp
        interrupt()
    }
}
