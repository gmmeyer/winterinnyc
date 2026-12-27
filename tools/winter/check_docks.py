"""Measures every bike share station and every bike rack in the packed city against the rules they're laid by.

    uv run --with numpy --with shapely python tools/winter/check_docks.py [folder]     (default: $WINTER_CITY, or data/web)

It reads only what the game loads (<folder>/lod0/*.bin), finds the stations in it again and measures them with shapes of their
own, not with make_docks.py's points. Prints how many break each rule and where (SHOW=20 of each), and exits 1 if any does.
REPORT=file writes the stations and racks it found as JSON, for web/tools/docks.mjs.
"""
import json, math, os, sys
from collections import Counter, defaultdict
from concurrent.futures import ProcessPoolExecutor
import numpy as np
import shapely
import make_docks as docks
import street
from street import CAR, COBBLES, DOCK, PARK, PAVEMENT, PAVERS, RACK, ROAD, SHED

SLACK = 0.12           # what the laying's points may be off from these shapes (m)
CITY = next((a for a in sys.argv[1:] if not a.startswith("-")), None) or os.environ.get("WINTER_CITY") or os.path.join(docks.ROOT, "web")
STREET, SIDE, FOR_RACK = docks.IN_STREET, docks.ON_SIDE, docks.FOR_RACK


def shape(p):
    """What a section, a kiosk or a rack takes up."""
    if p[8] == RACK:
        return shapely.Polygon(street.rect(p[0], p[2], p[5], 0.45 if round(p[6]) == 0 else 0.6, 0.05))
    half, behind, ahead = (0.5, docks.BEHIND, 0.42) if round(p[6]) == 1 else (docks.SECTION / 2, docks.BEHIND, docks.AHEAD)
    return shapely.Polygon(street.rect(p[0], p[2], p[5], half, (behind + ahead) / 2, (ahead - behind) / 2))


class Round:
    """What's near a place, as shapes."""

    def __init__(self, scene):
        self.scene = scene
        self.kind_at = shapely.STRtree(shapely.polygons(scene.ground[:, :, [0, 2]]))
        self.wall_tree = scene.wall_tree
        self.curbs = shapely.linestrings(scene.curbs[:, :, [0, 2]]) if len(scene.curbs) else np.zeros(0, object)
        self.curb_tree = shapely.STRtree(self.curbs)
        self.walks = shapely.polygons(scene.walks[:, :, [0, 2]]) if len(scene.walks) else np.zeros(0, object)
        self.stops = shapely.polygons(scene.stops[:, :, [0, 2]]) if len(scene.stops) else np.zeros(0, object)
        self.lanes = shapely.linestrings(scene.lanes[:, :, [0, 2]]) if len(scene.lanes) else np.zeros(0, object)
        self.paths = shapely.linestrings(scene.paths[:, :, [0, 2]]) if len(scene.paths) else np.zeros(0, object)
        found = [(p, street.box_of(p)) for p in scene.props if p[8] not in (RACK, DOCK)]
        self.things = [(int(p[8]), shapely.Polygon(street.rect(p[0], p[2], p[5], *b))) for p, b in found if b is not None]
        self.thing_tree = shapely.STRtree([s for _, s in self.things])

    def nearest(self, shapes, one):
        return float(shapely.distance(shapes, one).min()) if len(shapes) else math.inf

    def ground(self, one):
        """{kind: m2} of ground under a shape."""
        at = self.kind_at.query(one, predicate="intersects")
        area = shapely.area(shapely.intersection(self.kind_at.geometries[at], one))
        out = defaultdict(float)
        for k, a in zip(self.scene.kinds[at], area):
            out[int(k)] += float(a)
        return out

    def indoors(self, one, y):
        """Whether a building's roof covers any of a shape."""
        at = self.scene.roof_tree.query(one, predicate="intersects")
        return bool((self.scene.roofs[at, :, 1].max(1) > y + 1.5).any()) if len(at) else False

    def wall(self, one, y, away):
        """Whether anything solid stands within `away` of a shape, at a person's height over y."""
        at = self.wall_tree.query(one, predicate="dwithin", distance=away)
        w = self.scene.walls[at, :, 1]
        return bool(((w.max(1) > y + 0.25) & (w.min(1) < y + 2.3)).any())

    def snow(self, one, y):
        """How deep the plowed snow lies, at most, over a shape at height y."""
        b = self.scene.bank
        if not len(b):
            return 0.0
        q = b[:, :, [0, 2]]
        x0, z0, x1, z1 = one.bounds
        near = (q.max(1) >= (x0, z0)).all(1) & (q.min(1) <= (x1, z1)).all(1)
        deep = 0.0
        for t in b[near]:
            part = shapely.Polygon(t[:, [0, 2]])
            if not part.is_valid or part.area < 1e-6:
                continue
            cut = part.intersection(one)
            if cut.is_empty:
                continue
            m = np.linalg.lstsq(np.column_stack([t[:, 0], t[:, 2], np.ones(3)]), t[:, 1], rcond=None)[0]
            deep = max(deep, float((shapely.get_coordinates(cut) @ m[:2] + m[2]).max()) - y)
        return deep


