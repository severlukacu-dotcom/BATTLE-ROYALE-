"""Build the three original character outfits and a mobile skin mesh per outfit.

Run with Python 3. No project build step needs Python outside the model checks.
Axes match SceneKit: +Y up, -Z forward. Vertex colors are linear RGB.
"""
from collections import defaultdict
from math import atan2, cos, pi, sin, sqrt
from pathlib import Path
import json
import struct

HERE = Path(__file__).resolve().parent
OUTPUT = HERE.parents[1] / "SurvivalBattleRoyale" / "Characters" / "Models"

# Absolute positions in the bind pose. Bone order is part of the mesh format.
RIG = [
    ("hips", None, (0., .945, .020)),
    ("spine", "hips", (0., 1.067, .025)),
    ("chest", "spine", (0., 1.266, .020)),
    ("neck", "chest", (0., 1.463, .013)),
    ("head", "neck", (0., 1.583, .004)),
]
for side, direction in [("L", -1), ("R", 1)]:
    for bone, parent, x, y, z in (
        ("shoulder", "chest", .179, 1.395, .021),
        ("elbow", "shoulder", .257, 1.125, .008),
        ("wrist", "elbow", .288, .898, -.022),
        ("thigh", "hips", .092, .936, .018),
        ("knee", "thigh", .108, .511, -.011),
        ("ankle", "knee", .113, .122, .018),
    ):
        qualified = parent if parent in {"chest", "hips"} else f"{parent}{side}"
        RIG.append((f"{bone}{side}", qualified, (direction*x, y, z)))

BONES = {name: index for index, (name, _, _) in enumerate(RIG)}
PALETTES = {
    "Atlas": dict(jacket="#264b50", vest="#354742", trim="#608d7e", pants="#364348",
                  boot="#272e32", pack="#253c3b", skin="#be8c6b", lips="#875756",
                  hair="#2b221e", iris="#48695c", accent="#7dcab8"),
    "Ember": dict(jacket="#75443b", vest="#5c4940", trim="#a37559", pants="#3a3935",
                  boot="#282726", pack="#4c3632", skin="#8e5940", lips="#6b3835",
                  hair="#211b1a", iris="#58412b", accent="#db9262"),
    "Ion": dict(jacket="#474e68", vest="#3e4859", trim="#747c9a", pants="#363c4e",
                boot="#292c36", pack="#383c56", skin="#d19c83", lips="#9e5958",
                hair="#211e30", iris="#4f463a", accent="#9e9cdd"),
}


def rgb(hex_value):
    return tuple(int(hex_value[i:i+2], 16) / 255 for i in (1, 3, 5))


def mix(first, second, value):
    return tuple(a*(1-value)+b*value for a, b in zip(first, second))


def sub(a, b):
    return tuple(x-y for x, y in zip(a, b))


def cross(a, b):
    return a[1]*b[2]-a[2]*b[1], a[2]*b[0]-a[0]*b[2], a[0]*b[1]-a[1]*b[0]


def unit(vector):
    length = sqrt(sum(x*x for x in vector))
    return tuple(x/length for x in vector) if length > 1e-9 else (0., 1., 0.)


def smooth(lower, upper, value):
    t = min(1., max(0., (value-lower)/(upper-lower)))
    return t*t*(3-2*t)


def cloth(value, point, amount=.10):
    x, y, z = point
    variation = sin(y*213+x*31)*cos(z*81-x*23) * amount
    return tuple(min(1, max(0, component*(1+variation))) for component in value)


def blend(first, second, factor):
    return ((first, 1-factor), (second, factor))


