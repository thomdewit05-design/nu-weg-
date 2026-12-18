#!/bin/bash
# Proefroutes tegen de gebouwde kaartgegevens. Draait in de Valhalla-container met /data als werkmap.
set -e
cat > /tmp/show.py <<'PY'
import json, sys
label = sys.argv[1]
try:
    d = json.load(sys.stdin)
    s = d["trip"]["summary"]
    print("== %-46s %6.1f km %4d min" % (label, s["length"], round(s["time"] / 60)))
    if len(sys.argv) > 2:
        for leg in d["trip"]["legs"]:
            for m in leg["maneuvers"]:
                if m["length"] >= 2.0:
                    print("     %5.1f km  %s" % (m["length"], ", ".join(m.get("street_names", ["(naamloos)"]))))
except Exception as e:
    print("== %-46s GEEN ROUTE (%s)" % (label, e))
PY
route() { # label, from, to, costing, options-json, [detail]
  body="{\"locations\":[$2,$3],\"costing\":\"$4\",\"costing_options\":{\"$4\":$5},\"units\":\"kilometers\"}"
  valhalla_service valhalla.json route "$body" 2>/dev/null | python3 /tmp/show.py "$1" $6 || true
}
AMS='{"lat":52.3791,"lon":4.9003}'; UTR='{"lat":52.0907,"lon":5.1214}'
AMF='{"lat":52.1561,"lon":5.3878}'; HLM='{"lat":52.3874,"lon":4.6462}'; LEI='{"lat":52.1601,"lon":4.4970}'
ZWO='{"lat":52.5168,"lon":6.0830}'; DEV='{"lat":52.2550,"lon":6.1639}'; UTR2='{"lat":52.0700,"lon":5.1500}'
pair() { # naam, van, naar
  route "$1 fiets" "$2" "$3" bicycle '{"bicycle_type":"hybrid"}'
  route "$1 bromfiets (app)" "$2" "$3" motor_scooter '{"top_speed":45,"use_primary":0.5}'
  route "$1 brommobiel (app)" "$2" "$3" auto '{"top_speed":45,"exclude_highways":true}'
}
pair "Amsterdam-Utrecht" "$AMS" "$UTR"
pair "Amersfoort-Utrecht" "$AMF" "$UTR"
pair "Haarlem-Leiden" "$HLM" "$LEI"
pair "Zwolle-Deventer" "$ZWO" "$DEV"
pair "Utrecht binnen de stad" "$UTR" "$UTR2"
echo; echo "Details bromfiets Amsterdam-Utrecht:"
route "bromfiets (app)" "$AMS" "$UTR" motor_scooter '{"top_speed":45,"use_primary":0.5}' detail
echo; echo "Details brommobiel Amsterdam-Utrecht:"
route "brommobiel (app)" "$AMS" "$UTR" auto '{"top_speed":45,"exclude_highways":true}' detail
