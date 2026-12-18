import Foundation

typealias ArtVector = SIMD3<Float>
typealias ArtColor = SIMD3<Float>

enum ArenaMaterial: String, CaseIterable, Codable {
    case earth, stone, wood, wall, metal, glass, leaves, water, road
}

struct ArenaArtVertex: Encodable {
    let position: ArtVector
    let color: ArtColor
    let uv: Point
}

struct ArenaArtMesh: Encodable {
    let material: ArenaMaterial
    var vertices: [ArenaArtVertex] = []
    var indices: [UInt32] = []

    mutating func polygon(_ points: [ArtVector], color: ArtColor, uv: [Point]? = nil) {
        patch(points, colors: Array(repeating: color, count: points.count), uv: uv)
    }

    mutating func patch(_ points: [ArtVector], colors: [ArtColor], uv: [Point]? = nil) {
        let edge = points[1] - points[0]
        let other = points[2] - points[0]
        let horizontal = abs(edge.z * other.x - edge.x * other.z)
        let alongX = abs(edge.y * other.z - edge.z * other.y) < abs(edge.x * other.y - edge.y * other.x)
        let start = UInt32(vertices.count)
        for i in points.indices {
            let p = points[i]
            let mapped = horizontal > 0.005 && abs(edge.y) + abs(other.y) < 0.8
                ? Point(p.x, p.z) : Point(alongX ? p.x : p.z, p.y)
            vertices.append(ArenaArtVertex(position: p, color: colors[i], uv: uv?[i] ?? mapped * 0.46))
        }
        for i in 1..<(points.count - 1) {
            indices += [start, start + UInt32(i), start + UInt32(i + 1)]
        }
    }

    mutating func box(_ center: ArtVector, size: ArtVector, color: ArtColor) {
        let p = center - size / 2
        let q = center + size / 2
        let a = ArtVector(p.x, p.y, p.z), b = ArtVector(q.x, p.y, p.z)
        let c = ArtVector(q.x, p.y, q.z), d = ArtVector(p.x, p.y, q.z)
        let ax = ArtVector(p.x, q.y, p.z), bx = ArtVector(q.x, q.y, p.z)
        let cx = ArtVector(q.x, q.y, q.z), dx = ArtVector(p.x, q.y, q.z)
        polygon([a, ax, bx, b], color: color * 0.90)
        polygon([b, bx, cx, c], color: color * 0.83)
        polygon([c, cx, dx, d], color: color * 0.96)
        polygon([d, dx, ax, a], color: color)
        polygon([ax, dx, cx, bx], color: color * 1.04)
        polygon([a, b, c, d], color: color * 0.68)
    }

    mutating func stem(bottom: ArtVector, top: ArtVector, lower: Float, upper: Float,
                       color: ArtColor, sides: Int = 7) {
        let delta = top - bottom
        let direction = artUnit(delta)
        let tangent = artUnit(artCross(direction, abs(direction.y) > 0.80 ? ArtVector(1, 0, 0) : ArtVector(0, 1, 0)))
        let normal = artCross(direction, tangent)
        for side in 0..<sides {
            func rim(_ index: Int) -> ArtVector {
                let angle = Float(index) * 2 * .pi / Float(sides)
                return tangent * cos(angle) + normal * sin(angle)
            }
            let a = rim(side), b = rim(side + 1)
            polygon([bottom + a * lower, bottom + b * lower, top + b * upper, top + a * upper],
                    color: color * (side.isMultiple(of: 2) ? 1 : 0.83))
        }
    }
}

struct ArenaArtTile: Encodable {
    let center: Point
    let decoration: Bool
    let meshes: [ArenaArtMesh]
}

private struct ArenaArtTileBuilder {
    var meshes: [ArenaMaterial: ArenaArtMesh] = [:]
    subscript(surface: ArenaMaterial) -> ArenaArtMesh {
        get { meshes[surface, default: ArenaArtMesh(material: surface)] }
        _modify { yield &meshes[surface, default: ArenaArtMesh(material: surface)] }
    }
}

