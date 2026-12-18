# Map art

`ArenaArt.swift` generates the surface, foliage, buildings and scenery from the layout already used by the match. The mobile renderer batches static geometry into spatial tiles, keeps small foliage around the viewed actor, and reuses materials across each map. Contact geometry for gameplay remains in `Arena.swift`.

The original tile textures and six faces of each sky are checked into the asset catalog. Regenerate them with `python3 build_textures.py` from a Python environment with NumPy and Pillow. Building the app uses the checked-in images and needs neither package.
