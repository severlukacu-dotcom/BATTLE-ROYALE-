"""Generate the original tileable surface textures and six-face skies."""
import json
from pathlib import Path

import numpy as np
from PIL import Image

OUTPUT = Path(__file__).resolve().parents[2] / "SurvivalBattleRoyale" / "Assets.xcassets"
SIZE = 384


def save(name, rgb):
    folder = OUTPUT / f"{name}.imageset"
    folder.mkdir(exist_ok=True)
    filename = name + ".jpg"
    if rgb.ndim == 2:
        rgb = np.repeat(rgb[..., None], 3, axis=-1)
    Image.fromarray(np.uint8(np.clip(rgb, 0, 1) * 255), "RGB").save(folder / filename, quality=88, optimize=True)
    record = {"images": [{"filename": filename, "idiom": "universal"}], "info": {"author": "xcode", "version": 1}}
    (folder / "Contents.json").write_text(json.dumps(record, separators=(",", ":")) + "\n")


def noise(period, seed, shape=(SIZE, SIZE)):
    """Smooth, periodic two-dimensional value noise."""
    y, x = np.indices(shape, dtype=float)
    x *= period[0] / shape[1]
    y *= period[1] / shape[0]
    a, b = np.floor(x).astype(int), np.floor(y).astype(int)
    u, v = x - a, y - b
    u, v = u*u*(3-2*u), v*v*(3-2*v)
    field = np.random.default_rng(seed).random((period[1], period[0]))
    c, d = (a+1) % period[0], (b+1) % period[1]
    return ((1-u)*field[b,a]+u*field[b,c])*(1-v)+((1-u)*field[d,a]+u*field[d,c])*v


def normal_map(height, strength):
    dx = (np.roll(height, -1, axis=1) - np.roll(height, 1, axis=1)) * strength
    dy = (np.roll(height, -1, axis=0) - np.roll(height, 1, axis=0)) * strength
    z = np.ones_like(dx)
    return np.dstack((-dx, dy, z)) / np.sqrt(dx*dx + dy*dy + z*z)[..., None] * .5 + .5


def surfaces():
    y, x = np.indices((SIZE, SIZE), dtype=float) / SIZE
    blotch = noise((7, 7), 31)
    gravel = noise((96, 96), 12)
    grain = noise((180, 180), 47)
    thin = noise((36, 30), 5)
    dirt = .73 + .13*blotch + .09*gravel + .10*grain
    pebble = np.clip((gravel - .74) * 2.2, 0, .36)
    rock = .63 + .21*blotch + .12*thin + .08*grain
    fractures = np.maximum(0, 1 - np.abs(np.sin(2*np.pi*(x*3+y*2) + thin*7)) * 9)
    plaster = .75 + .15*blotch + .07*grain - .17*np.maximum(0, .34-thin)
    bark = noise((44, 7), 2) * .25 + noise((96, 15), 14) * .16 + .56
    leaves = .72 + noise((24, 21), 80) * .18 + grain * .12
    waves = np.sin(2*np.pi*(x*7 + y*13) + blotch*6) * .12 + noise((48, 24), 43) * .15 + .68
    save("MapEarth", dirt + pebble*.12)
    save("MapEarthNormal", normal_map(gravel*.14 + thin*.12 + pebble*.28, 3.0))
    save("MapRoad", .66 + .12*blotch + .12*gravel + .13*grain)
    save("MapStone", rock - fractures * .08)
    save("MapStoneNormal", normal_map(rock - fractures * .1, 3.0))
    save("MapWall", plaster)
    save("MapWood", bark)
    save("MapMetal", .74 + .12*blotch + .13*noise((7, 91), 82))
    save("MapLeaves", leaves)
    save("MapWater", waves)
    save("MapWaterNormal", normal_map(waves, 4.3))


def hash_noise(x, y, z, repeat):
    a, b, c = np.floor(x), np.floor(y), np.floor(z)
    u, v, w = x-a, y-b, z-c
    u, v, w = (alpha*alpha*(3-2*alpha) for alpha in (u,v,w))
    out = np.zeros_like(x)
    for j in (0,1):
        for k in (0,1):
            for l in (0,1):
                raw = np.sin((a+j)*127.1 + (b+k)*311.7 + (c+l)*74.7 + repeat)*43758.5453
                value = raw - np.floor(raw)
                out += value * (u if j else 1-u) * (v if k else 1-v) * (w if l else 1-w)
    return out


def sky(frost):
    y, x = np.indices((SIZE, SIZE), dtype=float) / (SIZE-1)*2-1
    one = np.ones_like(x)
    orientations = [(one,-y,-x), (-one,-y,x), (x,one,y), (x,-one,-y), (x,-y,one), (-x,-y,-one)]
    colors = ([.73,.81,.82], [.25,.49,.64], [.77,.82,.82]) if frost else ([.84,.70,.55], [.38,.53,.65], [.82,.68,.56])
    low, high, under = (np.array(c) for c in colors)
    sun = np.array([-.53, .54 if frost else .42, -.73])
    sun /= np.linalg.norm(sun)
    for i, orient in enumerate(orientations):
        d = np.stack(orient, axis=-1)
        d /= np.linalg.norm(d, axis=-1, keepdims=True)
        vx, vy, vz = np.moveaxis(d, -1, 0)
        height = np.clip(vy, 0, 1)
        mix = np.power(height, .48)[..., None]
        result = low * (1-mix) + high * mix
        result = result + ((under-low)*np.clip(-vy,0,1)[..., None])
        projected = np.maximum(vy + .16, .25)
        xcloud, zcloud = vx/projected, vz/projected
        clouds = (
            .61*hash_noise(xcloud*3.8, vy*2.2, zcloud*3.8, 19)
            + .26*hash_noise(xcloud*8.6, vy*4.1, zcloud*8.6, 43)
            + .13*hash_noise(xcloud*16, vy*12, zcloud*16, 75)
        )
        alpha = np.clip((clouds - (.41 if frost else .54)) * 2.3, 0, .73) * np.clip(vy*9,0,1)
        glow = np.maximum(np.sum(d*sun, axis=-1), 0)
        lighting = .84 + .10*clouds + .078*glow
        cloud_color = lighting[..., None] * np.array([.998,.955,.88] if frost else [1.,.91,.79])
        result = result * (1-alpha[..., None]) + cloud_color * alpha[..., None]
        result += (glow**18*.13 + glow**115*.13 + glow**1300*.91)[..., None] * np.array([1.,.86,.63])
        save(("FrostSky" if frost else "BasinSky")+str(i), result)


if __name__ == "__main__":
    surfaces()
    sky(True)
    sky(False)
