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
    """Ulcinj-inspired layout (NOT the real street plan): seafront boulevard above a long beach,
    streets climbing the hill, a walled old town on the western headland, signs and crossings."""
    random.seed(7)
    roads, buildings = [], []
    def road(name, kind, pts, oneway=False, speed=None):
        roads.append({'name': name, 'type': kind, 'width': ROAD_WIDTH[kind], 'oneway': oneway, 'maxspeed': speed, 'pts': pts})
    road('Bulevardi Gjergj Kastrioti', 'primary', [[-420, 40], [-200, 30], [0, 25], [220, 35], [450, 60]], speed=50)
    road('Rruga 26 Nëntori', 'secondary', [[-200, 30], [-210, -120], [-230, -260]], speed=40)
    road('Rruga Hafiz Ali Ulqinaku', 'tertiary', [[0, 25], [10, -110], [30, -250]], speed=40)
    road('Rruga e Plazhit', 'residential', [[220, 35], [230, -90], [250, -220]], speed=30)
    road('Rruga e Kalasë', 'residential', [[-420, 40], [-440, -40], [-380, -120], [-210, -120]], speed=30)
    road('Rruga Skënderbeu', 'residential', [[-210, -120], [10, -110], [230, -90]], speed=40)
    road('Rruga e Pishave', 'residential', [[-230, -260], [30, -250], [250, -220]], speed=40)
    # Buildings along the streets (white walls, terracotta roofs are applied in the app).
    for r in roads:
        pts = r['pts']
        for i in range(len(pts) - 1):
            ax, az = pts[i]; bx, bz = pts[i + 1]
            seg = math.hypot(bx - ax, bz - az); dx, dz = (bx - ax) / seg, (bz - az) / seg
            nx, nz = -dz, dx
            s = 12
            while s < seg - 12:
                for side in (-1, 1):
                    if r['type'] == 'primary' and side == 1:
                        continue   # seaward side of the boulevard stays open to the beach
                    off = r['width'] / 2 + 6 + random.random() * 3
                    cx, cz = ax + dx * s + nx * side * off, az + dz * s + nz * side * off
                    w, d = 8 + random.random() * 6, 7 + random.random() * 5
                    corners = [(-w / 2, 0), (w / 2, 0), (w / 2, d), (-w / 2, d)]
                    ring = [[r1(cx + dx * u + nx * side * v), r1(cz + dz * u + nz * side * v)] for u, v in corners]
                    buildings.append({'h': random.choice([6.0, 7.5, 9.0, 12.0]), 'pts': ring})
                s += 16 + random.random() * 8
    # Old town (Kalaja): dense small houses on the headland.
    for k in range(40):
        cx, cz = -470 + random.random() * 70, -10 - random.random() * 90
        w = 5 + random.random() * 4
        buildings.append({'h': random.choice([6.0, 7.5, 9.0]), 'pts': [[r1(cx), r1(cz)], [r1(cx + w), r1(cz)], [r1(cx + w), r1(cz + w)], [r1(cx), r1(cz + w)]]})
    write({'name': 'Ulqin (hartë provë, jo rrugët e vërteta)', 'roads': roads, 'buildings': buildings,
           'stops': [[-205, -112], [5, -100], [225, -80]], 'giveways': [[-215, 20]],
           'signals': [[0, 25]], 'crossings': [[-100, 28], [120, 30], [10, -170]],
           'sea': [[[-700, 110], [-500, 95], [-300, 80], [0, 75], [300, 90], [700, 120], [700, 700], [-700, 700]],
                   [[-700, 60], [-520, 30], [-500, 95], [-700, 110]]],
           'beach': [[[-300, 50], [0, 45], [300, 60], [300, 90], [0, 75], [-300, 80]]],
           'spawn': [-300, 36, round(math.pi / 2, 3)]})


if __name__ == '__main__':
    if len(sys.argv) > 1 and sys.argv[1] != '--demo':
        convert(sys.argv[1])
    else:
        demo()
