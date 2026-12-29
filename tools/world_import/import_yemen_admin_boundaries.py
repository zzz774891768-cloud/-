#!/usr/bin/env python3
"""استيراد حدود المحافظات والمديريات من GeoJSON موثوق إلى قطاعات جغرافية."""
from __future__ import annotations
import argparse
import json
import math
import sys
from pathlib import Path
from typing import Any

from pyproj import CRS, Transformer
from shapely.geometry import shape, box, Polygon, MultiPolygon, GeometryCollection, LineString, MultiLineString
from shapely.ops import transform

ORIGIN_LAT = 15.3694
ORIGIN_LON = 44.1910
RADIUS_M = 6371008.8
LOCAL_CRS = CRS.from_proj4(
    f"+proj=aeqd +lat_0={ORIGIN_LAT} +lon_0={ORIGIN_LON} "
    f"+R={RADIUS_M} +units=m +no_defs +type=crs"
)
PROJECT = Transformer.from_crs("EPSG:4326", LOCAL_CRS, always_xy=True)


def pick(props: dict[str, Any], names: tuple[str, ...], fallback: str = "") -> str:
    for key in names:
        value = props.get(key)
        if value not in (None, ""):
            return str(value)
    return fallback


def line_parts(geom: Any) -> list[LineString]:
    if geom.is_empty:
        return []
    if isinstance(geom, LineString):
        return [geom] if len(geom.coords) >= 2 else []
    if isinstance(geom, MultiLineString):
        return [line for line in geom.geoms if len(line.coords) >= 2]
    if isinstance(geom, GeometryCollection):
        output: list[LineString] = []
        for part in geom.geoms:
            output.extend(line_parts(part))
        return output
    return []


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--input", required=True, help="ملف GeoJSON لحدود المديريات (يفضّل OCHA COD-AB ADM2)")
    parser.add_argument("--output", default="data/world/boundaries")
    parser.add_argument("--tile-size", type=float, default=1000.0)
    parser.add_argument("--source-label", default="OCHA Yemen COD-AB ADM2")
    parser.add_argument("--source-url", default="https://data.humdata.org/dataset/cod-ab-yem")
    args = parser.parse_args()
    source = Path(args.input)
    if not source.is_file():
        print(f"GeoJSON not found: {source}", file=sys.stderr)
        return 2
    if abs(args.tile_size - 1000.0) > 0.001:
        print("tile-size must be 1000 metres to match the in-game vector grid", file=sys.stderr)
        return 2
    try:
        document = json.loads(source.read_text(encoding="utf-8"))
        features = document.get("features", [])
    except Exception as exc:
        print(f"Invalid GeoJSON: {exc}", file=sys.stderr)
        return 2
    if not isinstance(features, list) or not features:
        print("GeoJSON has no features", file=sys.stderr)
        return 2

    output = Path(args.output)
    output.mkdir(parents=True, exist_ok=True)
    for stale in output.glob("*.json"):
        stale.unlink()
    manifest_path = output.parent / "admin_boundaries_manifest.json"
    if manifest_path.exists():
        manifest_path.unlink()
    tiles: dict[tuple[int, int], list[dict[str, Any]]] = {}
    accepted = 0
    dropped = 0
    for feature in features:
        try:
            if not feature.get("geometry"):
                dropped += 1
                continue
            props = feature.get("properties") or {}
            geom = shape(feature["geometry"])
            if not geom.is_valid:
                geom = geom.buffer(0)
            projected = transform(lambda x, y, z=None: PROJECT.transform(x, y), geom)
            if projected.is_empty:
                dropped += 1
                continue
            admin_id = pick(props, ("ADM2_PCODE", "admin2Pcode", "district_id", "id", "P_CODE", "code"), str(feature.get("id", accepted)))
            governorate = pick(props, ("ADM1_AR", "ADM1_EN", "admin1Name", "governorate", "ADM1_PCODE"), "")
            district = pick(props, ("ADM2_AR", "ADM2_EN", "admin2Name", "district", "NAME_2", "name"), "")
            border = projected.boundary
            minx, miny, maxx, maxy = border.bounds
            ix0 = math.floor(minx / args.tile_size)
            ix1 = math.floor((maxx - 1e-6) / args.tile_size)
            iz0 = math.floor(miny / args.tile_size)
            iz1 = math.floor((maxy - 1e-6) / args.tile_size)
            for ix in range(ix0, ix1 + 1):
                for iz in range(iz0, iz1 + 1):
                    clipped = border.intersection(box(ix * args.tile_size, iz * args.tile_size, (ix + 1) * args.tile_size, (iz + 1) * args.tile_size))
                    for line in line_parts(clipped):
                        points = [[round(x - ix * args.tile_size, 1), round(y - iz * args.tile_size, 1)] for x, y in line.coords]
                        if len(points) < 2:
                            continue
                        key = (ix, iz)
                        tiles.setdefault(key, []).append({
                            "id": admin_id,
                            "governorate": governorate,
                            "district": district,
                            "points": points,
                        })
            accepted += 1
        except Exception:
            dropped += 1

    for (ix, iz), records in tiles.items():
        path = output / f"{ix}_{iz}.json"
        path.write_text(json.dumps({"schema_version": 1, "tile_x": ix, "tile_z": iz, "boundaries": records}, ensure_ascii=False, separators=(",", ":")), encoding="utf-8")
    manifest = {
        "schema_version": 1,
        "dataset": "Yemen administrative district boundaries",
        "source_label": args.source_label,
        "source_url": args.source_url,
        "projection": "AEQD_Sanaa_15.3694_44.1910_R6371008.8",
        "tile_size_m": args.tile_size,
        "input_features": len(features),
        "accepted_features": accepted,
        "discarded_features": dropped,
        "tile_count": len(tiles),
        "notice": "تخزّن خطوط الحدود فقط؛ لا تمثل الشوارع أو حدود قطع الأراضي أو واجهات المباني. استخدم ملف GeoJSON نفسه لتوليد تغطية DEM داخل اليابسة.",
    }
    (output.parent / "admin_boundaries_manifest.json").write_text(json.dumps(manifest, ensure_ascii=False, indent=2), encoding="utf-8")
    print(json.dumps(manifest, ensure_ascii=False, indent=2))
    return 0 if accepted else 1


if __name__ == "__main__":
    raise SystemExit(main())