func artCross(_ a: ArtVector, _ b: ArtVector) -> ArtVector {
    ArtVector(a.y * b.z - a.z * b.y, a.z * b.x - a.x * b.z, a.x * b.y - a.y * b.x)
}

func artUnit(_ value: ArtVector) -> ArtVector {
    let length = sqrt(value.x * value.x + value.y * value.y + value.z * value.z)
    return length > 0.00001 ? value / length : ArtVector(0, 1, 0)
}

private func artRGB(_ value: UInt32) -> ArtColor {
    func linear(_ bits: UInt32) -> Float { pow(Float(bits & 255) / 255, 2.2) }
    return ArtColor(linear(value >> 16), linear(value >> 8), linear(value))
}

private func artBlend(_ a: ArtColor, _ b: ArtColor, _ ratio: Float) -> ArtColor {
    a + (b - a) * ratio
}

private func artSmooth(_ lo: Float, _ hi: Float, _ value: Float) -> Float {
    let t = bounded((value - lo) / (hi - lo), 0, 1)
    return t * t * (3 - 2 * t)
}

struct ArenaArt {
    private let arena: Arena
    private var frost: Bool { arena.id == .frost }

    init(arena: Arena) { self.arena = arena }

    func makeTiles() -> [ArenaArtTile] {
        var tiles: [ArenaArtTile] = []
        let spacing: Float = 24
        for x in -7..<7 {
            for z in -7..<7 {
                let start = Point(Float(x), Float(z)) * spacing
                let center = start + Point(repeating: spacing / 2)
                let ground = terrain(start: start, extent: spacing, segments: 8)
                tiles.append(ArenaArtTile(center: center, decoration: false, meshes: [ground]))
                // Place game cover in its original footprint. Detail scatter stays separate.
                var objects = ArenaArtTileBuilder()
                for cover in arena.cover where point(cover.position, belongsTo: start, extent: spacing) {
                    add(cover, to: &objects)
                }
                backdrop(start: start, extent: spacing, builder: &objects)
                if !objects.meshes.isEmpty {
                    tiles.append(tile(center, builder: objects, small: false))
                }
                if max(abs(center.x), abs(center.y)) < 117 {
                    let grass = scatter(start: start, extent: spacing, seed: UInt64((x + 8) * 32 + z + 10))
                    if !grass.meshes.isEmpty {
                        tiles.append(tile(center, builder: grass, small: true))
                    }
                }
            }
        }
        tiles.append(ArenaArtTile(center: .zero, decoration: false,
                                 meshes: frost ? [roads(), ocean()] : [roads()]))
        return tiles
    }

    private func tile(_ center: Point, builder: ArenaArtTileBuilder, small: Bool) -> ArenaArtTile {
        let meshes = ArenaMaterial.allCases.compactMap { builder.meshes[$0] }
        return ArenaArtTile(center: center, decoration: small, meshes: meshes)
    }

    private func point(_ p: Point, belongsTo start: Point, extent: Float) -> Bool {
        p.x >= start.x && p.y >= start.y && p.x < start.x + extent && p.y < start.y + extent
    }

    // The central surface stays within centimeters of the original collision plane.
    // Landforms begin outside the playable square and never change match geometry.
    func height(at point: Point) -> Float {
        let x = point.x, z = point.y
        let edge = max(abs(x), abs(z))
        let inside = (sin(x * 0.36 + z * 0.16) * cos(z * 0.27) - 1) * 0.023
        if frost {
            let transition = artSmooth(94, 107, edge + sin(x * 0.16 + z * 0.09) * 1.4)
            let bank = (sin(x * 0.22) * cos(z * 0.31) + 0.42) * transition
            var result = inside - transition * 4.2 + bank
            for (center, strength, radius) in [(Point(-127, -113), Float(21), Float(32)),
                                               (Point(138, -137), 31, 30),
                                               (Point(-150, 88), 17, 28),
                                               (Point(125, 130), 13, 25)] {
                let falloff = max(0, 1 - magnitude(point - center) / radius)
                result += pow(falloff, 1.15) * strength * (0.89 + sin(x * 0.39 - z * 0.12) * 0.13)
            }
            return result
        }
        let rise = artSmooth(104, 128, edge)
        let ridges = 12 + sin(x * 0.095 + z * 0.065) * 6 + cos(z * 0.14 - x * 0.09) * 5
        let strata = sin(x * 0.34 - z * 0.21) * 2.3 + sin(z * 0.54) * 0.9
        return inside + rise * max(1, ridges + strata)
    }

