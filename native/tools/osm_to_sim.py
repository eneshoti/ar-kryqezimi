#!/usr/bin/env python3
"""Converts an OpenStreetMap export (map.osm) into the simulator map Resources/Map/ulqin.json.

Usage:
    python3 osm_to_sim.py path/to/map.osm            # real map (Ulcinj export from openstreetmap.org)
    python3 osm_to_sim.py --demo                     # Ulcinj-inspired test map, no data needed

Coordinates in the output are metres: +x east, +z south, origin at the centre of the export.
"""
import json
import math
import os
import random
import sys
import xml.etree.ElementTree as ET

OUT = os.path.join(os.path.dirname(__file__), '..', 'Resources', 'Map', 'ulqin.json')

ROAD_WIDTH = {'motorway': 11, 'trunk': 10, 'primary': 9, 'secondary': 8, 'tertiary': 7, 'unclassified': 6,
              'residential': 6, 'living_street': 5, 'service': 4.2, 'road': 6}
ROAD_TYPES = set(ROAD_WIDTH)


def write(data):
    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    with open(OUT, 'w', encoding='utf-8') as f:
        json.dump(data, f, ensure_ascii=False, separators=(',', ':'))
    print('wrote', os.path.abspath(OUT), 'roads', len(data['roads']), 'buildings', len(data['buildings']),
          'stops', len(data['stops']), 'signals', len(data['signals']), 'crossings', len(data['crossings']),
          'sea rings', len(data['sea']))


def r1(v):
    return round(v, 1)


def convert(path):
    root = ET.parse(path).getroot()
    bounds = root.find('bounds')
    nodes, tags_of = {}, {}
    for n in root.iter('node'):
        nodes[n.get('id')] = (float(n.get('lat')), float(n.get('lon')))
        t = {tag.get('k'): tag.get('v') for tag in n.iter('tag')}
        if t:
            tags_of[n.get('id')] = t
    if bounds is not None:
        lat0 = (float(bounds.get('minlat')) + float(bounds.get('maxlat'))) / 2
        lon0 = (float(bounds.get('minlon')) + float(bounds.get('maxlon'))) / 2
        box = (float(bounds.get('minlat')), float(bounds.get('minlon')), float(bounds.get('maxlat')), float(bounds.get('maxlon')))
    else:
        lats = [p[0] for p in nodes.values()]; lons = [p[1] for p in nodes.values()]
        lat0, lon0 = sum(lats) / len(lats), sum(lons) / len(lons)
        box = (min(lats), min(lons), max(lats), max(lons))
    kx = math.cos(math.radians(lat0)) * 111320.0
    kz = 110540.0

    def xz(nid):
        lat, lon = nodes[nid]
        return [r1((lon - lon0) * kx), r1(-(lat - lat0) * kz)]

    minx, maxz = (box[1] - lon0) * kx, -(box[0] - lat0) * kz
    maxx, minz = (box[3] - lon0) * kx, -(box[2] - lat0) * kz

    roads, buildings, beaches, coast = [], [], [], []
    for w in root.iter('way'):
        t = {tag.get('k'): tag.get('v') for tag in w.iter('tag')}
        refs = [nd.get('ref') for nd in w.iter('nd') if nd.get('ref') in nodes]
        if len(refs) < 2:
            continue
        pts = [xz(r) for r in refs]
        hw = t.get('highway')
        if hw in ROAD_TYPES or (hw and hw.endswith('_link')):
            kind = hw.replace('_link', '')
            width = ROAD_WIDTH.get(kind, 6)
            try:
                width = float(t['width'].split()[0]) if 'width' in t else width
            except ValueError:
                pass
            try:
                maxspeed = int(t['maxspeed'].split()[0]) if 'maxspeed' in t else None
            except ValueError:
                maxspeed = None
            roads.append({'name': t.get('name'), 'type': kind, 'width': width,
                          'oneway': t.get('oneway') in ('yes', '1', 'true') or t.get('junction') == 'roundabout',
                          'maxspeed': maxspeed, 'pts': pts})
        elif 'building' in t and refs[0] == refs[-1] and len(refs) >= 4:
            h = None
            try:
                if 'height' in t:
                    h = float(t['height'].split()[0])
                elif 'building:levels' in t:
                    h = float(t['building:levels']) * 3.0 + 1.0
            except ValueError:
                h = None
            buildings.append({'h': r1(h if h else random.choice([6.0, 7.5, 9.0, 10.5])), 'pts': pts[:-1]})
        elif t.get('natural') == 'beach' and refs[0] == refs[-1]:
            beaches.append(pts[:-1])
        elif t.get('natural') == 'coastline':
            coast.append(pts)

    stops, giveways, signals, crossings = [], [], [], []
    for nid, t in tags_of.items():
        hw = t.get('highway')
        if hw == 'stop':
            stops.append(xz(nid))
        elif hw == 'give_way':
            giveways.append(xz(nid))
        elif hw == 'traffic_signals':
            signals.append(xz(nid))
        elif hw == 'crossing' or t.get('crossing') in ('zebra', 'marked', 'uncontrolled'):
            crossings.append(xz(nid))

    sea = coast_to_sea(coast, (minx, minz, maxx, maxz))

    # Spawn on the longest main road, near its middle, heading along it.
    mains = [r for r in roads if r['type'] in ('primary', 'secondary', 'tertiary')] or roads
    best = max(mains, key=lambda r: length(r['pts']))
    i = len(best['pts']) // 2
    a, b = best['pts'][max(i - 1, 0)], best['pts'][min(i, len(best['pts']) - 1)]
    dx, dz = b[0] - a[0], b[1] - a[1]
    heading = math.atan2(dx, -dz)
    side = (-dz, dx)
    norm = math.hypot(*side) or 1
    spawn = [r1(a[0] + side[0] / norm * best['width'] / 4), r1(a[1] + side[1] / norm * best['width'] / 4), round(heading, 3)]

    write({'name': os.environ.get('MAP_NAME', 'Ulqin (OpenStreetMap)'), 'roads': roads, 'buildings': buildings, 'stops': stops,
           'giveways': giveways, 'signals': signals, 'crossings': crossings, 'sea': sea, 'beach': beaches,
           'spawn': spawn})


