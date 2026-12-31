#!/usr/bin/env python3
"""Verify the geographic import extent includes all target district centres."""
from __future__ import annotations
import argparse
import json
import sys
from pathlib import Path

DEFAULT_BBOX = (41.50, 11.50, 55.00, 19.50)
# Hodeidah, Raymah, Sana'a governorate, Amanat Al-Asimah, and Al-Mahwit.
EXPECTED_COUNTS = {"YE18": 26, "YE31": 6, "YE23": 16, "YE13": 12, "YE27": 9}
REQUIRED_IDS = {
    "YE1809",  # Ad Dahi
    "YE1810",  # Bajil
    "YE3103",  # Al Jabin, Raymah
    "YE2310",  # Manakhah, Sana'a governorate
    "YE2709",  # Al Mahwit
    "YE1301",  # Old Sana'a
}


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--districts", default="data/geo/yemen_districts.json")
    parser.add_argument("--bbox", default=",".join(str(value) for value in DEFAULT_BBOX))
    parser.add_argument("--require-all-districts", action="store_true", help="يفرض وجود مراكز المديريات الـ335 داخل نطاق اليمن الكامل")
    args = parser.parse_args()
    try:
        bbox = tuple(float(value.strip()) for value in args.bbox.split(","))
        if len(bbox) != 4:
            raise ValueError("bbox needs west,south,east,north")
        west, south, east, north = bbox
        if not (-180 <= west < east <= 180 and -90 <= south < north <= 90):
            raise ValueError("bbox coordinate range invalid")
        document = json.loads(Path(args.districts).read_text(encoding="utf-8"))
        districts = document.get("districts", [])
        if not isinstance(districts, list):
            raise ValueError("districts is not an array")
        if args.require_all_districts:
            selected = districts
            counts = {}
            outside = [
                {"id": item.get("id"), "name_ar": item.get("name_ar"), "governorate_id": item.get("governorate_id"),
                 "lat": item.get("lat"), "lon": item.get("lon")}
                for item in selected
                if not (south <= float(item["lat"]) <= north and west <= float(item["lon"]) <= east)
            ]
            seen_ids = {str(item.get("id", "")) for item in selected}
            missing = ["expected_335_districts"] if len(selected) != 335 else []
            if len(seen_ids) != len(selected):
                missing.append("duplicate_district_ids")
            report = {
                "bbox_wgs84": list(bbox),
                "district_centres_total": len(selected),
                "expected_district_centres": 335,
                "all_district_centres_inside_bbox": not outside,
                "centres_outside_bbox": outside[:40],
                "missing_or_invalid": missing,
                "scope": "full Yemen incl. Socotra bounding envelope; final land clipping uses ADM2 polygons",
            }
            print(json.dumps(report, ensure_ascii=False, indent=2))
            if len(selected) != 335 or len(seen_ids) != len(selected) or outside or missing:
                return 1
            print("FULL YEMEN EXTENT: ALL 335 DISTRICT CENTRES ARE INSIDE THE IMPORT EXTENT")
        else:
            selected = [item for item in districts if item.get("governorate_id") in EXPECTED_COUNTS]
            counts = {
                code: sum(1 for item in selected if item.get("governorate_id") == code)
                for code in EXPECTED_COUNTS
            }
            outside = [
                {"id": item.get("id"), "name_ar": item.get("name_ar"), "governorate_id": item.get("governorate_id"),
                 "lat": item.get("lat"), "lon": item.get("lon")}
                for item in selected
                if not (south <= float(item["lat"]) <= north and west <= float(item["lon"]) <= east)
            ]
            ids = {str(item.get("id", "")) for item in selected}
            missing = sorted(REQUIRED_IDS - ids)
            report = {
                "bbox_wgs84": list(bbox),
                "governorate_district_counts": counts,
                "target_centres_total": len(selected),
                "required_route_and_city_centres_present": not missing,
                "centres_outside_bbox": outside,
                "missing_focus_ids": missing,
                "scope": ["Al Hudaydah", "Raymah", "Sana'a", "Amanat Al-Asimah", "Al Mahwit"],
            }
            print(json.dumps(report, ensure_ascii=False, indent=2))
            if counts != EXPECTED_COUNTS or outside or missing:
                return 1
            print("TARGET REGION: ALL 69 DISTRICT CENTRES IN THE FIVE TARGET GOVERNORATES ARE INSIDE THE IMPORT EXTENT")
        return 0
    except Exception as exc:
        print(f"TARGET REGION CHECK FAILED: {exc}", file=sys.stderr)
        return 2


if __name__ == "__main__":
    raise SystemExit(main())
