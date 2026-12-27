"""Packs scanned CC0 materials (polyhaven.com) into two texture arrays.
Run: uv run --with numpy --with pillow python tools/winter/make_materials.py
assets/winter/materials/detail.png: rgb = color / its mean * 0.5 (so shaders
tint it with the city's palettes), a = height; surface.png: normal xy (OpenGL),
roughness, ambient occlusion. 4 x 3 layers, 1024 px each, in LAYERS' order
(shaders/materials.gdshaderinc has the same order and sizes)."""
import concurrent.futures as cf, io, json, os, urllib.request
import numpy as np
from PIL import Image
LAYERS = ["red_brick", "brick_wall_001", "factory_brick", "painted_brick", "concrete_wall_008", "concrete_wall_006",
          "asphalt_02", "asphalt_04", "snow_02", "snow_03", "asphalt_snow", "cobblestone_square"]
ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."); N = 1024
def get(url): return urllib.request.urlopen(urllib.request.Request(url, headers={"User-Agent": "asset-fetch"}), timeout=60).read()
def layer(name):
    files = json.loads(get(f"https://api.polyhaven.com/files/{name}"))
    def img(*kinds):
        for k in kinds:
            if k in files:
                r = files[k]["2k"]; f = r.get("jpg") or r.get("png")
                im = Image.open(io.BytesIO(get(f["url"])))
                a = np.asarray(im).astype(np.float32); a = a / (65535 if a.max() > 255 else 255)
                if a.ndim == 2: a = a[..., None]
                return a.reshape(N, 2, N, 2, -1).mean((1, 3))
        return None
    c = img("Diffuse", "diffuse", "col_1", "Color") ** 2.2; c = c[..., :3]
    mean = c.mean((0, 1), keepdims=True)
    # Less of the scan's own hue swings than its light and dark.
    d = np.clip(c / np.maximum(mean, 1e-3) * 0.5, 0, 1)
    h = img("Displacement"); h = h[..., :1] if h is not None else np.full((N, N, 1), 0.5)
    lo, hi = np.percentile(h, [1, 99]); h = np.clip((h - lo) / max(hi - lo, 1e-4), 0, 1)
    n = img("nor_gl")[..., :2]; r = img("Rough", "rough"); r = r[..., :1] if r is not None else np.full((N, N, 1), 0.8)
    a = img("AO"); a = a[..., :1] if a is not None else np.ones((N, N, 1))
    print(name, "mean", mean.ravel().round(3), "rough", r.mean().round(2), flush=True)
    return np.concatenate([d, h], 2), np.concatenate([n, r, a], 2)
with cf.ThreadPoolExecutor(6) as pool: parts = list(pool.map(layer, LAYERS))
for k, file in enumerate(["detail", "surface"]):
    sheet = np.zeros((3 * N, 4 * N, 4), np.uint8)
    for i, p in enumerate(parts): sheet[(i // 4) * N:(i // 4 + 1) * N, (i % 4) * N:(i % 4 + 1) * N] = np.round(p[k] * 255)
    path = f"{ROOT}/assets/winter/materials/{file}.png"; Image.fromarray(sheet).save(path)
    open(path + ".import", "w").write(f'''[remap]

importer="2d_array_texture"
type="CompressedTexture2DArray"

[deps]

source_file="res://assets/winter/materials/{file}.png"

[params]

compress/mode=3
compress/high_quality=false
compress/lossy_quality=0.7
compress/hdr_compression=1
compress/channel_pack=0
mipmaps/generate=true
mipmaps/limit=-1
slices/horizontal=4
slices/vertical=3
''')
