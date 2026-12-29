#!/usr/bin/env python3
"""Verify the selected map extent contains every Hodeidah and Raymah district centre."""
from __future__ import annotations
import argparse
import json
import sys
from pathlib import Path

DEFAULT_BBOX = (42.20, 13.40, 44.25, 16.10)
EXPECTED_COUNTS = {"YE18": 26, "YE31": 6}
REQUIRED_IDS = {"YE1809", "YE1810", "YE3103"}  # Ad Dahi, Bajil, Al Jabin


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--districts", default="data/geo/yemen_districts.json")
    parser.add_argument("--bbox", default=",".join(str(value) for value in DEFAULT_BBOX))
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
        selected = [item for item in districts if item.get("governorate_id") in EXPECTED_COUNTS]
        counts = {code: sum(1 for item in selected if item.get("governorate_id") == code) for code in EXPECTED_COUNTS}
        outside = [
            {"id": item.get("id"), "name_ar": item.get("name_ar"), "lat": item.get("lat"), "lon": item.get("lon")}
            for item in selected
            if not (south <= float(item["lat"]) <= north and west <= float(item["lon"]) <= east)
        ]
        ids = {str(item.get("id", "")) for item in selected}
        missing = sorted(REQUIRED_IDS - ids)
        report = {
            "bbox_wgs84": list(bbox),
            "governorate_district_counts": counts,
            "target_centres_total": len(selected),
            "required_focus_ids_present": not missing,
            "centres_outside_bbox": outside,
            "missing_focus_ids": missing,
        }
        print(json.dumps(report, ensure_ascii=False, indent=2))
        if counts != EXPECTED_COUNTS or outside or missing:
            return 1
        print("TARGET REGION: ALL 32 HODEIDAH/RAYMAH DISTRICT CENTRES ARE INSIDE THE IMPORT EXTENT")
        return 0
    except Exception as exc:
        print(f"TARGET REGION CHECK FAILED: {exc}", file=sys.stderr)
        return 2


if __name__ == "__main__":
    raise SystemExit(main())
