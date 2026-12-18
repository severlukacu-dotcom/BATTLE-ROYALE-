"""Validate game-ready character meshes in source or in the packaged app."""
import argparse
import json
from math import isfinite
from pathlib import Path
import struct

HEADER = struct.Struct("<8sIII")
VERTEX = struct.Struct("<3f3f4f4f4B")


def check(path, bone_count):
    data = path.read_bytes()
    magic, count, bones, groups = HEADER.unpack_from(data)
    assert magic == b"VIPACT01" and 0 < count <= 25_000 and bones == bone_count and groups == 2, path
    end = HEADER.size + count * VERTEX.size
    assert end < len(data), path
    heights = []
    for vertex in VERTEX.iter_unpack(data[HEADER.size:end]):
        xyz, normal = vertex[:3], vertex[3:6]
        color, weights, joints = vertex[6:10], vertex[10:14], vertex[14:18]
        assert all(isfinite(component) for component in vertex[:14]), path
        assert .97 < sum(component*component for component in normal) < 1.03, path
        assert all(0 <= value <= 1 for value in (*color, *weights)) and abs(sum(weights)-1) < .0002, path
        assert max(joints) < bones and abs(xyz[0]) < .45 and abs(xyz[2]) < .4, path
        heights.append(xyz[1])
    assert -.01 <= min(heights) < .02 and 1.72 < max(heights) < 1.82, path
    triangle_count = 0
    for _ in range(groups):
        length, = struct.unpack_from("<I", data, end)
        end += 4
        assert length > 0 and end + length*12 <= len(data), path
        assert all(index < count for index, in struct.iter_unpack("<I", data[end:end+length*12])), path
        end += length * 12
        triangle_count += length
    assert end == len(data), path
    return triangle_count


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("directory", type=Path)
    args = parser.parse_args()
    rig = json.loads((args.directory / "HumanoidRig.json").read_text())
    seen = set()
    for bone in rig:
        name, parent, position = bone["name"], bone["parent"], bone["position"]
        assert name not in seen and (parent in seen or (not seen and parent is None))
        assert len(position) == 3 and all(isfinite(value) for value in position)
        seen.add(name)
    assert len(rig) == 17 and rig[0]["name"] == "hips"
    for outfit in ("Atlas", "Ember", "Ion"):
        close = check(args.directory / f"{outfit}.vipmesh", len(rig))
        far = check(args.directory / f"{outfit}-distant.vipmesh", len(rig))
        assert far < close / 2 and close < 17_000, outfit
        print(f"{outfit}: {close} nearby / {far} distant triangles")


if __name__ == "__main__":
    main()