def length(pts):
    return sum(math.hypot(pts[i + 1][0] - pts[i][0], pts[i + 1][1] - pts[i][1]) for i in range(len(pts) - 1))


def coast_to_sea(ways, box):
    """Joins coastline ways into chains and closes them along the export border on the sea side
    (OSM convention: land on the left, sea on the right of the way direction)."""
    if not ways:
        return []
    chains = [list(w) for w in ways]
    merged = True
    while merged:
        merged = False
        for i in range(len(chains)):
            for j in range(len(chains)):
                if i != j and chains[i][-1] == chains[j][0]:
                    chains[i] = chains[i] + chains[j][1:]
                    chains.pop(j)
                    merged = True
                    break
            if merged:
                break
    minx, minz, maxx, maxz = box
    corners = [(minx, minz), (maxx, minz), (maxx, maxz), (minx, maxz)]   # clockwise on screen (x right, z down)
    rings = []
    for chain in chains:
        if chain[0] == chain[-1]:
            continue   # islands: skip in this simple version
        for direction in (1, -1):
            ring = chain + border_walk(chain[-1], chain[0], corners, direction)
            if right_side_inside(chain, ring):
                rings.append([[r1(x), r1(z)] for x, z in ring])
                break
    return rings


def border_pos(p, corners):
    """Position of a point along the border (0..4), corner index + fraction."""
    best, pos = None, 0
    for k in range(4):
        a, b = corners[k], corners[(k + 1) % 4]
        ax, az, bx, bz = a[0], a[1], b[0], b[1]
        lx, lz = bx - ax, bz - az
        l2 = lx * lx + lz * lz
        t = max(0, min(1, ((p[0] - ax) * lx + (p[1] - az) * lz) / l2))
        d = math.hypot(ax + lx * t - p[0], az + lz * t - p[1])
        if best is None or d < best:
            best, pos = d, k + t
    return pos


def border_walk(start, end, corners, direction):
    s, e = border_pos(start, corners), border_pos(end, corners)
    out = []
    pos = s
    for _ in range(5):
        if direction == 1:
            nxt = math.floor(pos) + 1
            if (e > pos and e <= nxt) or (e < pos and False):
                break
            dist = (e - pos) % 4
            if dist <= (nxt - pos) % 4 + 1e-9:
                break
            out.append(corners[nxt % 4]); pos = nxt % 4
        else:
            prev = math.ceil(pos) - 1 if pos != math.floor(pos) else pos - 1
            dist = (pos - e) % 4
            if dist <= (pos - prev) % 4 + 1e-9:
                break
            out.append(corners[int(prev) % 4]); pos = prev % 4
    return [list(c) for c in out]


