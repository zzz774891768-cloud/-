#!/usr/bin/env python3
"""Build a compact viewport index for the 22 governorate road catalogs."""
from __future__ import annotations
import argparse, json, sys
from pathlib import Path

def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--source", type=Path, default=Path("data/geo/roads"))
    parser.add_argument("--output", type=Path, default=Path("data/geo/yemen_roads_index.json"))
    args = parser.parse_args()
    if not args.source.is_dir():
        print(f"Road catalog directory is missing: {args.source}", file=sys.stderr); return 2
    files=[]
    for path in sorted(args.source.glob("YE*.json")):
        try:
            payload=json.loads(path.read_text(encoding="utf-8")); roads=payload.get("roads", [])
            lats=[]; lons=[]; sharp=hairpins=0
            for road in roads:
                sharp += int(road.get("sharp", 0) or 0); hairpins += int(road.get("hairpins", 0) or 0)
                for point in road.get("pts", []):
                    if isinstance(point, list) and len(point)==2:
                        lats.append(float(point[0])); lons.append(float(point[1]))
            if not lats: continue
            files.append({"gov_id":path.stem,"file":path.name,"count":len(roads),"sharp":sharp,"hairpins":hairpins,
                          "min_lat":min(lats),"max_lat":max(lats),"min_lon":min(lons),"max_lon":max(lons)})
        except Exception as exc:
            print(f"Invalid road file {path}: {exc}", file=sys.stderr); return 1
    if len(files) != 22:
        print(f"Expected 22 governorate road files, found {len(files)}", file=sys.stderr); return 1
    result={"schema_version":1,"source":"data/geo/roads/*.json","governorate_files":len(files),
            "total_roads":sum(x["count"] for x in files),"sharp_curves":sum(x["sharp"] for x in files),
            "hairpins":sum(x["hairpins"] for x in files),"files":files}
    args.output.parent.mkdir(parents=True,exist_ok=True)
    args.output.write_text(json.dumps(result,ensure_ascii=False,separators=(",",":")),encoding="utf-8")
    print(json.dumps({k:v for k,v in result.items() if k!="files"},ensure_ascii=False,indent=2))
    return 0

if __name__ == "__main__": raise SystemExit(main())
