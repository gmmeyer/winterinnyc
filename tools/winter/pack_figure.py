"""Packs a person's skeleton and the moves the game uses for the web engine (web/blood/figure.blood).

    uv run --with numpy python tools/winter/pack_figure.py

From assets/characters/mannequin/mannequin.glb (Quaternius, CC0), writes
  web/public/people/figure.bin
    u32 bones, u32 clips
    per bone: i32 parent, f32x3 rest place and f32x4 rest turn (in the parent), f32x4 turn and f32x3 place of the
              inverse rest (model space to bone; a rest pose has no scale)
    per clip: u32 frames, f32 meters per second its feet walk at (0: stands), f32x2 unused
    per clip and frame (30 a second; a loop's last frame equals its first): f32x3 the hips' place, then i16x4 per bone
              its turn in the parent
  web/public/people/mannequin.bin: the bare mannequin, as engine.Mesh words (mesh.blood) after u32 vertices, u32
              indices: the shape that clothes are fitted on.
Bone numbers are the glb's joints, named in figure.blood.
"""
import json, os, struct
import numpy as np

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..")
OUT = os.path.join(ROOT, "web/public/people")
CLIPS = ["Idle_Loop", "Walk_Loop", "Walk_Formal_Loop", "Jog_Fwd_Loop", "Sprint_Loop", "Idle_Talking_Loop", "Sitting_Idle_Loop",
         "Jump_Start", "Jump_Loop", "Jump_Land", "Interact", "Push_Loop", "Sitting_Talking_Loop"]

raw = open(os.path.join(ROOT, "assets/characters/mannequin/mannequin.glb"), "rb").read()
size = struct.unpack_from("<I", raw, 12)[0]
G, BIN = json.loads(raw[20:20 + size]), raw[28 + size:]
KIND = {5126: "<f4", 5125: "<u4", 5123: "<u2", 5121: "u1"}


def read(i):
    a = G["accessors"][i]
    view = G["bufferViews"][a["bufferView"]]
    width = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT4": 16}[a["type"]]
    at = view.get("byteOffset", 0) + a.get("byteOffset", 0)
    kind = np.dtype(KIND[a["componentType"]])
    assert view.get("byteStride", kind.itemsize * width) == kind.itemsize * width
    out = np.frombuffer(BIN, kind, a["count"] * width, at).reshape(-1, width)
    return out / np.iinfo(kind).max if a.get("normalized") else out


def mul(a, b):
    ax, ay, az, aw = np.moveaxis(a, -1, 0)
    bx, by, bz, bw = np.moveaxis(b, -1, 0)
    return np.stack([aw * bx + ax * bw + ay * bz - az * by, aw * by - ax * bz + ay * bw + az * bx,
                     aw * bz + ax * by - ay * bx + az * bw, aw * bw - ax * bx - ay * by - az * bz], -1)


def turn(q, v):
    return v + 2 * np.cross(q[..., :3], np.cross(q[..., :3], v) + q[..., 3:] * v)


JOINTS = G["skins"][0]["joints"]
NODES = G["nodes"]
parent_node = {c: i for i, n in enumerate(NODES) for c in n.get("children", [])}
PARENT = [JOINTS.index(parent_node[j]) if parent_node.get(j) in JOINTS else -1 for j in JOINTS]
REST_T = np.array([NODES[j].get("translation", [0, 0, 0]) for j in JOINTS], float)
REST_R = np.array([NODES[j].get("rotation", [0, 0, 0, 1]) for j in JOINTS], float)


def forward(places, turns):
    """Local (frames, bones, ...) to model space."""
    p, q = np.empty_like(places), np.empty_like(turns)
    for b, up in enumerate(PARENT):
        if up < 0:
            p[:, b], q[:, b] = places[:, b], turns[:, b]
        else:
            p[:, b] = p[:, up] + turn(q[:, up], places[:, b])
            q[:, b] = mul(q[:, up], turns[:, b])
    return p, q


