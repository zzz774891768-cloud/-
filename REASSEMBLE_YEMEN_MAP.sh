#!/usr/bin/env sh
set -eu
cd "$(dirname "$0")"
src="tools/source_data"
cat "$src/yemen-261229.osm.pbf.part001" "$src/yemen-261229.osm.pbf.part002" "$src/yemen-261229.osm.pbf.part003" > "$src/yemen-261229.osm.pbf"
expected="28e49c1d37ba3a0d029cab1af04b3af0788e840445629dc90d5f878813f6af62"
actual="$(sha256sum "$src/yemen-261229.osm.pbf" | awk '{print $1}')"
if [ "$actual" != "$expected" ]; then rm -f "$src/yemen-261229.osm.pbf"; echo "ERROR: SHA-256 mismatch" >&2; exit 1; fi
echo "SUCCESS: Yemen map data reassembled and SHA-256 verified."