def corners_height(scene, p, behind, ahead, half):
    """The farthest the ground under a section is from its own plane."""
    right, front = street.frame(p[5])
    u, v = (g.ravel() for g in np.meshgrid(np.linspace(-half, half, 9), np.linspace(-behind, ahead, 6)))
    _, y = scene.floor(np.array([p[0], p[2]]) + u[:, None] * right + v[:, None] * front)
    return float(np.max(np.abs(y - (p[1] + p[3] * u + p[7] * v)))) if np.isfinite(y).all() else math.inf


def ahead_of(p, half, a, b):
    """The rectangle from a to b m before a thing, `half` m to both sides."""
    right, front = street.frame(p[5])
    here = np.array([p[0], p[2]])
    return shapely.Polygon([here + right * u + front * v for u, v in ((-half, a), (half, a), (half, b), (-half, b))])


def by_a_street(near, p, away, front):
    """Whether there's a street's width of road, and no wall in it, past the curb `away` m before a thing (front: the way into the street)."""
    right, _ = street.frame(p[5])
    here = np.array([p[0], p[2]])
    a, b = away + 0.3, away + docks.STREET_WIDE - SLACK
    strip = shapely.Polygon([here + right * u + front * v for u, v in ((-0.4, a), (0.4, a), (0.4, b), (-0.4, b))])
    return sum(v for k, v in near.ground(strip).items() if k in (ROAD, COBBLES)) > strip.area * 0.98 and not near.wall(strip, p[1], 0.0)


def by_the_curb(near, one, p, mode, long):
    """What's wrong with how a straight thing of `long` m stands to its curb: its front's way, along it, how far."""
    right, front = street.frame(p[5])
    here = np.array([p[0], p[2]])
    bad = []
    back = shapely.LineString([here, here - front * 1.6]) if mode != FOR_RACK else shapely.LineString([here, here + front * 1.2])
    hit = near.curb_tree.query(back, predicate="dwithin", distance=0.1)
    if not len(hit):
        return ["no curb"], math.inf
    away = min(shapely.distance(near.curbs[k], shapely.Point(here)) for k in hit)
    ends = []
    for s in (-1, 1):
        at = here + right * s * (long / 2 - 0.05)
        ends.append(near.nearest(near.curbs, shapely.Point(at)))
    if abs(ends[0] - ends[1]) > max(0.03 * long, 0.12) or max(abs(e - away) for e in ends) > 0.25:
        bad.append("askew")
    out = near.scene.outs[min(hit, key=lambda k: shapely.distance(near.curbs[k], shapely.Point(here)))]
    if out @ front * (1 if mode != SIDE else -1) < 0.9:
        bad.append("wrong way round")
    return bad, away


