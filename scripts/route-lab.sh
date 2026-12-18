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
                if m["length"] >= 0.8:
                    print("     %5.1f km  %-14s %s" % (m["length"], m.get("travel_type", ""), ", ".join(m.get("street_names", ["(naamloos)"]))))
except Exception as e:
    print("== %-46s GEEN ROUTE: %s" % (label, json.dumps(d)[:200] if "d" in dir() else e))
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
echo; echo "Varianten bromfiets Amersfoort-Utrecht:"
route "bromfiets standaard" "$AMF" "$UTR" motor_scooter '{}'
route "bromfiets use_primary 1" "$AMF" "$UTR" motor_scooter '{"top_speed":45,"use_primary":1.0}'
route "auto zonder snelweg top 45" "$AMF" "$UTR" auto '{"top_speed":45,"exclude_highways":true}'
echo; echo "Details bromfiets Amersfoort-Utrecht:"
route "bromfiets (app)" "$AMF" "$UTR" motor_scooter '{"top_speed":45,"use_primary":0.5}' detail
echo; echo "Details fiets Amersfoort-Utrecht:"
route "fiets" "$AMF" "$UTR" bicycle '{"bicycle_type":"hybrid"}' detail
echo; echo "Brommobiel binnen Utrecht:"
route "brommobiel (app)" "$UTR" "$UTR2" auto '{"top_speed":45,"exclude_highways":true}' detail
route "auto gewoon" "$UTR" "$UTR2" auto '{}' detail
echo; echo "Toegang op wegvakken (locate):"
cat > /tmp/loc.py <<'PY'
import json, sys
d = json.load(sys.stdin)
for p in d:
    for e in (p.get("edges") or [])[:6]:
        i = e.get("edge_info", {}); ed = e.get("edge", {}); a = ed.get("access", {})
        print("   way %s %-22s use=%-10s class=%-12s fiets=%s brommer=%s auto=%s snelheid=%s" % (
            i.get("way_id"), (i.get("names") or ["-"])[0][:22], ed.get("use"), ed.get("classification", {}).get("classification"),
            a.get("bicycle"), a.get("moped"), a.get("car"), ed.get("speed")))
PY
locate() { echo " $1"; valhalla_service valhalla.json locate "{\"locations\":[$2],\"verbose\":true,\"costing\":\"$3\",\"radius\":40}" 2>/dev/null | python3 /tmp/loc.py || true; }
locate "N237 De Bilt (fiets)" '{"lat":52.1069,"lon":5.1895}' bicycle
locate "N237 Soesterberg (fiets)" '{"lat":52.1203,"lon":5.2780}' bicycle
locate "Amsterdamsestraatweg Utrecht (fiets)" '{"lat":52.1090,"lon":5.0880}' bicycle
