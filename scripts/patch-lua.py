"""Maakt een variant van Valhalla's graph.lua met aangepaste brommerregels voor Nederland.

Gebruik: patch-lua.py <graph.lua in> <graph.lua uit> <variant>
De regels worden vooraan in filter_tags_generic gezet en passen alleen de tags aan die
Valhalla daarna zelf leest; de rest van het bestand blijft ongewijzigd.
"""
import sys

source, target, variant = sys.argv[1:4]

RULES = {
    # Ongewijzigd.
    "stock": "",
    # Fietspad zonder enige brommer- of snorfietstag: brommer toegestaan.
    "untagged": '''
  if kv["highway"] == "cycleway" and kv["moped"] == nil and kv["mofa"] == nil then
    kv["moped"] = "yes"
  end
''',
    # Fietspad waar de snorfiets mag (G11): ook de brommer toelaten.
    "g11": '''
  if kv["highway"] == "cycleway" and kv["moped"] == "no" and (kv["mofa"] == "yes" or kv["mofa"] == "designated") then
    kv["moped"] = "yes"
  end
''',
    # Rijbaan met alleen een snorfietsverbod (mofa=no): dat geldt niet voor de bromfiets.
    "roadmofa": '''
  if kv["highway"] ~= "cycleway" and kv["moped"] == nil and kv["mofa"] ~= nil then
    kv["mofa"] = nil
  end
''',
    # Rijbaan met brommerverbod: toch toelaten.
    "roads": '''
  if kv["highway"] ~= "cycleway" and kv["highway"] ~= "path" and kv["highway"] ~= "footway" and kv["highway"] ~= "pedestrian" then
    if kv["moped"] == "no" then kv["moped"] = nil end
    if kv["mofa"] == "no" then kv["mofa"] = nil end
  end
''',
}

text = open(source).read()
marker = "function filter_tags_generic(kv)\n"
assert marker in text, "filter_tags_generic niet gevonden"
rules = "".join(RULES[name] for name in variant.split("+"))
open(target, "w").write(text.replace(marker, marker + rules, 1))
print("variant %s: %d regels toegevoegd" % (variant, rules.count("\n")))