def check_station(job):
    """The rules a station breaks."""
    index, rows, others = job
    p0 = rows[0]
    middle, reach = np.mean([[r[0], r[2]] for r in rows], 0), 30 + max(np.ptp([r[0] for r in rows]), np.ptp([r[2] for r in rows]))
    scene = street.Scene(street.City(f"{CITY}/lod0", ".bin").round(*middle, reach), *middle, reach)
    near, bad = Round(scene), set()
    kind, _ = scene.floor([[p0[0], p0[2]]])
    mode = STREET if kind[0] in (ROAD, COBBLES) else SIDE
    allowed = (ROAD, COBBLES) if mode == STREET else (PAVEMENT, PAVERS)
    rules = {k: v[mode] for k, v in docks.RULES.items()}
    whole = shapely.union_all([shape(r) for r in rows])
    if sum(round(r[6]) == 1 for r in rows) > 1:
        bad.add("two kiosks")
    for r in rows:
        one, kiosk = shape(r), round(r[6]) == 1
        ground = near.ground(one)
        if sum(a for k, a in ground.items() if k in allowed) < one.area * 0.995:
            bad.add("half on something else")
        if corners_height(scene, r, docks.BEHIND, 0.42 if kiosk else docks.AHEAD, 0.5 if kiosk else docks.SECTION / 2) > 0.05:
            bad.add("off the ground")
        if math.hypot(r[3], r[7]) > docks.STEEP + 0.005:
            bad.add("too steep")
        wrong, away = by_the_curb(near, one, r, mode, 1.0 if kiosk else docks.SECTION)
        bad |= set(wrong)
        want = docks.CURB_STREET if mode == STREET else docks.CURB_SIDE
        if abs(away - want) > 0.2:
            bad.add("not by the curb")
        out = street.frame(r[5])[1] * (1 if mode == STREET else -1)
        if not by_a_street(near, r, -want if mode == STREET else want, out):
            bad.add("no street by it")
        if near.indoors(one, r[1]):
            bad.add("in a building")
        if near.wall(one, r[1], rules["wall"] - SLACK):
            bad.add("wall")
        if mode == STREET and not kiosk and near.wall(ahead_of(r, docks.SECTION / 2, docks.AHEAD, docks.AHEAD + docks.WAY_OUT - SLACK), r[1], 0.0):
            bad.add("no way out for the bikes")
        if near.snow(shapely.buffer(one, 0.05), r[1]) > 0.06:
            bad.add("in the snow")
        yaw = abs(math.remainder(r[5] - p0[5], math.tau))
        off = (r[0] - p0[0]) * math.sin(p0[5]) + (r[2] - p0[2]) * math.cos(p0[5])
        if yaw > 0.02 or abs(off) > 0.05:
            bad.add("not straight")
    # The corner: the curb as straight a little way past both ends.
    right, front = street.frame(p0[5])
    along = [(r[0] - p0[0]) * right[0] + (r[2] - p0[2]) * right[1] for r in rows]
    lo, hi = min(along) - docks.SECTION / 2, max(along) + 0.5
    here = np.array([p0[0], p0[2]]) - front * docks.CURB_STREET if mode == STREET else np.array([p0[0], p0[2]]) - front * docks.CURB_SIDE
    for s in np.r_[np.arange(lo - rules["corner"] + 0.6, hi + rules["corner"] - 0.5, 0.5)]:
        if near.nearest(near.curbs, shapely.Point(here + right * s)) > 0.7:
            bad.add("at a corner")
            break
    if near.nearest(near.walks, whole) < rules["crosswalk"] - SLACK:
        bad.add("crosswalk")
    if mode == STREET and near.nearest(near.stops, whole) < rules["stop"] - SLACK:
        bad.add("stop line")
    if mode == STREET and near.nearest(near.lanes, whole) < rules["lane"] - SLACK:
        bad.add("in the way of cars")
    for k in near.thing_tree.query(whole, predicate="dwithin", distance=10):
        what, thing = near.things[k]
        room = rules["car"] if what == CAR else rules.get(what)
        if what == CAR and mode == SIDE:
            continue
        if room is not None and thing.distance(whole) < room - SLACK:
            bad.add(f"by {what}")
    if others and shapely.distance(whole, shapely.union_all([shape(r) for r in others])) < rules["station"] - SLACK:
        bad.add("another station")
    spots = docks.KEEP + (docks.CARTS if mode == SIDE else [])
    if docks.keep_distance(shapely.get_coordinates(shapely.segmentize(whole.exterior, 0.5) if whole.geom_type == "Polygon" else whole), spots).min() < -SLACK:
        bad.add("where the game puts something")
    if mode == SIDE:
        # The way left to walk, on the bikes' side.
        for r in rows:
            o, half = np.array([r[0], r[2]]), 0.5 if round(r[6]) == 1 else docks.SECTION / 2
            way = shapely.Polygon([o + right * u + front * v for u, v in ((-half, docks.AHEAD + 0.05), (half, docks.AHEAD + 0.05), (half, docks.AHEAD + docks.WALK - SLACK), (-half, docks.AHEAD + docks.WALK - SLACK))])
            ground = near.ground(way)
            if sum(v for k, v in ground.items() if k in (PAVEMENT, PAVERS)) < way.area * 0.99:
                bad.add("no way left to walk")
            if near.wall(way, r[1], 0.0) or any(near.things[k][0] not in (SHED, CAR) for k in near.thing_tree.query(way, predicate="intersects")):
                bad.add("no way left to walk")
    if near.nearest(near.paths, whole) <= (0.9 if mode == SIDE else 0.0):
        bad.add("people walk through it")
    return index, mode, sorted(bad)


