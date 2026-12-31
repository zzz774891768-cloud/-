#!/usr/bin/env python3
"""تحويل نموذج ارتفاعات Copernicus GLO-30/GLO-90 (GeoTIFF/VRT) إلى شبكات ارتفاع وقناع يابسة لكل قطاع OSM."""
from __future__ import annotations
import argparse
import json
import math
import sys
from pathlib import Path

import numpy as np
import rasterio
from rasterio.transform import from_origin
from rasterio.warp import Resampling, reproject, transform_bounds
from rasterio.fill import fillnodata
from pyproj import CRS, Transformer
from shapely.geometry import shape, box
from shapely.ops import unary_union
from shapely import contains_xy
from shapely.ops import transform as transform_geometry

ORIGIN_LAT = 15.3694
ORIGIN_LON = 44.1910
RADIUS_M = 6371008.8
LOCAL_CRS = CRS.from_proj4(
    f"+proj=aeqd +lat_0={ORIGIN_LAT} +lon_0={ORIGIN_LON} "
    f"+R={RADIUS_M} +units=m +no_defs +type=crs"
)


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--input", required=True, help="ملف Copernicus GLO-30 GeoTIFF أو VRT")
    parser.add_argument("--tiles", default="data/world/tiles", help="مجلد قطاعات OSM")
    parser.add_argument("--admin-geojson", default="", help="GeoJSON حدود المديريات؛ عند تحديده تُنشأ تغطية تضاريس مستمرة داخل حدود اليمن")
    parser.add_argument("--output", default="data/world/terrain")
    parser.add_argument("--tile-size", type=float, default=10000.0)
    parser.add_argument("--samples", type=int, default=112, help="عينات الارتفاع لكل ضلع؛ 112 للنطاق الوطني (نحو 90م)، و334 للنطاق الإقليمي (نحو 30م)")
    parser.add_argument("--bbox", default="", help="قص هندسة حدود ADM2 إلى غرب,جنوب,شرق,شمال WGS84")
    args = parser.parse_args()
    source_path = Path(args.input)
    tiles_path = Path(args.tiles)
    out_path = Path(args.output)
    if not source_path.is_file() or not tiles_path.is_dir():
        print("DEM input or OSM tiles folder was not found.", file=sys.stderr)
        return 2
    if args.samples < 8 or args.samples > 512:
        print("samples must be between 8 and 512", file=sys.stderr)
        return 2
    if args.tile_size < 1000 or args.tile_size > 50000:
        print("tile-size must be between 1000 and 50000 metres", file=sys.stderr)
        return 2
    tile_keys: set[tuple[int, int]] = set()
    land_geometries = []
    for path in tiles_path.glob("*.json"):
        try:
            osm_ix, osm_iz = (int(value) for value in path.stem.split("_", 1))
            # قطاعات OSM هي 1 كم؛ نربطها بقطاع DEM أكبر 10 كم.
            tile_keys.add((math.floor(osm_ix * 1000.0 / args.tile_size), math.floor(osm_iz * 1000.0 / args.tile_size)))
        except ValueError:
            continue
    clip_local = None
    if args.bbox:
        try:
            bbox_values = tuple(float(value.strip()) for value in args.bbox.split(","))
            if len(bbox_values) != 4:
                raise ValueError("expected four values")
            west, south, east, north = bbox_values
            if not (-180 <= west < east <= 180 and -90 <= south < north <= 90):
                raise ValueError("coordinates out of range")
            to_local_for_clip = Transformer.from_crs("EPSG:4326", LOCAL_CRS, always_xy=True)
            clip_local = transform_geometry(lambda x, y, z=None: to_local_for_clip.transform(x, y), box(west, south, east, north))
        except Exception as exc:
            print(f"Invalid --bbox: {exc}", file=sys.stderr)
            return 2
    if args.admin_geojson:
        admin_path = Path(args.admin_geojson)
        if not admin_path.is_file():
            print(f"Admin GeoJSON not found: {admin_path}", file=sys.stderr)
            return 2
        try:
            admin_data = json.loads(admin_path.read_text(encoding="utf-8"))
            to_local = Transformer.from_crs("EPSG:4326", LOCAL_CRS, always_xy=True)
            for feature in admin_data.get("features", []):
                if not feature.get("geometry"):
                    continue
                geom = shape(feature["geometry"])
                if not geom.is_valid:
                    geom = geom.buffer(0)
                projected = transform_geometry(lambda x, y, z=None: to_local.transform(x, y), geom)
                if clip_local is not None:
                    projected = projected.intersection(clip_local)
                if projected.is_empty:
                    continue
                land_geometries.append(projected)
                minx, miny, maxx, maxy = projected.bounds
                ix0 = math.floor(minx / args.tile_size)
                ix1 = math.floor((maxx - 1e-6) / args.tile_size)
                iz0 = math.floor(miny / args.tile_size)
                iz1 = math.floor((maxy - 1e-6) / args.tile_size)
                for ix in range(ix0, ix1 + 1):
                    for iz in range(iz0, iz1 + 1):
                        if projected.intersects(box(ix * args.tile_size, iz * args.tile_size, (ix + 1) * args.tile_size, (iz + 1) * args.tile_size)):
                            tile_keys.add((ix, iz))
        except Exception as exc:
            print(f"تعذر قراءة GeoJSON للحدود: {exc}", file=sys.stderr)
            return 2
    if not tile_keys:
        print("لم توجد قطاعات OSM أو حدود إدارية لتحديد نطاق الارتفاعات.", file=sys.stderr)
        return 2
    tile_keys_sorted = sorted(tile_keys)
    land_union = unary_union(land_geometries) if land_geometries else None
    out_path.mkdir(parents=True, exist_ok=True)
    # لا تترك قطاعات قديمة من استيراد سابق بتغطية أو دقة مختلفة.
    for stale in out_path.glob("*.bin"):
        stale.unlink()
    if (out_path.parent / "terrain_manifest.json").exists():
        (out_path.parent / "terrain_manifest.json").unlink()
    step = args.tile_size / float(args.samples - 1)
    records = []
    with rasterio.open(source_path) as src:
        if src.crs is None:
            print("ملف الارتفاعات لا يحتوي على CRS معروف.", file=sys.stderr)
            return 2
        bounds = transform_bounds(src.crs, LOCAL_CRS, *src.bounds, densify_pts=41)
        min_ix = math.floor(bounds[0] / args.tile_size)
        max_ix = math.floor(bounds[2] / args.tile_size)
        min_iz = math.floor(bounds[1] / args.tile_size)
        max_iz = math.floor(bounds[3] / args.tile_size)
        for index, (ix, iz) in enumerate(tile_keys_sorted, start=1):
            if ix < min_ix or ix > max_ix or iz < min_iz or iz > max_iz:
                continue
            transform = from_origin(ix * args.tile_size, (iz + 1) * args.tile_size, step, step)
            dst = np.full((args.samples, args.samples), np.nan, dtype=np.float32)
            reproject(
                source=rasterio.band(src, 1),
                destination=dst,
                src_transform=src.transform,
                src_crs=src.crs,
                src_nodata=src.nodata,
                dst_transform=transform,
                dst_crs=LOCAL_CRS,
                dst_nodata=np.nan,
                resampling=Resampling.bilinear,
                num_threads=2,
            )
            valid = np.isfinite(dst)
            if not valid.any():
                continue
            valid_ratio = float(valid.mean())
            if valid_ratio < 0.90:
                print(f"تحذير: تغطية DEM للقطاع {ix}_{iz} هي {valid_ratio:.1%}")
            # ملء الفجوات الصغيرة بالاستيفاء؛ ما يقع خارج اليابسة يتحول إلى مستوى البحر.
            filled = fillnodata(dst.astype(np.float32), mask=valid.astype(np.uint8), max_search_distance=12, smoothing_iterations=0)
            missing = ~valid
            inside_land = None
            if land_union is not None:
                # قناع اليابسة شبكة خلايا؛ نأخذ مركز كل خلية بما يطابق فهرسة المحرك.
                mask_step = args.tile_size / float(args.samples)
                x_values = ix * args.tile_size + (np.arange(args.samples, dtype=np.float64) + 0.5) * mask_step
                y_values = (iz + 1) * args.tile_size - (np.arange(args.samples, dtype=np.float64) + 0.5) * mask_step
                grid_x, grid_y = np.meshgrid(x_values, y_values)
                inside_land = contains_xy(land_union, grid_x, grid_y)
                remaining_land_gaps = missing & inside_land
                if remaining_land_gaps.any():
                    land_valid = valid & inside_land
                    fill_value = float(np.nanmedian(dst[land_valid])) if land_valid.any() else float(np.nanmedian(dst[valid]))
                    filled[remaining_land_gaps] = fill_value
                filled[missing & ~inside_land] = 0.0
            else:
                filled[missing] = float(np.nanmedian(dst[valid]))
            dst = np.clip(filled, -500.0, 6053.5)
            # uint16 بدقة 0.1 متر مع إزاحة +500 متر: يقلل حجم الارتفاعات للنصف.
            packed = np.rint((dst + 500.0) * 10.0).clip(0, 65535).astype("<u2")
            key = f"{ix}_{iz}"
            packed.tofile(out_path / f"{key}.bin")
            record = {"tile": key, "width": args.samples, "depth": args.samples, "step_m": round(step, 4), "valid_ratio": round(valid_ratio, 4), "height_min_m": round(float(dst.min()), 1), "height_max_m": round(float(dst.max()), 1), "format": "uint16_decimeter_offset_minus_500m"}
            if inside_land is not None:
                land_mask_file = f"land_{key}.bin"
                inside_land.astype(np.uint8).tofile(out_path / land_mask_file)
                record["land_mask_file"] = land_mask_file
            records.append(record)
            if index % 100 == 0:
                print(f"Processed {index}/{len(tile_keys_sorted)} terrain tiles")
    source_manifest_path = source_path.with_suffix(source_path.suffix + ".manifest.json")
    source_metadata = {}
    if source_manifest_path.is_file():
        try:
            source_metadata = json.loads(source_manifest_path.read_text(encoding="utf-8"))
        except Exception as exc:
            print(f"Warning: DEM source manifest could not be read: {exc}", file=sys.stderr)
    source_tiles = source_metadata.get("tiles", []) if isinstance(source_metadata, dict) else []
    source_resolutions: dict[str, int] = {}
    if isinstance(source_tiles, list):
        for tile in source_tiles:
            if isinstance(tile, dict):
                resolution = str(tile.get("resolution", "unknown"))
                source_resolutions[resolution] = source_resolutions.get(resolution, 0) + 1
    manifest = {
        "schema_version": 1,
        "dataset": str(source_metadata.get("dataset", "Copernicus DEM regional mosaic")),
        "license": str(source_metadata.get("license", "Copernicus DEM data license; verify source terms")),
        "source_url": str(source_metadata.get("source_buckets", {}).get("GLO30", "https://spacedata.copernicus.eu/collections/copernicus-digital-elevation-model")),
        "source_tiles_by_resolution": source_resolutions,
        "source_missing_tiles": source_metadata.get("missing_tiles", []),
        "projection": "AEQD_Sanaa_15.3694_44.1910_R6371008.8",
        "tile_size_m": args.tile_size,
        "samples_per_side": args.samples,
        "height_encoding": "uint16 little-endian; elevation_m = value / 10 - 500",
        "coverage_source": "administrative polygons" if args.admin_geojson else "OSM mapped feature tiles only",
        "sea_level_m": 0.0,
        "land_mask": "ADM2 administrative polygons; DEM nodata outside the polygons is set to sea level" if land_union is not None else "not applied",
        "land_mask_files": bool(land_union is not None and records and all(record.get("land_mask_file") for record in records)),
        "land_mask_encoding": "uint8 row-major; 1=inside a district land polygon, 0=outside; samples share the terrain tile grid",
        "records": records,
        "limitations": ["GLO-30 is a 30 m digital surface model, not a survey-grade ground model.", "Building and vegetation heights may appear in the DEM surface.", "Small DEM nodata gaps on land are interpolated; remaining nodata outside the administrative polygons is set to sea level.", "When --admin-geojson is omitted, only tiles with OSM feature records receive terrain."],
    }
    (out_path.parent / "terrain_manifest.json").write_text(json.dumps(manifest, ensure_ascii=False, indent=2), encoding="utf-8")
    print(f"Wrote {len(records)} DEM tiles to {out_path}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