    private func tint(at p: Point, height: Float) -> ArtColor {
        let patches = artSmooth(-0.68, 0.72, sin(p.x * 0.19 + p.y * 0.07) * cos(p.y * 0.21)
                                + 0.29 * sin(p.x * 0.91 + p.y * 0.53))
        let edge = max(abs(p.x), abs(p.y))
        if frost {
            let meadow = artBlend(artRGB(0x607651), artRGB(0x3b5540), patches)
            let rock = artBlend(artRGB(0x59666a), artRGB(0x87908a), patches)
            let shore = artBlend(artRGB(0x53595a), artRGB(0x807e6b), patches)
            if edge < 89 { return meadow }
            let coast = artBlend(meadow, shore, artSmooth(89, 99, edge))
            let hill = artBlend(rock, artRGB(0x9ba4a5), artSmooth(10, 17, height))
            return artBlend(coast, hill, artSmooth(0.25, 3.8, height))
        }
        let sand = artBlend(artRGB(0xa17c59), artRGB(0xc1a077), patches)
        let layers = artBlend(artRGB(0xb68159), artRGB(0x70452f),
                             artSmooth(-0.35, 0.90, sin(height * 0.9 + p.x * 0.032)))
        return artBlend(sand, layers, artSmooth(1, 10, height))
    }

    private func terrain(start: Point, extent: Float, segments: Int) -> ArenaArtMesh {
        var mesh = ArenaArtMesh(material: .earth)
        let step = extent / Float(segments)
        for z in 0..<segments {
            for x in 0..<segments {
                let p = start + Point(Float(x), Float(z)) * step
                let corners = [p, p + Point(0, step), p + Point(step, step), p + Point(step, 0)]
                let heights = corners.map { height(at: $0) }
                let colors = zip(corners, heights).map { tint(at: $0.0, height: $0.1) }
                let vertices = zip(corners, heights).map { ArtVector($0.0.x, $0.1, $0.0.y) }
                mesh.patch(vertices, colors: colors, uv: corners.map { $0 * 0.25 })
            }
        }
        return mesh
    }

    private func roadCenters(_ p: Float) -> (Float, Float) {
        (1 + sin(p * 0.059) * 1.6, -13 + cos(p * 0.077) * 1.15)
    }

    private func roads() -> ArenaArtMesh {
        var mesh = ArenaArtMesh(material: .road)
        for vertical in [true, false] {
            let width: Float = vertical ? 3.1 : 2.65
            let inner = frost ? artRGB(0x61615a) : artRGB(0xa58b69)
            let shoulder = frost ? artRGB(0x6f725e) : artRGB(0xb59670)
            for index in -89..<89 {
                let q = Float(index)
                if !vertical && q > -2.5 && q < 5 { continue }
                for lane in 0..<4 {
                    let edges: [Float] = [-width - 0.60, -width, 0, width, width + 0.60]
                    func roadPoint(_ progress: Float, _ edge: Float) -> ArtVector {
                        let lane = roadCenters(progress)
                        let p = vertical ? Point(lane.0 + edge, progress) : Point(progress, lane.1 + edge)
                        return ArtVector(p.x, height(at: p) + 0.043, p.y)
                    }
                    let a = roadPoint(q, edges[lane]), b = roadPoint(q + 1, edges[lane])
                    let c = roadPoint(q + 1, edges[lane + 1]), d = roadPoint(q, edges[lane + 1])
                    let colors = lane == 0 ? [shoulder, shoulder, inner, inner] :
                        lane == 3 ? [inner, inner, shoulder, shoulder] : Array(repeating: inner, count: 4)
                    mesh.patch(vertical ? [a, b, c, d] : [d, c, b, a],
                               colors: vertical ? colors : colors.reversed().map { $0 })
                }
                if vertical && index.isMultiple(of: 5) && frost {
                    let x = roadCenters(q).0
                    mesh.box(ArtVector(x, height(at: Point(x, q)) + 0.052, q),
                             size: ArtVector(0.08, 0.016, 1.55), color: artRGB(0xbeb49a))
                }
            }
        }
        return mesh
    }

