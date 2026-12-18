"""Telt hoe fietspaden en wegen in een OpenStreetMap-bestand getagd zijn voor brommers."""
import collections
import sys

import osmium


def sign(tags):
    value = (tags.get("traffic_sign") or "") + ";" + (tags.get("traffic_sign:forward") or "")
    for code in ("G12a", "G11", "G13", "G12", "G07", "G7"):
        if code in value:
            return code
    return "-" if value == ";" else "anders"


class Counter(osmium.SimpleHandler):
    def __init__(self, boxes):
        super().__init__()
        self.cycleways = collections.Counter()
        self.cycleway_km = collections.Counter()
        self.roads = collections.Counter()
        self.boxes = boxes
        self.samples = []

    def way(self, w):
        tags = w.tags
        highway = tags.get("highway")
        if not highway:
            return
        try:
            km = osmium.geom.haversine_distance(w.nodes) / 1000
        except Exception:
            km = 0
        if highway == "cycleway":
            key = (tags.get("moped", "-"), tags.get("mofa", "-"), sign(tags))
            self.cycleways[key] += 1
            self.cycleway_km[key] += km
        elif highway in ("primary", "secondary", "tertiary", "trunk", "unclassified", "residential"):
            self.roads[(highway, tags.get("moped", "-"), tags.get("bicycle", "-"))] += km
        try:
            node = w.nodes[len(w.nodes) // 2]
            lat, lon = node.lat, node.lon
        except Exception:
            return
        for name, (la, lo) in self.boxes.items():
            if abs(lat - la) < 0.0012 and abs(lon - lo) < 0.002 and highway in ("cycleway", "primary", "secondary", "tertiary", "service", "unclassified", "residential"):
                self.samples.append((name, w.id, highway, tags.get("name", "-"), {k: v for k, v in tags if k in (
                    "moped", "mofa", "bicycle", "traffic_sign", "maxspeed", "motor_vehicle", "oneway", "foot", "access", "cycleway", "vehicle")}))


boxes = {"N237 Zeist-De Bilt": (52.1015, 5.2125), "N237 De Bilt": (52.1069, 5.1895), "N237 Soesterberg": (52.1195, 5.2790)}
counter = Counter(boxes)
counter.apply_file(sys.argv[1], locations=True)

total = sum(counter.cycleway_km.values())
print("== Fietspaden (highway=cycleway): %d km" % total)
print("   %-12s %-12s %-8s %8s %6s" % ("moped", "mofa", "bord", "km", "%"))
for key, km in counter.cycleway_km.most_common(25):
    print("   %-12s %-12s %-8s %8.0f %5.1f%%" % (key[0], key[1], key[2], km, 100 * km / total))
print("== Wegen: km per (soort, moped, bicycle), alleen met een moped- of bicycle-tag")
for key, km in sorted(counter.roads.items(), key=lambda item: -item[1]):
    if (key[1] != "-" or key[2] != "-") and km > 20:
        print("   %-13s moped=%-13s bicycle=%-13s %7.0f km" % (key[0], key[1], key[2], km))
print("== Voorbeelden langs de N237")
for sample in sorted(counter.samples)[:60]:
    print("   %-20s way %-11s %-12s %-22s %s" % (sample[0], sample[1], sample[2], sample[3][:22], sample[4]))
