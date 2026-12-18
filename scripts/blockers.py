"""Loopt een fietsroute per wegvak na en meldt waar een brommer volgens de kaarttags niet mag."""
import json
import sys

import osmium

pbf, traces = sys.argv[1], sys.argv[2:]
wanted = {}
routes = {}
for path in traces:
    edges = json.load(open(path)).get("edges", [])
    routes[path] = edges
    for edge in edges:
        wanted[edge["way_id"]] = None


class Tags(osmium.SimpleHandler):
    def way(self, w):
        if w.id in wanted:
            wanted[w.id] = {k: v for k, v in w.tags}


Tags().apply_file(pbf)
YES = {"yes", "designated", "permissive", "destination"}


def moped_allowed(tags):
    """Zoals Valhalla het nu leest."""
    highway = tags.get("highway")
    moped, mofa = tags.get("moped"), tags.get("mofa")
    if highway in ("cycleway", "path", "footway", "pedestrian"):
        if moped is not None:
            return moped in YES
        return mofa in YES
    if moped == "no":
        return False
    if moped is None and mofa == "no":
        return False
    return True


KEYS = ("highway", "moped", "mofa", "bicycle", "traffic_sign", "maxspeed", "motor_vehicle", "vehicle", "access", "name", "cycleway", "cycleway:both", "cycleway:right", "cycleway:left", "sidewalk", "motorroad", "lanes", "ref")
for path, edges in routes.items():
    total = sum(e["length"] for e in edges)
    blocked = 0.0
    print("== %s: %.1f km in %d wegvakken" % (path, total, len(edges)))
    position = 0.0
    last = None
    for edge in edges:
        tags = wanted.get(edge["way_id"])
        if tags is None:
            position += edge["length"]
            continue
        if not moped_allowed(tags):
            blocked += edge["length"]
            if last != edge["way_id"]:
                print("   km %5.1f  %4.0f m  way %-11s %s" % (
                    position, edge["length"] * 1000, edge["way_id"], {k: tags[k] for k in KEYS if k in tags}))
            last = edge["way_id"]
        position += edge["length"]
    print("   brommer niet toegestaan op %.1f km van %.1f km" % (blocked, total))
