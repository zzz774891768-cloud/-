#!/usr/bin/env python3
"""Download public Copernicus DEM tiles for a WGS84 region and mosaic them."""
from __future__ import annotations
import argparse
import json
import math
import sys
import time
import urllib.error
import urllib.request
import xml.etree.ElementTree as ET
from pathlib import Path

import rasterio
from shapely.geometry import box, shape
from shapely.ops import unary_union

DEFAULT_BBOX = (41.50, 11.50, 55.00, 19.50)
USER_AGENT = "RashidiYemenLiveWorld/8.0.53 (Copernicus DEM tile importer)"
BASES = {
    "GLO30": "https://copernicus-dem-30m.s3.amazonaws.com/",
    "GLO90": "https://copernicus-dem-90m.s3.amazonaws.com/",
}


def coordinate_token(value: int, positive: str, negative: str, width: int) -> str:
    return (positive if value >= 0 else negative) + f"{abs(value):0{width}d}_00"


def tile_stem(resolution: str, latitude: int, longitude: int) -> str:
    arc_seconds = "10" if resolution == "GLO30" else "30"
    return "Copernicus_DSM_COG_%s_%s_%s_DEM" % (
        arc_seconds,
        coordinate_token(latitude, "N", "S", 2),
        coordinate_token(longitude, "E", "W", 3),
    )


def download_tile(resolution: str, latitude: int, longitude: int, directory: Path) -> Path:
    stem = tile_stem(resolution, latitude, longitude)
    destination = directory / f"{stem}.tif"
    if destination.is_file() and destination.stat().st_size > 1024:
        with rasterio.open(destination) as check:
            if check.crs is not None:
                return destination
        destination.unlink(missing_ok=True)
    url = BASES[resolution] + stem + "/" + stem + ".tif"
    request = urllib.request.Request(url, headers={"User-Agent": USER_AGENT})
    partial = destination.with_suffix(".tif.part")
    last_error: Exception | None = None
    for attempt in range(3):
        try:
            with urllib.request.urlopen(request, timeout=240) as response, partial.open("wb") as output:
                if response.status != 200:
                    raise RuntimeError(f"HTTP {response.status}")
                while True:
                    block = response.read(1024 * 1024)
                    if not block:
                        break
                    output.write(block)
            if partial.stat().st_size < 1024:
                raise RuntimeError("downloaded object is too small to be a GeoTIFF")
            with rasterio.open(partial) as check:
                if check.crs is None or check.count < 1:
                    raise RuntimeError("downloaded GeoTIFF has no CRS or raster bands")
            partial.replace(destination)
            return destination
        except Exception as exc:
            last_error = exc
            partial.unlink(missing_ok=True)
            if attempt < 2:
                time.sleep(2 ** attempt)
    raise RuntimeError(f"{resolution} tile {latitude},{longitude} unavailable: {last_error}")


def _load_admin_union(path: Path):
    document = json.loads(path.read_text(encoding="utf-8"))
    features = document.get("features", [])
    geometries = [shape(feature["geometry"]) for feature in features if isinstance(feature, dict) and feature.get("geometry")]
    if not geometries:
        raise ValueError("ADM2 GeoJSON contains no valid geometry for DEM coverage selection")
    return unary_union([geom if geom.is_valid else geom.buffer(0) for geom in geometries])