    private func ocean() -> ArenaArtMesh {
        var mesh = ArenaArtMesh(material: .water)
        let edge: Float = 166
        for x in -8..<8 {
            for z in -8..<8 {
                let step = edge / 8
                let a = Float(x) * step, b = Float(z) * step
                let points = [ArtVector(a, -1.72, b), ArtVector(a, -1.72, b + step),
                              ArtVector(a + step, -1.72, b + step), ArtVector(a + step, -1.72, b)]
                mesh.patch(points, colors: points.map {
                    let coast = abs(max(abs($0.x), abs($0.z)) - 99)
                    return artBlend(artRGB(0x579192), artRGB(0x284b60), artSmooth(0, 26, coast))
                }, uv: points.map { Point($0.x * 0.18, $0.z * 0.18) })
            }
        }
        return mesh
    }

    private func backdrop(start: Point, extent: Float, builder: inout ArenaArtTileBuilder) {
        let edge = max(abs(start.x + extent / 2), abs(start.y + extent / 2))
        guard edge > 101 && edge < 160 else { return }
        let seed = UInt64((Int(start.x) + 200) * 400 + Int(start.y) + 201)
        var random = MatchRandom(seed: seed + (frost ? 987 : 267))
        for index in 0..<(frost ? 13 : 8) {
            let position = start + Point(random.value(0, extent), random.value(0, extent))
            let altitude = height(at: position)
            let width = max(abs(position.x), abs(position.y))
            guard width > 103, altitude > (frost ? -0.4 : 1) else { continue }
            let base = ArtVector(position.x, altitude - 0.18, position.y)
            if frost && !index.isMultiple(of: 4) {
                tree(base, height: random.value(3.1, 5.5), seed: seed + UInt64(index), distant: true, tile: &builder)
            } else {
                let radius = random.value(0.50, 2.6)
                rock(base, width: radius, height: radius * 0.88, depth: radius * 0.69,
                     seed: random.value(0, 28), color: frost ? artRGB(0x5d6866) : artRGB(0x9b6b46),
                     mesh: &builder[.stone])
            }
        }
    }

    private func scatter(start: Point, extent: Float, seed: UInt64) -> ArenaArtTileBuilder {
        var tile = ArenaArtTileBuilder()
        var rng = MatchRandom(seed: seed * (frost ? 593 : 1087))
        for _ in 0..<(frost ? 78 : 45) {
            let p = start + Point(rng.value(0, extent), rng.value(0, extent))
            let edge = max(abs(p.x), abs(p.y))
            let floor = height(at: p)
            let r = roadCenters(p.y).0, c = roadCenters(p.x).1
            guard floor > (frost ? -0.35 : -1), edge < 109,
                  abs(p.x - r) > 4.1, abs(p.y - c) > 3.6,
                  !arena.cover.contains(where: { $0.contains(p, margin: 0.26) }) else { continue }
            let clearGround = arena.sites.contains { magnitude($0 - p) < 4.0 }
            if clearGround && rng.value(0, 1) < 0.79 { continue }
            let size = clearGround ? rng.value(0.09, 0.16) : rng.value(0.13, frost ? 0.52 : 0.61)
            let root = ArtVector(p.x, floor + 0.022, p.y)
            if rng.value(0, 1) > 0.91 {
                let tint = frost ? artRGB(0x62695e) : artRGB(0xa28567)
                rock(root, width: size * 1.1, height: size * 0.38, depth: size * 0.85,
                     seed: rng.value(0, 6), color: tint, mesh: &tile[.stone])
            } else {
                foliage(root, size: size, style: rng.value(0, 1), random: &rng, mesh: &tile[.leaves])
            }
        }
        return tile
    }

