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
from shapely.ops import transform, transform as shapely_transform, unary_union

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


def polygon_parts(geom: Any) -> list[Polygon]:
    if geom.is_empty:
        return []
    if isinstance(geom, Polygon):
        return [geom]
    if isinstance(geom, MultiPolygon):
        return list(geom.geoms)
    if isinstance(geom, GeometryCollection):
        out: list[Polygon] = []
        for part in geom.geoms:
            out.extend(polygon_parts(part))
        return out
    return []


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--input", required=True, help="ملف GeoJSON لحدود المديريات (يفضّل OCHA COD-AB ADM2)")
    parser.add_argument("--output", default="data/world/boundaries")
    parser.add_argument("--tile-size", type=float, default=1000.0)
    parser.add_argument("--source-label", default="")
    parser.add_argument("--source-url", default="")
    parser.add_argument("--license", default="")
    parser.add_argument("--map-outline", type=Path, default=None, help="ملف مضلعات شكل اليابسة المدمجة لخريطة اليمن الوطنية")
    parser.add_argument("--bbox", default="42.20,13.40,45.10,16.25", help="غرب,جنوب,شرق,شمال بدرجات WGS84؛ يطابق نطاق الحديدة وريمة وصنعاء وأمانة العاصمة والمحويت")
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
        source_manifest_path = source.with_suffix(source.suffix + ".manifest.json")
        source_metadata = json.loads(source_manifest_path.read_text(encoding="utf-8")) if source_manifest_path.is_file() else {}
        source_label = args.source_label or str(source_metadata.get("dataset", "Yemen ADM2 GeoJSON source"))
        source_url = args.source_url or str(source_metadata.get("download_url", source_metadata.get("api_url", "")))
        source_license = args.license or str(source_metadata.get("license", "Not supplied by source metadata; verify before redistribution"))
    except Exception as exc:
        print(f"Invalid GeoJSON or source manifest: {exc}", file=sys.stderr)
        return 2
    if not isinstance(features, list) or not features:
        print("GeoJSON has no features", file=sys.stderr)
        return 2

    try:
        bbox_values = tuple(float(part.strip()) for part in args.bbox.split(","))
        if len(bbox_values) != 4:
            raise ValueError("expected four values")
        min_lon, min_lat, max_lon, max_lat = bbox_values
        if not (-180.0 <= min_lon < max_lon <= 180.0 and -90.0 <= min_lat < max_lat <= 90.0):
            raise ValueError("coordinates out of range")
        clip_wgs84 = box(min_lon, min_lat, max_lon, max_lat)
        clip_projected = shapely_transform(lambda x, y, z=None: PROJECT.transform(x, y), clip_wgs84)
    except Exception as exc:
        print(f"Invalid --bbox (west,south,east,north): {exc}", file=sys.stderr)
        return 2

    output = Path(args.output)
    output.mkdir(parents=True, exist_ok=True)
    for stale in output.glob("*.json"):
        stale.unlink()
    manifest_path = output.parent / "admin_boundaries_manifest.json"
    if manifest_path.exists():
        manifest_path.unlink()
    tiles: dict[tuple[int, int], list[dict[str, Any]]] = {}
    map_geometries: list[Any] = []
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
            geom = geom.intersection(clip_wgs84)
            if geom.is_empty:
                dropped += 1
                continue
            map_geometries.append(geom)
            projected = transform(lambda x, y, z=None: PROJECT.transform(x, y), geom)
            projected = projected.intersection(clip_projected)
            if projected.is_empty:
                dropped += 1
                continue
            admin_id = pick(props, ("ADM2_PCODE", "admin2Pcode", "district_id", "shapeID", "id", "P_CODE", "code"), str(feature.get("id", accepted)))
            governorate = pick(props, ("ADM1_AR", "ADM1_EN", "admin1Name", "governorate", "ADM1_PCODE"), "")
            district = pick(props, ("ADM2_AR", "ADM2_EN", "admin2Name", "district", "NAME_2", "shapeName", "name"), "")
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
    # Dissolve all district polygons into a single national land silhouette.
    # The source ADM2 polygons include the mainland, Socotra and their islands.
    map_outline_path = args.map_outline or (output.parent.parent / "geo" / "yemen_land_outline.json")
    outline_components = 0
    outline_bounds = None
    if map_geometries:
        dissolved = unary_union(map_geometries)
        if not dissolved.is_valid:
            dissolved = dissolved.buffer(0)
        # 0.0015 degrees is roughly 150 m: compact at national zoom while keeping
        # coast bends and island outlines recognisable.
        dissolved = dissolved.simplify(0.0015, preserve_topology=True)
        outline_polygons = polygon_parts(dissolved)
        polygon_payload = []
        for polygon in outline_polygons:
            exterior = list(polygon.exterior.coords)
            if len(exterior) < 4:
                continue
            # District polygons are dissolved first so internal district borders
            # do not fragment or darken the rendered national land shape.
            ring = [[round(float(lat), 6), round(float(lon), 6)] for lon, lat in exterior[:-1]]
            if len(ring) >= 3:
                polygon_payload.append({"points": ring})
        outline_components = len(polygon_payload)
        if polygon_payload:
            outline_bounds = [round(v, 6) for v in dissolved.bounds]
            map_outline_path.parent.mkdir(parents=True, exist_ok=True)
            map_outline_path.write_text(json.dumps({
                "schema_version": 1,
                "source": source_label,
                "license": source_license,
                "attribution": "Administrative boundary data; see admin_boundaries_manifest.json",
                "simplification_degrees": 0.0015,
                "components": outline_components,
                "bounds_lon_lat": outline_bounds,
                "polygons": polygon_payload,
            }, ensure_ascii=False, separators=(",", ":")), encoding="utf-8")
        else:
            raise RuntimeError("Could not dissolve ADM2 polygons into a national map outline")

    manifest = {
        "schema_version": 1,
        "dataset": "Yemen administrative district boundaries",
        "source_label": source_label,
        "source_url": source_url,
        "license": source_license,
        "boundary_year": source_metadata.get("boundary_year"),
        "boundary_source": source_metadata.get("boundary_source"),
        "region_bbox_wgs84": list(bbox_values),
        "projection": "AEQD_Sanaa_15.3694_44.1910_R6371008.8",
        "tile_size_m": args.tile_size,
        "input_features": len(features),
        "accepted_features": accepted,
        "discarded_features": dropped,
        "tile_count": len(tiles),
        "map_outline_file": str(map_outline_path),
        "map_outline_components": outline_components,
        "map_outline_bounds_lon_lat": outline_bounds,
        "notice": "تخزّن خطوط الحدود فقط؛ لا تمثل الشوارع أو حدود قطع الأراضي أو واجهات المباني. استخدم ملف GeoJSON نفسه لتوليد تغطية DEM داخل اليابسة.",
    }
    (output.parent / "admin_boundaries_manifest.json").write_text(json.dumps(manifest, ensure_ascii=False, indent=2), encoding="utf-8")
    print(json.dumps(manifest, ensure_ascii=False, indent=2))
    return 0 if accepted else 1


if __name__ == "__main__":
    raise SystemExit(main())
