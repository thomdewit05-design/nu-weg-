#!/bin/bash
# Legt de fietsroute Amersfoort-Utrecht vast per wegvak, om te zien waar een brommer niet mag.
set -e
AMF='{"lat":52.1561,"lon":5.3878}'; UTR='{"lat":52.0907,"lon":5.1214}'
AMS='{"lat":52.3791,"lon":4.9003}'
trace() { # naam, van, naar
  valhalla_service valhalla.json route "{\"locations\":[$2,$3],\"costing\":\"bicycle\",\"units\":\"kilometers\"}" 2>/dev/null > /tmp/r.json
  python3 - "$1" <<'PY'
import json, sys
d = json.load(open("/tmp/r.json"))
shape = d["trip"]["legs"][0]["shape"]
json.dump({"encoded_polyline": shape, "shape_match": "map_snap", "costing": "bicycle", "units": "kilometers",
           "filters": {"attributes": ["edge.way_id", "edge.length", "edge.use", "edge.names", "edge.road_class"], "action": "include"}},
          open("/tmp/t.json", "w"))
PY
  valhalla_service valhalla.json trace_attributes "$(cat /tmp/t.json)" 2>/dev/null > "/data/trace-$1.json"
  echo "trace-$1.json: $(wc -c < /data/trace-$1.json) bytes"
}
trace amersfoort-utrecht "$AMF" "$UTR"
trace amsterdam-utrecht "$AMS" "$UTR"