    private func foliage(_ base: ArtVector, size: Float, style: Float, random: inout MatchRandom, mesh: inout ArenaArtMesh) {
        let low = frost ? artRGB(0x4b5f40) : artRGB(0x826448)
        let high = frost ? artRGB(0x8b9c63) : artRGB(0xc0a474)
        let count = style > 0.73 ? 8 : 5
        for blade in 0..<count {
            let angle = Float(blade) * 2.399 + random.value(-0.2, 0.2)
            let forward = ArtVector(cos(angle), 0, sin(angle))
            let cross = ArtVector(-forward.z, 0, forward.x)
            let baseWidth = size * random.value(0.045, frost ? 0.12 : 0.17)
            let height = size * random.value(0.57, 1.12)
            let start = base + forward * size * random.value(0.10, 0.38)
            let knee = start + forward * height * 0.30 + ArtVector(0, height * 0.69, 0)
            let top = knee + forward * height * 0.37 + ArtVector(0, height * 0.31, 0)
            let color = artBlend(low, high, random.value(0.13, 0.91))
            mesh.patch([start - cross * baseWidth, start + cross * baseWidth,
                        knee + cross * baseWidth * 0.52, knee - cross * baseWidth * 0.52],
                       colors: [low, low, color, color],
                       uv: [Point(0, 0), Point(1, 0), Point(1, 0.64), Point(0, 0.64)])
            mesh.polygon([knee - cross * baseWidth * 0.52, knee + cross * baseWidth * 0.52, top],
                         color: color * 1.14, uv: [Point(0, 0.64), Point(1, 0.64), Point(0.5, 1)])
        }
    }

    private func add(_ cover: Cover, to tile: inout ArenaArtTileBuilder) {
        let base = ArtVector(cover.position.x, 0, cover.position.y)
        let size = ArtVector(cover.halfSize.x * 2, cover.height, cover.halfSize.y * 2)
        let variant = cover.id / 4
        switch cover.style {
        case .building:
            building(base, size: size, variant: variant, tile: &tile)
        case .container:
            container(base, size: size, variant: variant, tile: &tile)
        case .barrier:
            let concrete = frost ? artRGB(0x828681) : artRGB(0xa79073)
            tile[.stone].box(base + ArtVector(0, size.y * 0.5, 0), size: size, color: concrete)
            tile[.stone].box(base + ArtVector(0, size.y * 0.74, 0), size: ArtVector(size.x + 0.012, 0.065, size.z + 0.012), color: concrete * 0.71)
        case .rock:
            let color = frost ? artRGB(0x6a7470) : artRGB(0xae7952)
            rock(base, width: size.x * 0.5, height: size.y, depth: size.z * 0.5,
                 seed: Float(cover.id), color: color, mesh: &tile[.stone])
        case .tree:
            tree(base, height: size.y, seed: UInt64(cover.id * 65 + 1), tile: &tile)
        }
    }

    private func rock(_ base: ArtVector, width: Float, height: Float, depth: Float,
                      seed: Float, color: ArtColor, mesh: inout ArenaArtMesh) {
        let sides = 7
        var rows: [[ArtVector]] = []
        for (index, scale) in [Float(0.78), 1.0, 0.73, 0.27].enumerated() {
            let y = [Float(0), 0.32, 0.74, 0.98][index]
            rows.append((0..<sides).map { indexInRow in
                let phi = 2 * .pi * Float(indexInRow) / Float(sides)
                let radius = scale * (0.87 + 0.13 * cos(seed + phi * 2 + y))
                let x = width * (cos(phi) * radius + sin(seed + y) * y * 0.15)
                let z = depth * (sin(phi) * radius + cos(seed + y) * y * 0.12)
                let altitude = height * (y + sin(seed + phi * 3) * 0.06 * (1 - abs(2 * y - 1)))
                return base + ArtVector(x, altitude, z)
            })
        }
        for level in 0..<(rows.count - 1) {
            for i in 0..<sides {
                let next = (i + 1) % sides
                let tone = color * (0.76 + 0.13 * Float(level) + 0.12 * sin(seed + Float(i)))
                mesh.polygon([rows[level][i], rows[level + 1][i], rows[level + 1][next], rows[level][next]], color: tone)
            }
        }
        mesh.polygon(rows[rows.count - 1].reversed().map { $0 }, color: color * 1.12)
    }