def check_racks(job):
    """(rack's place, rules it breaks) of a tile's racks."""
    (i, j), = job
    city = street.City(f"{CITY}/lod0", ".bin")
    own = city.tile(i, j).props
    own = own[own[:, 8] == RACK]
    out = []
    if not len(own):
        return out
    rules = {k: v[FOR_RACK] for k, v in docks.RULES.items()}
    scene = street.Scene(city.round((i + 0.5) * 500, (j + 0.5) * 500, 270), (i + 0.5) * 500, (j + 0.5) * 500, 270)
    near = Round(scene)
    all_racks = [shape(p) for p in scene.props if p[8] == RACK]
    rack_tree = shapely.STRtree(all_racks)
    stands = [shape(p) for p in scene.props if p[8] == DOCK]
    stand_tree = shapely.STRtree(stands) if stands else None
    walk_tree, lane_tree, path_tree = (shapely.STRtree(s) for s in (near.walks, near.lanes, near.paths))
    del lane_tree
    for p in own:
        one, bad, long = shape(p), set(), 0.9 if round(p[6]) == 0 else 1.2
        ground = near.ground(one)
        if sum(a for k, a in ground.items() if k in (PAVEMENT, PAVERS)) < one.area * 0.99:
            bad.add("off the sidewalk")
        q = p.copy()
        q[7] = 0.0
        if corners_height(scene, q, 0.02, 0.02, long / 2) > 0.03:
            bad.add("off the ground")
        gap = near.nearest(near.curbs[near.curb_tree.query(one, predicate="dwithin", distance=3.0)], shapely.Point(p[0], p[2]))
        if gap < 1.6:
            wrong, away = by_the_curb(near, one, p, FOR_RACK, long)
            bad |= set(wrong)
            if math.isfinite(away) and not by_a_street(near, p, away, street.frame(p[5])[1]):
                bad.add("no street by it")
            if not 0.3 < away < 0.8:
                bad.add("not by the curb")
        if near.indoors(one, p[1]):
            bad.add("in a building")
        if near.wall(one, p[1], rules["wall"] - SLACK):
            bad.add("wall")
        for k in near.thing_tree.query(one, predicate="dwithin", distance=3):
            what, thing = near.things[k]
            if thing.distance(one) < (0.05 if what == CAR else rules.get(what, 0.0) - SLACK):
                bad.add(f"by {what}")
        if len(rack_tree.query(one, predicate="dwithin", distance=rules["rack"] - SLACK)) > 1:
            bad.add("another rack")
        if stand_tree is not None and len(stand_tree.query(one, predicate="dwithin", distance=rules["station"] - SLACK)):
            bad.add("in the docks")
        if len(near.walks) and len(walk_tree.query(one, predicate="dwithin", distance=rules["crosswalk"] - SLACK)):
            bad.add("crosswalk")
        if len(near.paths) and len(path_tree.query(one, predicate="dwithin", distance=0.5)):
            bad.add("people walk through it")
        if near.snow(one, p[1]) > 0.30:
            bad.add("buried")
        if docks.keep_distance(np.array([[p[0], p[2]]]), docks.KEEP + docks.CARTS)[0] < -SLACK:
            bad.add("where the game puts something")
        out.append((p.tolist(), sorted(bad)))
    return out


