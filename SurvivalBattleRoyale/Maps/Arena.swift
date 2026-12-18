import Foundation

struct Cover: Identifiable {
    enum Style { case building, container, rock, tree, barrier }
    let id: Int
    let position: Point
    let halfSize: Point
    let height: Float
    let style: Style

    func contains(_ point: Point, margin: Float = 0) -> Bool {
        abs(point.x - position.x) < halfSize.x + margin &&
        abs(point.y - position.y) < halfSize.y + margin
    }

    func intersection(start: SIMD3<Float>, direction: SIMD3<Float>, limit: Float, padding: Float = 0) -> Float? {
        let margin = SIMD3<Float>(repeating: padding)
        let low = SIMD3(position.x - halfSize.x, Float(0), position.y - halfSize.y) - margin
        let high = SIMD3(position.x + halfSize.x, height, position.y + halfSize.y) + margin
        var near: Float = 0
        var far = limit
        for axis in 0..<3 {
            if abs(direction[axis]) < 0.0001 {
                if start[axis] < low[axis] || start[axis] > high[axis] { return nil }
                continue
            }
            let first = (low[axis] - start[axis]) / direction[axis]
            let second = (high[axis] - start[axis]) / direction[axis]
            near = max(near, min(first, second))
            far = min(far, max(first, second))
            if near > far { return nil }
        }
        return near
    }
}

struct Arena {
    static let halfWidth: Float = 92
    let id: ArenaID
    let cover: [Cover]
    let sites: [Point]

    init(_ id: ArenaID) {
        self.id = id
        sites = id == .frost
            ? [Point(-48, -45), Point(38, -48), Point(0, -13), Point(-50, 30), Point(40, 38), Point(0, 57)]
            : [Point(-58, -25), Point(45, -39), Point(-6, -9), Point(-39, 47), Point(54, 13), Point(2, 53)]
        var features: [Cover] = []
        func add(_ p: Point, _ size: Point, _ height: Float, _ style: Cover.Style) {
            features.append(Cover(id: features.count, position: p, halfSize: size, height: height, style: style))
        }
        for site in sites {
            add(site + Point(-8, -5), Point(4.0, 3.1), 4.6, .building)
            add(site + Point(8, -4), Point(3.3, 2.0), 2.8, .container)
            add(site + Point(-5, 9), Point(2.9, 0.8), 1.65, .barrier)
            add(site + Point(7, 8), Point(1.2, 2.6), 1.15, .barrier)
        }
        var random = MatchRandom(seed: id == .frost ? 493 : 712)
        for index in 0..<103 {
            let point = Point(random.value(-86, 86), random.value(-86, 86))
            guard magnitude(point) > 12,
                  !sites.contains(where: { magnitude($0 - point) < 17 }),
                  !features.contains(where: { $0.contains(point, margin: 3) }) else { continue }
            let tall = id == .frost ? index % 4 != 0 : index % 5 == 0
            let width: Float = tall ? 0.53 : random.value(1.0, 2.4)
            add(point, Point(repeating: width), tall ? random.value(4, 7) : random.value(1.0, 2.9), tall ? .tree : .rock)
        }
        cover = features
    }

    func openPoint(_ requested: Point) -> Point {
        let point = clamp(requested)
        if isOpen(point) { return point }
        for radius in [Float(2), 4, 6, 9, 13] {
            for direction in 0..<8 {
                let candidate = clamp(point + facing(Float(direction) * .pi / 4) * radius)
                if isOpen(candidate) { return candidate }
            }
        }
        return .zero
    }

    func clamp(_ point: Point) -> Point {
        Point(bounded(point.x, -Self.halfWidth, Self.halfWidth), bounded(point.y, -Self.halfWidth, Self.halfWidth))
    }

    func isOpen(_ point: Point, height: Float = 0) -> Bool {
        !cover.contains { $0.height > height && $0.contains(point, margin: 0.44) }
    }

    func move(from: Point, by offset: Point, height: Float) -> Point {
        var result = from
        let x = clamp(result + Point(offset.x, 0))
        if isOpen(x, height: height) { result = x }
        let y = clamp(result + Point(0, offset.y))
        if isOpen(y, height: height) { result = y }
        return result
    }

    func obstruction(from: SIMD3<Float>, direction: SIMD3<Float>, limit: Float) -> Float {
        var distance = limit
        if direction.y < -0.0001 {
            distance = min(distance, max(0, -from.y / direction.y))
        }
        // Reject cover outside the horizontal span of the segment before
        // running the precise slab test. Include a margin for float rounding.
        let endX = from.x + direction.x * distance
        let endZ = from.z + direction.z * distance
        let lowX = min(from.x, endX) - 0.001, highX = max(from.x, endX) + 0.001
        let lowZ = min(from.z, endZ) - 0.001, highZ = max(from.z, endZ) + 0.001
        for feature in cover {
            if feature.position.x + feature.halfSize.x < lowX || feature.position.x - feature.halfSize.x > highX ||
                feature.position.y + feature.halfSize.y < lowZ || feature.position.y - feature.halfSize.y > highZ { continue }
            if let hit = feature.intersection(start: from, direction: direction, limit: distance) {
                distance = hit
            }
        }
        return distance
    }

    func visible(from: Actor, to: Actor) -> Bool {
        let start = SIMD3(from.position.x, from.eye, from.position.y)
        let end = SIMD3(to.position.x, to.eye, to.position.y)
        let offset = end - start
        let length = sqrt(offset.x * offset.x + offset.y * offset.y + offset.z * offset.z)
        return length < 0.2 || obstruction(from: start, direction: offset / length, limit: length) >= length - 0.12
    }
}