    private func tree(_ base: ArtVector, height: Float, seed: UInt64, distant: Bool = false, tile: inout ArenaArtTileBuilder) {
        var rng = MatchRandom(seed: seed)
        let sway = ArtVector(rng.value(-0.24, 0.24), 0, rng.value(-0.24, 0.24))
        let wood = frost ? artRGB(0x564938) : artRGB(0x775d45)
        let dark = frost ? artRGB(0x293e33) : artRGB(0x55583c)
        let gold = frost ? artRGB(0x607750) : artRGB(0x969061)
        let middle = base + sway * 0.37 + ArtVector(0, height * 0.47, 0)
        let crown = base + sway + ArtVector(0, height * 0.97, 0)
        tile[.wood].stem(bottom: base, top: middle, lower: 0.25, upper: 0.13, color: wood)
        tile[.wood].stem(bottom: middle, top: crown, lower: 0.13, upper: 0.028, color: wood)
        let levels = frost && !distant ? 7 : 4
        for level in 0..<levels {
            let fraction = Float(level) / Float(levels)
            let y = height * (frost ? 0.30 + 0.62 * fraction : 0.49 + 0.32 * fraction)
            let center = base + sway * (y / height) + ArtVector(0, y, 0)
            let branches = distant ? 5 : frost ? 8 : 6
            let core = height * (frost ? 0.096 - fraction * 0.062 : 0.076 - fraction * 0.027)
            if !distant {
                rock(center - ArtVector(0, core * 0.5, 0), width: core, height: core * 2.5, depth: core * 0.91,
                     seed: Float(level) + Float(seed % 11), color: artBlend(dark, gold, 0.37), mesh: &tile[.leaves])
            }
            for index in 0..<branches {
                let theta = Float(index) * 2 * .pi / Float(branches) + Float(level) * 1.37 + rng.value(-0.17, 0.17)
                let outward = ArtVector(cos(theta), 0, sin(theta))
                let tangent = ArtVector(-outward.z, 0, outward.x)
                let spread = height * (frost ? 0.24 - 0.19 * fraction : 0.21 - 0.07 * fraction)
                let length = spread * rng.value(0.82, 1.26)
                let tip = center + outward * length + ArtVector(0, frost ? -length * 0.10 : length * 0.16, 0)
                let shoulder = center + outward * length * 0.56
                let up = shoulder + ArtVector(0, length * (frost ? 0.38 : 0.63), 0)
                let left = shoulder + tangent * (length * 0.32) - ArtVector(0, length * 0.11, 0)
                let right = shoulder - tangent * (length * 0.39)
                let shade = artBlend(dark, gold, rng.value(0.26, 0.77))
                tile[.leaves].polygon([center, left, up], color: shade * 0.84)
                tile[.leaves].polygon([left, tip, up], color: shade)
                tile[.leaves].polygon([tip, right, up], color: shade * 1.16)
                tile[.leaves].polygon([right, center, up], color: shade * 0.93)
                if level < 4 && !distant {
                    tile[.wood].stem(bottom: center - ArtVector(0, 0.13, 0), top: shoulder,
                                     lower: 0.035, upper: 0.014, color: wood, sides: 4)
                }
            }
        }
    }