def props_of(name):
    return street.City(f"{CITY}/lod0", ".bin").tile(*name).props


def main():
    names = street.City(f"{CITY}/lod0", ".bin").names()
    with ProcessPoolExecutor(min(os.cpu_count() - 4, 24)) as pool:
        props = list(pool.map(props_of, names, chunksize=4))
        all_ = np.concatenate([p[p[:, 8] == DOCK] for p in props])
        groups = docks.lines(all_)
        alone = sum(all(round(all_[k, 6]) == 1 for k in g) for g in groups)
        shapes = [shapely.union_all([shape(all_[k]) for k in g]) for g in groups]
        tree = shapely.STRtree(shapes)
        jobs = [(n, all_[g], [all_[k] for m in tree.query(shapes[n], predicate="dwithin", distance=3.0) if m != n for k in groups[m]]) for n, g in enumerate(groups)]
        rows = list(pool.map(check_station, jobs, chunksize=4))
        racks = [r for found in pool.map(check_racks, [(n,) for n in names], chunksize=1) for r in found]
    kiosks = int((np.round(all_[:, 6]) == 1).sum())
    print(f"{len(groups)} rows of docks, {int((np.round(all_[:, 6]) == 0).sum()) * 4} docks, {kiosks} kiosks ({alone} with no docks); "
          f"{sum(m == STREET for _, m, _ in rows)} rows in the street, {sum(m == SIDE for _, m, _ in rows)} on sidewalks; {len(racks)} racks")
    show, wrong = int(os.environ.get("SHOW", 6)), 0
    for title, found in (("rows", [(jobs[n][1][0], bad) for n, _, bad in rows]), ("racks", racks)):
        count, where = Counter(), defaultdict(list)
        for p, bad in found:
            for b in bad:
                count[b] += 1
                where[b].append((round(p[0], 1), round(p[2], 1)))
        off = sum(bool(bad) for _, bad in found)
        wrong += off
        print(f"{title}: {off} of {len(found)} break a rule")
        for b, n in count.most_common():
            print(f"  {n:5d} {b}: " + " ".join(f"{x},{z}" for x, z in where[b][:show]))
    if alone:
        print(f"{alone} kiosks stand alone")
    if os.environ.get("REPORT"):
        json.dump(dict(rows=[dict(x=round(float(jobs[n][1][:, 0].mean()), 2), y=round(float(jobs[n][1][:, 1].mean()), 2), z=round(float(jobs[n][1][:, 2].mean()), 2),
                                  yaw=round(float(jobs[n][1][0, 5]), 4), sections=int((np.round(jobs[n][1][:, 6]) == 0).sum()), mode=("street", "sidewalk")[m], bad=bad)
                             for n, m, bad in rows],
                       racks=[dict(x=round(p[0], 2), y=round(p[1], 2), z=round(p[2], 2), yaw=round(p[5], 4), variant=int(round(p[6])), bad=bad) for p, bad in racks]),
                  open(os.environ["REPORT"], "w"))
    sys.exit(1 if wrong or alone else 0)


if __name__ == "__main__":
    main()