def right_side_inside(chain, ring):
    (x0, z0), (x1, z1) = chain[0], chain[1]
    mx, mz = (x0 + x1) / 2, (z0 + z1) / 2
    dx, dz = x1 - x0, z1 - z0
    n = math.hypot(dx, dz) or 1
    # Right of the direction in this frame (z down = south) is (-dz, dx).
    px, pz = mx + (-dz) / n * 2, mz + dx / n * 2
    inside = False
    for i in range(len(ring)):
        ax, az = ring[i]; bx, bz = ring[(i + 1) % len(ring)]
        if (az > pz) != (bz > pz) and px < (bx - ax) * (pz - az) / (bz - az + 1e-12) + ax:
            inside = not inside
    return inside


def demo():
    """Designed coastal town inspired by Ulcinj (not the real street plan). Built to teach:
    seafront boulevard, a roundabout with give-way entries, a junction with traffic lights,
    a school zone at 30 km/h, STOP at side streets, zebra crossings, a winding hill road to a walled old town."""
    random.seed(11)
    roads, buildings, trees, speed_signs = [], [], [], []

    def road(name, kind, pts, oneway=False, speed=None):
        roads.append({'name': name, 'type': kind, 'width': ROAD_WIDTH[kind], 'oneway': oneway, 'maxspeed': speed,
                      'pts': [[r1(x), r1(z)] for x, z in pts]})

    def arc(cx, cz, r, a0, a1, n):
        return [(cx + r * math.cos(a0 + (a1 - a0) * i / n), cz - r * math.sin(a0 + (a1 - a0) * i / n)) for i in range(n + 1)]

    # Roundabout (counter-clockwise seen from above, as in right-hand traffic), radius 22 m.
    R = 22
    road('Rrethrrotullimi i Qendrës', 'secondary', arc(0, 0, R, 0, 2 * math.pi, 36), oneway=True, speed=30)
    # Four arms.
    # Arms are drawn TOWARD the roundabout, so their direction is the entry direction (give-way signs face it).
    road('Rruga e Detit', 'secondary', [(0, 100), (0, 60), (0, R)], speed=40)
    road('Rruga e Kalasë', 'secondary', [(-230, -480), (-150, -420), (-110, -330), (-30, -260), (0, -160), (0, -R)], speed=40)
    road('Rruga Shkollës', 'tertiary', [(520, -40), (420, 0), (250, 0), (200, 0)], speed=40)
    road('Rruga Shkollës · zonë shkolle', 'tertiary', [(200, 0), (40, 0)], speed=30)
    road('Rruga Shkollës', 'tertiary', [(40, 0), (R, 0)], speed=40)
    road('Rruga e Ullinjve', 'tertiary', [(-520, 100), (-450, 60), (-330, 10), (-160, 0), (-R, 0)], speed=50)
    # Seafront boulevard.
    road('Bulevardi i Plazhit', 'primary', [(-620, 100), (-300, 100), (0, 100), (300, 100), (620, 100)], speed=50)
    # Cross street with traffic lights at (250, 0); meets the boulevard with a STOP.
    road('Rruga e Tregut', 'residential', [(250, -260), (250, -120), (250, 0), (250, 100)], speed=40)
    road('Rruga e Lisave', 'residential', [(-250, -200), (-250, 5)], speed=30)
    road('Rruga e Parkut', 'residential', [(520, -40), (560, -200), (420, -260), (250, -260)], speed=40)
    road('Rruga e Kodrës', 'residential', [(-520, 100), (-600, -60), (-560, -260), (-400, -360), (-230, -480)], speed=40)

    # Speed signs (x, z, km/h, heading of readers: 0 north, +pi/2 east).
    speed_signs += [[60, 5.5, 30, math.pi / 2], [200, -5.5, 30, -math.pi / 2],   # school zone both ways
                    [-560, 106, 50, math.pi / 2], [5.5, -40, 40, 0], [-6, -180, 40, math.pi]]

    # Buildings along the streets.
    def line_of_houses(a, b, side, kind='town'):
        ax, az = a; bx, bz = b
        seg = math.hypot(bx - ax, bz - az)
        dx, dz = (bx - ax) / seg, (bz - az) / seg
        nx, nz = -dz * side, dx * side
        s = 10
        while s < seg - 10:
            off = 9 + random.random() * 3
            cx, cz = ax + dx * s + nx * off, az + dz * s + nz * off
            w = 9 + random.random() * 7 if kind == 'town' else 18 + random.random() * 10
            d = 8 + random.random() * 5 if kind == 'town' else 12 + random.random() * 4
            h = random.choice([6.0, 7.5, 9.0, 10.5]) if kind == 'town' else random.choice([15.0, 18.0, 21.0])
            ring = [(cx + dx * u + nx * v, cz + dz * u + nz * v) for u, v in [(-w / 2, 0), (w / 2, 0), (w / 2, d), (-w / 2, d)]]
            buildings.append({'h': h, 'pts': [[r1(x), r1(z)] for x, z in ring]})
            s += w + 4 + random.random() * 6

    for r in roads:
        pts = r['pts']
        if r['oneway']:
            continue
        for i in range(len(pts) - 1):
            a, b = pts[i], pts[i + 1]
            if math.hypot(b[0] - a[0], b[1] - a[1]) < 40:
                continue
            if r['type'] == 'primary':
                line_of_houses(a, b, -1, 'hotel')        # hotels on the land side only
            else:
                line_of_houses(a, b, 1)
                line_of_houses(a, b, -1)
    # A school building by the school zone.
    buildings.append({'h': 9.0, 'pts': [[70, -14], [170, -14], [170, -44], [70, -44]]})

    # Old town on the hill: walls and tight houses.
    cx, cz, wr = -260, -560, 70
    wall = [[r1(cx + wr * math.cos(a)), r1(cz + wr * 0.8 * math.sin(a))] for a in [i * math.pi / 10 for i in range(21)]]
    for k in range(45):
        a = random.random() * 2 * math.pi; rr = random.random() * (wr - 15)
        x, z = cx + rr * math.cos(a), cz + rr * 0.8 * math.sin(a)
        s2 = 4 + random.random() * 4
        buildings.append({'h': random.choice([6.0, 7.5, 9.0]), 'pts': [[r1(x), r1(z)], [r1(x + s2), r1(z)], [r1(x + s2), r1(z + s2)], [r1(x), r1(z + s2)]]})

    # Trees: palms on the promenade, pines on the hill, round trees in town.
    for x in range(-600, 620, 22):
        trees.append([x, 118, 0])
    for r in roads:
        if r['name'] in ('Rruga e Kalasë', 'Rruga e Kodrës'):
            pts = r['pts']
            for i in range(len(pts) - 1):
                (ax, az), (bx, bz) = pts[i], pts[i + 1]
                seg = math.hypot(bx - ax, bz - az)
                n = int(seg // 25)
                for k in range(n):
                    t2 = (k + 0.5) / max(n, 1)
                    px, pz = ax + (bx - ax) * t2, az + (bz - az) * t2
                    nx, nz = -(bz - az) / seg, (bx - ax) / seg
                    side = 1 if k % 2 else -1
                    trees.append([r1(px + nx * side * 10), r1(pz + nz * side * 10), 1])
    for k in range(12):   # park in the roundabout
        a = k * math.pi / 6
        trees.append([r1(9 * math.cos(a)), r1(9 * math.sin(a)), 2])

    entries = [(0, 30), (0, -30), (30, 0), (-30, 0)]
    write({'name': 'Qyteti bregdetar · frymëzuar nga Ulqini', 'roads': roads, 'buildings': buildings,
           'stops': [[250, 90], [-250, -5]],
           'giveways': [[x, z] for x, z in entries],
           'signals': [[244, -8], [256, 8], [242, 7], [258, -7]],
           'crossings': [[100, 0], [-150, 100], [150, 100], [0, 60], [250, -60]],
           'sea': [[[-900, 150], [900, 150], [900, 900], [-900, 900]]],
           'beach': [[[-900, 124], [900, 124], [900, 150], [-900, 150]]],
           'trees': trees, 'speedSigns': [[r1(a), r1(b), c, round(d, 3)] for a, b, c, d in speed_signs],
           'walls': [wall],
           'spawn': [-450, 102.3, round(math.pi / 2, 3)]})


if __name__ == '__main__':
    if len(sys.argv) > 1 and sys.argv[1] != '--demo':
        convert(sys.argv[1])
    else:
        demo()