    private func building(_ base: ArtVector, size: ArtVector, variant: Int, tile: inout ArenaArtTileBuilder) {
        let x = size.x / 2, z = size.z / 2
        let height = size.y
        let roofBase = height - (variant.isMultiple(of: 3) ? 0.38 : 0.73)
        let wallColors: [UInt32] = frost ? [0x889090, 0x897865, 0x77857d] : [0xb49677, 0xb58e68, 0xa58c71]
        let roofColors: [UInt32] = frost ? [0x505d60, 0x514840, 0x576766] : [0x765844, 0x796e59, 0x706459]
        let wall = artRGB(wallColors[variant % wallColors.count])
        let roof = artRGB(roofColors[variant % roofColors.count])
        let baseStone = frost ? artRGB(0x555b5b) : artRGB(0x8c725b)
        let framing = frost ? artRGB(0x474e4a) : artRGB(0x6b5846)
        let glass = frost ? artRGB(0x456272) : artRGB(0x554f4d)
        let door = frost ? artRGB(0x4f5e53) : artRGB(0x76594a)

        tile[.wall].box(base + ArtVector(0, roofBase / 2, 0), size: ArtVector(size.x, roofBase, size.z), color: wall)
        tile[.stone].box(base + ArtVector(0, 0.23, 0), size: ArtVector(size.x + 0.04, 0.46, size.z + 0.04), color: baseStone)
        tile[.wood].box(base + ArtVector(0, 0.54, 0), size: ArtVector(size.x + 0.055, 0.11, size.z + 0.055), color: framing)
        let bands: [Float] = variant.isMultiple(of: 2) ? [0.82, 1.06, 1.30, 2.96, 3.21, 3.46] : [1.29, 3.04]
        for y in bands {
            tile[.wall].box(base + ArtVector(0, y, 0), size: ArtVector(size.x + 0.012, 0.018, size.z + 0.012),
                            color: wall * (y < 2 ? 0.74 : 0.84))
        }

        let a = base + ArtVector(-x, roofBase, -z)
        let b = base + ArtVector(-x, roofBase, z)
        let c = base + ArtVector(x, roofBase, z)
        let d = base + ArtVector(x, roofBase, -z)
        let ridgeA = base + ArtVector(0, height, -z)
        let ridgeB = base + ArtVector(0, height, z)
        tile[.wall].polygon([a, ridgeA, d], color: wall * 0.84)
        tile[.wall].polygon([c, ridgeB, b], color: wall)
        tile[.metal].polygon([a, b, ridgeB, ridgeA], color: roof)
        tile[.metal].polygon([ridgeA, ridgeB, c, d], color: roof * 1.08)
        let ribs = 13
        for i in 0..<ribs {
            let p = -z + 2 * z * Float(i) / Float(ribs - 1)
            let peak = base + ArtVector(0, height + 0.019, p)
            for side: Float in [-1, 1] {
                let gutter = base + ArtVector(side * x, roofBase + 0.016, p)
                tile[.metal].stem(bottom: gutter, top: peak, lower: 0.023, upper: 0.023,
                                  color: roof * 1.29, sides: 4)
            }
        }
        for sign: Float in [-1, 1] {
            tile[.metal].box(base + ArtVector(x * sign, roofBase - 0.09, 0),
                             size: ArtVector(0.075, 0.16, size.z), color: roof * 0.76)
            let face = z * sign
            for column in -1...1 {
                let offset = Float(column) * 2.43
                if sign < 0 && column == 0 {
                    let trim = base + ArtVector(offset, 1.22, face - 0.014)
                    tile[.stone].box(trim, size: ArtVector(1.36, 2.39, 0.07), color: baseStone)
                    tile[.wood].box(trim + ArtVector(0, -0.07, -0.044),
                                    size: ArtVector(1.12, 2.19, 0.06), color: door)
                    tile[.metal].box(trim + ArtVector(0.40, -0.29, -0.081),
                                     size: ArtVector(0.11, 0.052, 0.037), color: roof * 1.46)
                    tile[.metal].box(base + ArtVector(0, 2.55, face - 0.04),
                                     size: ArtVector(0.64, 0.16, 0.07), color: roof * 1.32)
                } else {
                    window(base + ArtVector(offset, 2.04, face), facingX: false, sign: sign,
                           wide: 1.23, tall: 1.16, closed: (column + variant + 1).isMultiple(of: 5),
                           framing: framing, glass: glass, tile: &tile)
                }
            }
            for loc: Float in [-1.68, 1.68] {
                window(base + ArtVector(sign * x, 2.16, loc), facingX: true, sign: sign,
                       wide: 1.44, tall: 0.98, closed: false, framing: framing, glass: glass, tile: &tile)
            }
        }
        if variant.isMultiple(of: 2) {
            let vent = base + ArtVector(-1.38, roofBase + 0.35, 0.85)
            tile[.stone].box(vent, size: ArtVector(0.62, 0.49, 0.54), color: baseStone)
            tile[.metal].box(vent + ArtVector(0, 0.27, 0), size: ArtVector(0.72, 0.12, 0.62), color: roof)
        }
    }