def clip(name):
    a = next(a for a in G["animations"] if a["name"] == name)
    end = max(read(s["input"])[-1, 0] for s in a["samplers"])
    frames = round(end * 30) + 1
    times = np.arange(frames) / 30
    p = np.repeat(REST_T[None], frames, 0)
    q = np.repeat(REST_R[None], frames, 0)
    for c in a["channels"]:
        if c["target"]["node"] not in JOINTS or c["target"]["path"] == "scale":
            continue
        b, s = JOINTS.index(c["target"]["node"]), a["samplers"][c["sampler"]]
        keys, values = read(s["input"])[:, 0], read(s["output"]).astype(float)
        if c["target"]["path"] == "rotation":
            for k in range(1, len(values)):
                if values[k] @ values[k - 1] < 0:
                    values[k] *= -1
        out = np.stack([np.interp(times, keys, values[:, k]) for k in range(values.shape[1])], 1)
        if c["target"]["path"] == "rotation":
            q[:, b] = out / np.linalg.norm(out, axis=1, keepdims=True)
        else:
            p[:, b] = out
    return p, q


def pace(p, q):
    """How fast the ground would pass under the feet: a planted toe's backward speed."""
    toes = forward(p, q)[0][:, [48, 52]]
    v = np.gradient(toes[..., 2], 1 / 30, axis=0)
    return float(-np.median(v[toes[..., 1] < toes[..., 1].min() + 0.02]))


os.makedirs(OUT, exist_ok=True)
rest_p, rest_q = (x[0] for x in forward(REST_T[None], REST_R[None]))
inverse = read(G["skins"][0]["inverseBindMatrices"]).reshape(-1, 4, 4).transpose(0, 2, 1)
back_q = rest_q * [-1, -1, -1, 1]
back_p = -turn(back_q, rest_p)
probe = np.random.default_rng(1).normal(size=(53, 3))
gap = np.abs(turn(back_q, probe) + back_p - (np.einsum("bij,bj->bi", inverse[:, :3, :3], probe) + inverse[:, :3, 3])).max()
assert gap < 1e-3, f"the skin is not bound at rest: {gap}"
head, body = [struct.pack("<II", len(JOINTS), len(CLIPS))], []
for b in range(len(JOINTS)):
    head.append(struct.pack("<i", PARENT[b]) + np.concatenate([REST_T[b], REST_R[b], back_q[b], back_p[b]]).astype("<f4").tobytes())
for name in CLIPS:
    p, q = clip(name)
    speed = pace(p, q) if any(w in name for w in ("Walk", "Jog", "Sprint")) else 0
    print(f"{name}: {len(p)} frames, {speed:.2f} m/s")
    head.append(struct.pack("<Ifff", len(p), speed, 0, 0))
    turns = np.round(q * 32767).astype("<i2")
    for k in range(len(p)):
        body.append(p[k, 1].astype("<f4").tobytes() + turns[k].tobytes())
with open(os.path.join(OUT, "figure.bin"), "wb") as f:
    f.write(b"".join(head + body))

words, index, base = [], [], 0
for part, prim in enumerate(G["meshes"][0]["primitives"]):
    at = prim["attributes"]
    pos, nor, uv, joints, weights = (read(at[k]) for k in ("POSITION", "NORMAL", "TEXCOORD_0", "JOINTS_0", "WEIGHTS_0"))
    n = len(pos)
    v = np.zeros(n, dtype=[("p", "<f4", 3), ("n", "i1", 4), ("uv", "<f4", 2), ("c", "u1", 4), ("d", "<f4", 4), ("j", "u1", 4), ("w", "u1", 4)])
    v["p"], v["uv"], v["c"], v["j"] = pos, uv, 255, joints
    v["n"][:, :3] = np.round(nor * 127)
    v["d"][:, 0] = part
    w = np.round(weights / weights.sum(1, keepdims=True) * 255).astype(int)
    w[np.arange(n), w.argmax(1)] += 255 - w.sum(1)
    v["w"] = w
    words.append(v.tobytes())
    index.append(read(prim["indices"]).ravel().astype("<u4") + base)
    base += n
index = np.concatenate(index)
with open(os.path.join(OUT, "mannequin.bin"), "wb") as f:
    f.write(struct.pack("<II", base, len(index)) + b"".join(words) + index.tobytes())
print({n: os.path.getsize(os.path.join(OUT, n)) for n in ("figure.bin", "mannequin.bin")})