def _build_sparse_vrt(
    output_path: Path,
    sources: list[Path],
    tile_dir: Path,
    clip_bounds: tuple[float, float, float, float] | None = None,
) -> tuple[float, float, tuple[float, float, float, float]]:
    """Create a bbox-clipped VRT without allocating a country-sized raster mosaic."""
    datasets = [rasterio.open(path) for path in sources]
    try:
        if any(ds.crs is None or ds.count < 1 for ds in datasets):
            raise ValueError("A Copernicus source tile has no CRS or raster band")
        if any(ds.crs != datasets[0].crs for ds in datasets):
            raise ValueError("Copernicus tiles use different coordinate systems")
        if datasets[0].crs.to_epsg() != 4326:
            raise ValueError("Copernicus source tiles must use EPSG:4326 for one-degree tile indexing")
        source_west = min(float(ds.bounds.left) for ds in datasets)
        source_south = min(float(ds.bounds.bottom) for ds in datasets)
        source_east = max(float(ds.bounds.right) for ds in datasets)
        source_north = max(float(ds.bounds.top) for ds in datasets)
        if clip_bounds is None:
            west, south, east, north = source_west, source_south, source_east, source_north
        else:
            clip_west, clip_south, clip_east, clip_north = clip_bounds
            west = max(source_west, clip_west)
            south = max(source_south, clip_south)
            east = min(source_east, clip_east)
            north = min(source_north, clip_north)
        if not (west < east and south < north):
            raise ValueError("Requested DEM bbox does not intersect downloaded Copernicus tiles")
        # Prefer the coarsest source resolution so a small number of GLO30 fallback
        # tiles do not force a 30 m national raster when GLO90 is the main source.
        xres = max(abs(float(ds.transform.a)) for ds in datasets)
        yres = max(abs(float(ds.transform.e)) for ds in datasets)
        width = int(math.ceil((east - west) / xres - 1e-9))
        height = int(math.ceil((north - south) / yres - 1e-9))
        if width <= 0 or height <= 0:
            raise ValueError("Invalid VRT extent")
        root = ET.Element("VRTDataset", rasterXSize=str(width), rasterYSize=str(height))
        srs = ET.SubElement(root, "SRS")
        srs.text = datasets[0].crs.to_wkt()
        geo = ET.SubElement(root, "GeoTransform")
        geo.text = f"{west:.15g}, {xres:.15g}, 0, {north:.15g}, 0, {-yres:.15g}"
        band = ET.SubElement(root, "VRTRasterBand", dataType="Float32", band="1")
        band.set("subClass", "VRTSourcedRasterBand")
        nodata = datasets[0].nodata
        if nodata is not None:
            ET.SubElement(band, "NoDataValue").text = str(nodata)
        for dataset, src_path in zip(datasets, sources):
            bounds = dataset.bounds
            inter_w = max(float(bounds.left), west)
            inter_s = max(float(bounds.bottom), south)
            inter_e = min(float(bounds.right), east)
            inter_n = min(float(bounds.top), north)
            if not (inter_w < inter_e and inter_s < inter_n):
                continue
            src_xres = abs(float(dataset.transform.a))
            src_yres = abs(float(dataset.transform.e))
            src_xoff = max(0, int(math.floor((inter_w - float(bounds.left)) / src_xres + 1e-7)))
            src_yoff = max(0, int(math.floor((float(bounds.top) - inter_n) / src_yres + 1e-7)))
            src_xsize = min(dataset.width - src_xoff, int(math.ceil((inter_e - inter_w) / src_xres - 1e-7)))
            src_ysize = min(dataset.height - src_yoff, int(math.ceil((inter_n - inter_s) / src_yres - 1e-7)))
            dst_xoff = max(0, int(math.floor((inter_w - west) / xres + 1e-7)))
            dst_yoff = max(0, int(math.floor((north - inter_n) / yres + 1e-7)))
            dst_xsize = min(width - dst_xoff, int(math.ceil((inter_e - inter_w) / xres - 1e-7)))
            dst_ysize = min(height - dst_yoff, int(math.ceil((inter_n - inter_s) / yres - 1e-7)))
            if min(src_xsize, src_ysize, dst_xsize, dst_ysize) <= 0:
                continue
            source = ET.SubElement(band, "SimpleSource")
            filename = ET.SubElement(source, "SourceFilename", relativeToVRT="1")
            filename.text = Path(__import__("os").path.relpath(src_path.resolve(), output_path.parent.resolve())).as_posix()
            ET.SubElement(source, "SourceBand").text = "1"
            ET.SubElement(source, "SrcRect", xOff=str(src_xoff), yOff=str(src_yoff), xSize=str(src_xsize), ySize=str(src_ysize))
            ET.SubElement(source, "DstRect", xOff=str(dst_xoff), yOff=str(dst_yoff), xSize=str(dst_xsize), ySize=str(dst_ysize))
        if not list(band):
            raise ValueError("No source pixels overlap the requested VRT bbox")
        ET.indent(root, space="  ")
        output_path.write_bytes(ET.tostring(root, encoding="utf-8", xml_declaration=True))
        return xres, yres, (west, south, east, north)
    finally:
        for dataset in datasets:
            dataset.close()


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--bbox", default=",".join(str(value) for value in DEFAULT_BBOX), help="west,south,east,north in WGS84")
    parser.add_argument("--tile-dir", default="tools/source_data/copernicus_tiles")
    parser.add_argument("--output", default="tools/source_data/yemen_region_dem.vrt")
    parser.add_argument("--admin-geojson", default="", help="حدود المديريات؛ تمنع تنزيل بلاطات DEM البحرية التي لا تتقاطع مع اليابسة")
    parser.add_argument("--prefer-glo90", action="store_true", help="استخدم GLO90 أولاً لتقليل حجم نموذج ارتفاعات اليمن الكامل")
    args = parser.parse_args()
    try:
        bbox = tuple(float(value.strip()) for value in args.bbox.split(","))
        if len(bbox) != 4:
            raise ValueError("bbox requires west,south,east,north")
        west, south, east, north = bbox
        if not (-180 <= west < east <= 180 and -90 <= south < north <= 90):
            raise ValueError("bbox coordinates out of range")
    except Exception as exc:
        print(f"Invalid bbox: {exc}", file=sys.stderr)
        return 2

    tile_dir = Path(args.tile_dir)
    tile_dir.mkdir(parents=True, exist_ok=True)
    output_path = Path(args.output)
    output_path.parent.mkdir(parents=True, exist_ok=True)
    first_lon, last_lon = math.floor(west), math.ceil(east) - 1
    first_lat, last_lat = math.floor(south), math.ceil(north) - 1
    admin_union = None
    if args.admin_geojson:
        admin_path = Path(args.admin_geojson)
        if not admin_path.is_file():
            print(f"ADM2 GeoJSON not found: {admin_path}", file=sys.stderr)
            return 2
        try:
            admin_union = _load_admin_union(admin_path)
        except Exception as exc:
            print(f"Cannot load ADM2 coverage geometry: {exc}", file=sys.stderr)
            return 2
    sources: list[Path] = []
    tile_records: list[dict[str, object]] = []
    missing: list[dict[str, object]] = []

    skipped_ocean_tiles: list[dict[str, int]] = []
    resolution_order = ("GLO90", "GLO30") if args.prefer_glo90 else ("GLO30", "GLO90")
    for latitude in range(first_lat, last_lat + 1):
        for longitude in range(first_lon, last_lon + 1):
            if admin_union is not None and not admin_union.intersects(box(longitude, latitude, longitude + 1, latitude + 1)):
                skipped_ocean_tiles.append({"latitude": latitude, "longitude": longitude})
                continue
            selected_resolution = ""
            selected_path: Path | None = None
            for resolution in resolution_order:
                try:
                    selected_path = download_tile(resolution, latitude, longitude, tile_dir)
                    selected_resolution = resolution
                    break
                except Exception as exc:
                    print(f"Fallback: {exc}", file=sys.stderr)
            if selected_path is None:
                missing.append({"latitude": latitude, "longitude": longitude})
                continue
            sources.append(selected_path)
            tile_records.append({"latitude": latitude, "longitude": longitude, "resolution": selected_resolution, "file": selected_path.name})
            print(f"DEM tile ready: {selected_path.name} ({selected_resolution})")

    if missing:
        print(
            "Copernicus DEM is incomplete for the selected region; missing one-degree tiles: "
            + ", ".join(f"{item['latitude']},{item['longitude']}" for item in missing),
            file=sys.stderr,
        )
        return 2
    if not sources:
        print("No Copernicus DEM tile could be downloaded; no terrain output written.", file=sys.stderr)
        return 2
    try:
        xres, yres, mosaic_bounds = _build_sparse_vrt(output_path, sources, tile_dir, bbox)
        manifest = {
            "dataset": "Copernicus DEM GLO-30/GLO-90 sparse virtual mosaic",
            "bbox_wgs84": list(bbox),
            "mosaic_bounds_wgs84": list(mosaic_bounds),
            "source_buckets": BASES,
            "license": "Copernicus DEM data license",
            "tiles": tile_records,
            "missing_tiles": missing,
            "skipped_ocean_tiles": skipped_ocean_tiles,
            "output_pixel_size_degrees": [xres, yres],
            "mosaic_path": str(output_path),
            "mosaic_bytes": output_path.stat().st_size,
            "storage": "Sparse GDAL VRT referencing downloaded one-degree GeoTIFF tiles; no full-country raster allocation.",
            "notes": [
                "GLO-90 is preferred for full-Yemen builds to control memory and package size; GLO-30 remains a fallback.",
                "The downstream 112-sample national terrain grid is a wide-area game LOD, not survey-grade road elevation.",
                "Copernicus DEM is a digital surface model, not a ground-only survey or optical satellite image."
            ],
        }
        output_path.with_suffix(output_path.suffix + ".manifest.json").write_text(
            json.dumps(manifest, ensure_ascii=False, indent=2), encoding="utf-8"
        )
        print(json.dumps(manifest, ensure_ascii=False, indent=2))
        return 0
    except Exception as exc:
        output_path.unlink(missing_ok=True)
        print(f"DEM VRT creation failed: {exc}", file=sys.stderr)
        return 2


if __name__ == "__main__":
    raise SystemExit(main())
