#!/bin/bash
# Onderzoek: hoe leest Valhalla brommertoegang, en wat staat er in OpenStreetMap langs de N237?
set -e
echo "== graph.lua: regels over moped/mofa"
lua=$(find / -name "graph.lua" 2>/dev/null | head -1); echo "bestand: $lua"
grep -n -i "moped\|mofa" "$lua" | head -80