class Model:
    def __init__(self, distant=False):
        self.distant = distant
        self.positions = []
        self.colors = []
        self.weights = []
        self.triangles = defaultdict(list)

    def vertex(self, position, color, weights):
        self.positions.append(tuple(position))
        self.colors.append(tuple(c**2.2 for c in color) + (1.,))
        influences = ((weights, 1.),) if isinstance(weights, str) else weights
        self.weights.append(tuple((BONES[bone], value) for bone, value in influences))
        return len(self.positions)-1

    def polygon(self, vertices, material=0):
        for i in range(1, len(vertices)-1):
            self.triangles[material].append((vertices[0], vertices[i], vertices[i+1]))

    def rings(self, rings, color, weights, sides=16, squared=1., material=0, folds=0.):
        """Horizontal cross sections as (height, center X, center Z, half width, half depth)."""
        if self.distant:
            sides = max(6, sides // 2)
        result = []
        for y, x, z, rx, rz in rings:
            row = []
            for tick in range(sides):
                angle = tick*2*pi/sides
                u, v = cos(angle), sin(angle)
                ripple = 1 + folds*sin(3*angle + y*57)
                px = x + rx*(abs(u)**squared)*(1 if u >= 0 else -1)*ripple
                pz = z + rz*(abs(v)**squared)*(1 if v >= 0 else -1)*ripple
                point = px, y, pz
                tone = cloth(color, point) if material == 0 else color
                row.append(self.vertex(point, tone, weights(point) if callable(weights) else weights))
            result.append(row)
        for lower, upper in zip(result, result[1:]):
            for i in range(sides):
                j = (i+1) % sides
                self.polygon((lower[i], upper[i], upper[j], lower[j]), material)
        self.polygon(result[0], material)
        self.polygon(result[-1][::-1], material)
        return result

    def blob(self, center, radius, color, weights, sides=12, levels=7, material=0):
        x, y, z = center
        rx, ry, rz = radius
        if self.distant and max(radius) < .027 and material == 0:
            return
        if self.distant:
            levels = max(3, levels // 2)
        rings = []
        for row in range(levels+1):
            angle = -pi/2+pi*row/levels
            scale = max(.001, cos(angle))
            rings.append((y+ry*sin(angle), x, z, rx*scale, rz*scale))
        self.rings(rings, color, weights, sides=sides, material=material)

    def pouch(self, center, radius, color, bone, sides=12, bevel=.21):
        x, y, z = center
        rx, ry, rz = radius
        if self.distant and max(radius) < .048:
            return
        rings = [(y+ry*f, x, z, rx*k, rz*k)
                 for f, k in [(-1, 1-bevel), (-1+bevel, 1), (1-bevel, 1), (1, 1-bevel)]]
        self.rings(rings, color, bone, sides=sides, squared=.36)

    def export(self, path):
        normals = [[0., 0., 0.] for _ in self.positions]
        for triangles in self.triangles.values():
            for a, b, c in triangles:
                normal = cross(sub(self.positions[b], self.positions[a]), sub(self.positions[c], self.positions[a]))
                for index in (a, b, c):
                    for axis in range(3):
                        normals[index][axis] += normal[axis]
        with path.open("wb") as output:
            output.write(struct.pack("<8sIII", b"VIPACT01", len(self.positions), len(RIG), len(self.triangles)))
            for position, normal, color, influences in zip(self.positions, normals, self.colors, self.weights):
                padded = list(influences) + [(0, 0.)]*(4-len(influences))
                output.write(struct.pack("<3f3f4f4f4B", *position, *unit(normal), *color,
                                         *(weight for _, weight in padded), *(index for index, _ in padded)))
            for index in range(len(self.triangles)):
                triangles = self.triangles[index]
                output.write(struct.pack("<I", len(triangles)))
                for triangle in triangles:
                    output.write(struct.pack("<3I", *triangle))


def outfit(model, tone, variant):
    jacket, vest, trim = (tone[key] for key in ("jacket", "vest", "trim"))
    pants, boot, pack = (tone[key] for key in ("pants", "boot", "pack"))
    accent = tone["accent"]
    graphite = rgb("#292c2b")
    buckle = rgb("#555e5c")
    seam = mix(vest, trim, .45)

    model.rings([
        (.881, 0, .018, .115, .087), (.927, 0, .025, .165, .112),
        (.982, 0, .023, .159, .113), (1.035, 0, .024, .144, .095),
    ], pants, "hips", sides=20, squared=.70)

    torso = [
        (.966, 0, .017, .145, .098), (1.005, 0, .016, .157, .105),
        (1.080, 0, .020, .154, .108), (1.177, 0, .018, .163, .113),
        (1.271, 0, .010, .186, .123), (1.349, 0, .014, .207, .117),
        (1.395, 0, .017, .199, .106), (1.431, 0, .013, .137, .083),
        (1.477, 0, .007, .071, .066), (1.487, 0, -.001, .064, .060),
    ]

    def trunk_weights(point):
        y = point[1]
        return blend("hips", "spine", smooth(.96, 1.10, y)) if y < 1.10 else blend("spine", "chest", smooth(1.10, 1.29, y))

    model.rings(torso, jacket, trunk_weights, sides=20, squared=.71, folds=.045)
    model.rings([
        (.962, 0, .018, .158, .112), (.969, 0, .018, .171, .120),
        (1.002, 0, .018, .169, .120), (1.009, 0, .018, .155, .108),
    ], graphite, "hips", sides=20, squared=.61)
    model.pouch((0, .985, -.106), (.047, .024, .013), buckle, "hips")
    model.pouch((0, .984, -.122), (.030, .011, .003), graphite, "hips")
    model.rings([
        (1.078, 0, .016, .126, .108), (1.112, 0, .014, .158, .118),
        (1.209, 0, .008, .175, .138), (1.303, 0, .006, .175, .137),
        (1.373, 0, .006, .157, .112), (1.394, 0, .004, .105, .093)
    ], vest, trunk_weights, sides=20, squared=.63)
    model.pouch((0, 1.255, -.130), (.103, .082, .029), vest, "chest")
    model.pouch((0, 1.303, -.157), (.073, .015, .006), trim, "chest")
    model.pouch((0, 1.306, -.164), (.032, .005, .003), accent, "chest")
    for y in (1.217, 1.236, 1.256):
        model.pouch((0, y, -.160), (.075, .0027, .0028), seam, "chest", sides=8)
    for x in (-.083, 0, .083):
        model.pouch((x, 1.124, -.13), (.037, .062, .026), vest, "spine")
        model.pouch((x, 1.16, -.144), (.032, .022, .016), trim, "spine")
        model.pouch((x, 1.156, -.161), (.007, .016, .004), graphite, "spine", sides=8)
    for x in (-.138, .138):
        for depth in (-.094, .104):
            model.pouch((x, 1.351, depth), (.022, .105, .013), trim, "chest", sides=10)
        model.pouch((x, 1.32, -.115), (.026, .021, .009), buckle, "chest")
        model.pouch((x, 1.319, -.126), (.015, .008, .004), graphite, "chest")

    model.pouch((0, 1.266, .153), (.143, .184, .089), pack, "chest", sides=16, bevel=.33)
    model.pouch((0, 1.243, .229), (.113, .127, .035), vest, "chest", sides=14, bevel=.32)
    model.pouch((0, 1.325, .239), (.117, .033, .028), trim, "chest", sides=12)
    model.pouch((0, 1.324, .267), (.040, .0045, .0025), accent, "chest", sides=10)
    model.pouch((0, 1.156, .247), (.090, .004, .007), graphite, "chest", sides=8)
    model.pouch((-.166, 1.219, .169), (.035, .087, .044), pack, "chest", sides=12)
    model.pouch((.156, 1.280, .156), (.030, .071, .038), graphite, "chest", sides=10)
    model.rings([(1.315, .158, .167, .007, .007), (1.535, .169, .180, .004, .004)],
                buckle, "chest", sides=7)
    if variant == "Ember":
        model.pouch((.102, 1.421, -.052), (.039, .044, .029), trim, "chest")
    if variant == "Ion":
        model.pouch((-.113, 1.402, .007), (.041, .065, .074), vest, "chest")
        model.pouch((-.15, 1.386, -.034), (.010, .035, .019), accent, "chest", sides=8)

    model.rings([
        (1.423, 0, .004, .064, .060), (1.457, 0, .004, .073, .066),
        (1.493, 0, -.004, .067, .063), (1.507, 0, -.001, .053, .054)
    ], mix(jacket, graphite, .35), "neck", sides=16, folds=.08)

    for side, sign in (("L", -1), ("R", 1)):
        shoulder, elbow, wrist, thigh, knee, ankle = (
            f"{part}{side}" for part in ("shoulder", "elbow", "wrist", "thigh", "knee", "ankle")
        )

        def arm_weights(point):
            y = point[1]
            if y >= 1.34:
                return blend(shoulder, "chest", smooth(1.34, 1.46, y)*.67)
            return blend(elbow, shoulder, smooth(1.064, 1.188, y))

        def leg_weights(point):
            y = point[1]
            if y > .87:
                return blend(thigh, "hips", smooth(.87, .976, y))
            return blend(knee, thigh, smooth(.453, .572, y))

        def sections(specs):
            return [(y, sign*x, z, rx, rz) for y, x, z, rx, rz in specs]

        arm = sections([
            (.906, .286, -.022, .039, .040), (.939, .286, -.016, .045, .045),
            (1.005, .277, -.011, .051, .051), (1.073, .264, -.003, .060, .056),
            (1.119, .257, .008, .057, .061), (1.168, .249, .013, .066, .064),
            (1.230, .225, .018, .070, .071), (1.299, .206, .018, .077, .077),
            (1.374, .188, .019, .072, .079), (1.426, .184, .020, .054, .065),
        ])
        model.rings(arm, jacket, arm_weights, sides=16, squared=.76, folds=.074)
        model.pouch((sign*.229, 1.325, -.048), (.034, .039, .025), vest, shoulder)
        model.pouch((sign*.233, 1.333, -.070), (.021, .007, .006), accent, shoulder, sides=8)
        model.pouch((sign*.256, 1.112, .057), (.049, .045, .027), vest, elbow)
        model.rings(sections([
            (.907, .287, -.021, .042, .040), (.918, .287, -.021, .048, .048),
            (.945, .285, -.018, .044, .046)
        ]), graphite, elbow, sides=12)
        model.blob((sign*.288, .852, -.025), (.040, .054, .028), graphite, wrist, sides=11)
        model.blob((sign*.255, .855, -.042), (.018, .035, .016), boot, wrist, sides=8, levels=4)
        for f in range(4):
            model.blob((sign*(.266+f*.015), .812+(f==3)*.010, -.035), (.010, .032, .016),
                       boot, wrist, sides=7, levels=4)
        model.pouch((sign*.288, .856, .005), (.032, .028, .009), trim, wrist, sides=9)

        model.rings(sections([
            (.128, .113, .016, .049, .050), (.215, .110, .020, .057, .058),
            (.323, .108, .030, .063, .066), (.411, .106, .019, .063, .071),
            (.511, .106, -.012, .063, .071), (.573, .104, -.012, .072, .074),
            (.674, .099, .015, .083, .082), (.782, .095, .018, .086, .101),
            (.882, .084, .023, .090, .102), (.947, .092, .020, .078, .090)
        ]), pants, leg_weights, sides=18, squared=.80, folds=.07)
        model.pouch((sign*.115, .524, -.073), (.061, .080, .033), vest, knee, sides=14)
        model.pouch((sign*.115, .518, -.101), (.049, .044, .009), graphite, knee)
        model.pouch((sign*.115, .526, -.110), (.035, .003, .002), buckle, knee, sides=8)
        model.pouch((sign*.151, .747, -.059), (.045, .086, .038), vest, thigh, sides=12)
        model.pouch((sign*.152, .805, -.067), (.043, .022, .039), trim, thigh, sides=10)
        model.rings(sections([
            (.003, .113, -.041, .047, .102), (.012, .113, -.050, .061, .120),
            (.036, .113, -.050, .063, .121), (.047, .113, -.049, .058, .112)
        ]), graphite, ankle, sides=16, squared=.57)
        model.rings(sections([
            (.040, .113, -.050, .060, .114), (.064, .113, -.051, .060, .112),
            (.084, .113, -.041, .057, .103), (.112, .113, .004, .058, .066),
            (.175, .113, .014, .055, .061), (.224, .111, .013, .056, .057),
            (.235, .111, .016, .045, .049)
        ]), boot, ankle, sides=16, squared=.61)
        for index in range(4):
            y = .101 + index*.025
            z = -.076 + index*.007
            model.pouch((sign*.113, y, z), (.025, .0035, .012), trim, ankle, sides=8)


def read_head(file):
    points, faces = [], []
    for line in (HERE / file).read_text().splitlines():
        tag, *values = line.split()
        if tag == "v":
            points.append(tuple(map(float, values)))
        if tag == "f":
            faces.append(tuple(int(index)-1 for index in values))
    return points, faces


def head(model, tone, variant, source):
    points, faces = source
    face_width, jaw, height = {
        "Atlas": (1., 1.02, 1.), "Ember": (1.04, 1.12, .98), "Ion": (.94, .90, 1.02),
    }[variant]
    skin, lip, hair = (tone[key] for key in ("skin", "lips", "hair"))

    def morph(point):
        x, y, z = point
        jaw_amount = 1-smooth(6.29, 7.10, y)
        width = face_width*(1+(jaw-1)*jaw_amount)
        x *= .72 + .28 * smooth(5.51, 6.12, y)
        cheek = smooth(.16, .53, abs(x)) * (1-smooth(.58, .78, abs(x)))
        cheeks = cheek * smooth(6.73, 7.01, y) * (1-smooth(7.02, 7.31, y))
        return x*.103*width, 1.470+(y-5.72)*.102*height, -(z-.16)*.102-(.008*cheeks if variant == "Ion" else 0)

    def face_color(point):
        x, y, z = point
        front = smooth(.69, 1.38, z)
        lip_mask = (1-smooth(.035, .109, abs(y-6.646))) * (1-smooth(.244, .359, abs(x))) * smooth(1.46, 1.60, z)
        beard = front * smooth(6.12, 6.26, y) * (1-smooth(6.51, 6.76, y))
        cheek = smooth(.28, .50, abs(x)) * (1-smooth(.50, .73, abs(x)))
        cheek *= smooth(6.86, 7.02, y) * (1-smooth(7.05, 7.24, y))
        color = mix(skin, lip, max(lip_mask*.85, cheek*.43))
        if variant != "Ion":
            color = mix(color, hair, beard*(.24 if variant == "Ember" else .14))
        eye_bag = (1-smooth(.03, .108, abs(y-7.14))) * (1-smooth(.099, .22, abs(abs(x)-.31))) * front
        color = mix(color, lip, eye_bag*.24)
        return cloth(color, point, .035)

    for index in range(len(points)):
        point = points[index]
        y = point[1]
        weights = blend("neck", "head", smooth(5.97, 6.42, y))
        model.vertex(morph(point), face_color(point), weights)
    offset = len(model.positions)-len(points)
    for face in faces:
        model.polygon(tuple(offset+v for v in face))

    scalp_indices = {}
    volume = {"Atlas": .019, "Ember": .004, "Ion": .013}[variant]

    def hairline(point):
        x, y, z = point
        hair_y = 6.74 + (1.15 if variant == "Ember" else 1.02)*smooth(-.32, 1.28, z)
        temple = smooth(.41, .70, abs(x))
        hair_y -= .27*temple
        if variant == "Atlas":
            hair_y += .17*x + .055*cos(4*x)
        return y-hair_y

    def scalp_vertex(key, raw):
        if key not in scalp_indices:
            x, y, z = morph(raw)
            normal = unit((x*.95, (y-1.641)*.74, (z+.016)*.80))
            sweep = 1 + .44*sin(raw[0]*3+raw[2]*2.8) if variant == "Atlas" else .8
            weight = .30 + .70*smooth(0,.40,hairline(raw))
            vertex = tuple(p+volume*sweep*weight*n for p, n in zip((x, y, z), normal))
            strand = (1+sin(atan2(x, z+.022)*27 + y*72))*.085
            color = mix(hair, rgb("#6b584a"), strand)
            scalp_indices[key] = model.vertex(vertex, color, "head")
        return scalp_indices[key]

    for face in faces:
        # Clip the scalp surface against the hairline and share edge vertices.
        polygon = []
        for index, other in zip(face, face[1:]+face[:1]):
            a, b = points[index], points[other]
            av, bv = hairline(a), hairline(b)
            if av >= 0:
                polygon.append(scalp_vertex(index,a))
            if (av < 0) != (bv < 0):
                edge = tuple(sorted((index,other)))
                polygon.append(scalp_vertex(edge,mix(a,b,av/(av-bv))))
        if len(polygon) >= 3:
            model.polygon(polygon)

    def face_surface(x, y):
        nearest = .0
        for ids in faces:
            a,b,c = (points[index] for index in ids)
            if not min(a[0],b[0],c[0]) <= x <= max(a[0],b[0],c[0]) or not min(a[1],b[1],c[1]) <= y <= max(a[1],b[1],c[1]):
                continue
            den = (b[1]-c[1])*(a[0]-c[0])+(c[0]-b[0])*(a[1]-c[1])
            if abs(den) < 1e-8:
                continue
            u = ((b[1]-c[1])*(x-c[0]) + (c[0]-b[0])*(y-c[1]))/den
            v = ((c[1]-a[1])*(x-c[0]) + (a[0]-c[0])*(y-c[1]))/den
            w = 1-u-v
            if min(u,v,w) >= 0:
                nearest = max(nearest,u*a[2]+v*b[2]+w*c[2])
        return nearest

    if variant == "Ion":
        model.blob((0, 1.652, .105), (.057, .052, .062), hair, "head", sides=16, levels=10)
        model.blob((0, 1.653, .091), (.047, .041, .046), tone["accent"], "head", sides=14)
        for sign in (-1, 1):
            model.blob((sign*.072, 1.593, -.020), (.006, .014, .007), rgb("#858783"), "head", sides=9)

    for sign in (-1, 1):
        # The eyeballs sit inside the modeled lids. The iris discs follow the curvature.
        x, y, z = morph((sign*.308, 7.284, 1.276))
        model.blob((x, y, z), (.014, .013, .014), rgb("#cfc6b8"), "head", sides=15, levels=9, material=1)
        model.blob((x-sign*.001, y, z-.0121), (.0070, .0068, .0021), tone["iris"], "head", sides=14, levels=6, material=1)
        model.blob((x-sign*.001, y+.0001, z-.0141), (.0033, .0034, .0009), rgb("#16151a"), "head", sides=10, levels=5, material=1)
        if model.distant:
            continue
        brow_rows = []
        for tick in range(13):
            t = tick/12
            px = sign*(.136+.447*t)
            py = 7.481+.071*sin(pi*t)-.021*t
            width = (.019+.020*(1-t))*max(.09,sin(pi*t)**.49)
            row = []
            for step in (-1,1):
                raw_y = py+step*width
                pz = face_surface(px,raw_y)
                x_b,y_b,z_b = morph((px,raw_y,pz))
                row.append(model.vertex((x_b,y_b,z_b-.0012), mix(hair,skin,.15*t), "head"))
            brow_rows.append(row)
        for first, second in zip(brow_rows,brow_rows[1:]):
            quad = (first[0], first[1], second[1], second[0])
            model.polygon(quad if sign > 0 else quad[::-1])


def build_models(output=OUTPUT):
    output.mkdir(parents=True, exist_ok=True)
    (output / "HumanoidRig.json").write_text(json.dumps([
        {"name": name, "parent": parent, "position": position} for name, parent, position in RIG
    ], separators=(",", ":"))+"\n")
    for distant, suffix, source in (
        (False, "", "FaceBase.obj"), (True, "-distant", "FaceDistant.obj"),
    ):
        face = read_head(source)
        for name, values in PALETTES.items():
            model = Model(distant=distant)
            tone = {key: rgb(value) for key, value in values.items()}
            outfit(model, tone, name)
            head(model, tone, name, face)
            model.export(output / f"{name}{suffix}.vipmesh")
            print(f"{name}{suffix}: {len(model.positions)} vertices, {sum(map(len,model.triangles.values()))} triangles")


if __name__ == "__main__":
    build_models()