    private func window(_ center: ArtVector, facingX: Bool, sign: Float, wide: Float, tall: Float,
                        closed: Bool, framing: ArtColor, glass: ArtColor, tile: inout ArenaArtTileBuilder) {
        func part(_ u: Float, _ y: Float, _ layer: Float, _ w: Float, _ h: Float, _ depth: Float) -> (ArtVector, ArtVector) {
            facingX ? (center + ArtVector(layer * sign, y, u), ArtVector(depth, h, w))
                : (center + ArtVector(u, y, layer * sign), ArtVector(w, h, depth))
        }
        let frame = part(0, 0, 0.015, wide, tall, 0.065)
        tile[.wood].box(frame.0, size: frame.1, color: framing)
        let pane = part(0, 0, 0.052, wide - 0.13, tall - 0.13, 0.021)
        if closed {
            tile[.wood].box(pane.0, size: pane.1, color: framing * 0.81)
        } else {
            tile[.glass].box(pane.0, size: pane.1, color: glass)
            let joint = part(0, 0, 0.07, 0.045, tall - 0.10, 0.034)
            tile[.wood].box(joint.0, size: joint.1, color: framing * 1.28)
            let upper = part(0, tall * 0.20, 0.069, wide - 0.09, 0.047, 0.032)
            tile[.wood].box(upper.0, size: upper.1, color: framing * 1.19)
        }
        let sill = part(0, -tall / 2 - 0.016, 0.044, wide + 0.16, 0.078, 0.091)
        tile[.stone].box(sill.0, size: sill.1, color: framing * 1.42)
    }

    private func container(_ base: ArtVector, size: ArtVector, variant: Int, tile: inout ArenaArtTileBuilder) {
        let palette: [UInt32] = frost ? [0x536c69, 0x7b6150, 0x58717c] : [0x9a6249, 0x777462, 0x677b78]
        let panel = artRGB(palette[variant % palette.count])
        let rim = artRGB(frost ? 0x505b59 : 0x6b5b4d)
        tile[.metal].box(base + ArtVector(0, size.y / 2, 0),
                         size: ArtVector(size.x - 0.10, size.y, size.z - 0.10), color: panel)
        for sign: Float in [-1, 1] {
            for corrugation in -13...13 {
                let x = Float(corrugation) * size.x / 28
                let shade = corrugation.isMultiple(of: 5) ? panel * 0.72 : panel * 1.18
                tile[.metal].box(base + ArtVector(x, size.y * 0.53, sign * size.z * 0.494),
                                 size: ArtVector(0.062, size.y * 0.82, 0.071), color: shade)
            }
            for y in [Float(0.13), size.y - 0.12] {
                tile[.metal].box(base + ArtVector(0, y, sign * size.z * 0.49),
                                 size: ArtVector(size.x, 0.17, 0.105), color: rim)
            }
            for door: Float in [-1, 1] {
                tile[.metal].box(base + ArtVector(sign * size.x * 0.493, size.y / 2, door * size.z * 0.23),
                                 size: ArtVector(0.045, size.y * 0.86, size.z * 0.423), color: panel * 0.92)
                tile[.metal].box(base + ArtVector(sign * size.x * 0.503, size.y / 2, door * size.z * 0.20),
                                 size: ArtVector(0.041, size.y * 0.78, 0.048), color: rim * 1.27)
            }
        }
    }
}
