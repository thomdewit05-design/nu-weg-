#!/bin/bash
# Bouwt tegels van een klein gebied met een aangepaste graph.lua en rekent vaste proefroutes uit.
set -e
valhalla_build_config --mjolnir-tile-dir /data/tiles --mjolnir-graph-lua-name /data/graph.lua \
  --mjolnir-concurrency "$(nproc)" > valhalla.json
valhalla_build_tiles -c valhalla.json area.osm.pbf > build.log 2>&1 || { tail -20 build.log; exit 1; }
cat > /tmp/show.py <<'PY'
import json, sys
try:
    s = json.load(sys.stdin)["trip"]["summary"]
    print("%-34s %6.1f km %4d min" % (sys.argv[1], s["length"], round(s["time"] / 60)))
except Exception:
    print("%-34s GEEN ROUTE" % sys.argv[1])
PY
route() { valhalla_service valhalla.json route "{\"locations\":[$2,$3],\"costing\":\"$4\",\"costing_options\":{\"$4\":$5},\"units\":\"kilometers\"}" 2>/dev/null | python3 /tmp/show.py "$1" || true; }
AMF='{"lat":52.1561,"lon":5.3878}'; UTR='{"lat":52.0907,"lon":5.1214}'; ZST='{"lat":52.0880,"lon":5.2330}'
WRD='{"lat":52.0850,"lon":4.8830}'; VNL='{"lat":52.0280,"lon":5.5560}'; BRK='{"lat":52.1720,"lon":5.0010}'
pair() {
  route "$1 fiets" "$2" "$3" bicycle '{"bicycle_type":"hybrid"}'
  route "$1 bromfiets" "$2" "$3" motor_scooter '{"top_speed":45,"use_primary":0.5}'
  route "$1 brommobiel" "$2" "$3" auto '{"top_speed":45,"exclude_highways":true}'
}
pair "Amersfoort-Utrecht" "$AMF" "$UTR"
pair "Utrecht-Zeist" "$UTR" "$ZST"
pair "Woerden-Utrecht" "$WRD" "$UTR"
pair "Amersfoort-Veenendaal" "$AMF" "$VNL"
pair "Breukelen-Utrecht" "$BRK" "$UTR"
# Legt de bromfietsroutes per wegvak vast, zodat de tags nagekeken kunnen worden.
trace() { # naam, van, naar
  valhalla_service valhalla.json route "{\"locations\":[$2,$3],\"costing\":\"motor_scooter\",\"costing_options\":{\"motor_scooter\":{\"top_speed\":45,\"use_primary\":0.5}},\"units\":\"kilometers\"}" 2>/dev/null > /tmp/r.json
  python3 - <<'PY'
import json
d = json.load(open("/tmp/r.json"))
json.dump({"encoded_polyline": d["trip"]["legs"][0]["shape"], "shape_match": "map_snap", "costing": "motor_scooter", "units": "kilometers",
           "filters": {"attributes": ["edge.way_id", "edge.length"], "action": "include"}}, open("/tmp/t.json", "w"))
PY
  valhalla_service valhalla.json trace_attributes "$(cat /tmp/t.json)" 2>/dev/null > "/data/moped-$1.json"
}
trace amersfoort-utrecht "$AMF" "$UTR"
trace woerden-utrecht "$WRD" "$UTR"
trace amersfoort-veenendaal "$AMF" "$VNL"
