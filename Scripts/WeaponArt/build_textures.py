"""Build original normal maps and translucent impact sprites for the game."""
import json
from pathlib import Path

import numpy as np
from PIL import Image

ASSETS = Path(__file__).resolve().parents[2] / "SurvivalBattleRoyale" / "Assets.xcassets"


def save(name, pixels):
    folder = ASSETS / f"{name}.imageset"
    folder.mkdir(exist_ok=True)
    filename = name + ".png"
    Image.fromarray(np.uint8(np.clip(pixels, 0, 1) * 255)).save(folder / filename, optimize=True)
    content = {"images": [{"filename": filename, "idiom": "universal"}], "info": {"author": "xcode", "version": 1}}
    (folder / "Contents.json").write_text(json.dumps(content, separators=(",", ":")) + "\n")


def smooth_noise(grid_size, resolution, seed):
    y, x = np.indices((resolution, resolution), dtype=float) * (grid_size / resolution)
    ix, iy = x.astype(int), y.astype(int)
    ux, uy = x - ix, y - iy
    ux, uy = ux * ux * (3 - 2 * ux), uy * uy * (3 - 2 * uy)
    field = np.random.default_rng(seed).random((grid_size, grid_size))
    sx, sy = (ix+1) % grid_size, (iy+1) % grid_size
    return ((1-ux)*field[iy, ix] + ux*field[iy, sx])*(1-uy) + ((1-ux)*field[sy, ix]+ux*field[sy, sx])*uy


def normals(height, depth):
    du = (np.roll(height, -1, axis=1) - np.roll(height, 1, axis=1)) * depth
    dv = (np.roll(height, -1, axis=0) - np.roll(height, 1, axis=0)) * depth
    normal = np.dstack((-du, dv, np.ones_like(du)))
    return normal / np.linalg.norm(normal, axis=2)[..., None] * 0.5 + 0.5


def materials():
    size = 1024
    y, x = np.indices((size, size), dtype=float) * (2*np.pi/size)
    noise = smooth_noise(46, size, 83)
    fine = smooth_noise(235, size, 12)
    lines = (1 + np.sin(161*y + 2*np.sin(3*x))) * .5
    wear = np.power(np.maximum(lines - .64, 0), 2) * (0.5 + .5*noise)
    save("WeaponAlloyNormal", normals(0.045*noise + .04*fine + .17*wear, 4.8))
    weave = .11*(np.cos(68*x+68*y)*np.cos(68*x-68*y)) + .063*fine
    save("WeaponGripNormal", normals(weave, 5.3))


def sprites():
    size = 256
    y, x = np.indices((size, size), dtype=float) / (size/2) - 1
    radius = np.sqrt(x*x + y*y)
    theta = np.arctan2(y,x)
    noise = smooth_noise(13, size, 699)
    flash_core = np.exp(-radius*radius*45)
    lobe = .30 + .33*np.cos(theta*6 + radius*2)**2
    flash = flash_core*.91 + np.maximum(0, 1 - radius/lobe)**1.45*.73
    flash *= np.clip((1-radius)*4, 0, 1)
    cloud = np.clip(1-radius**1.32,0,1)**2.1
    cloud *= np.clip(.26 + noise*.91 + smooth_noise(5, size, 924)*.25, 0, 1)
    white = np.ones((size,size,3))
    save("EffectFlash", np.dstack((white, flash)))
    save("EffectCloud", np.dstack((white, cloud)))


if __name__ == "__main__":
    materials()
    sprites()
