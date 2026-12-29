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
from pathlib import Path

import rasterio
from rasterio.merge import merge

DEFAULT_BBOX = (42.20, 13.40, 45.10, 16.25)
USER_AGENT = "RashidiYemenExplorer/8.0.34 (Copernicus DEM tile importer)"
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


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--bbox", default=",".join(str(value) for value in DEFAULT_BBOX), help="west,south,east,north in WGS84")
    parser.add_argument("--tile-dir", default="tools/source_data/copernicus_tiles")
    parser.add_argument("--output", default="tools/source_data/yemen_region_dem.tif")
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
    sources: list[Path] = []
    tile_records: list[dict[str, object]] = []
    missing: list[dict[str, object]] = []

    for latitude in range(first_lat, last_lat + 1):
        for longitude in range(first_lon, last_lon + 1):
            selected_resolution = ""
            selected_path: Path | None = None
            for resolution in ("GLO30", "GLO90"):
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
        datasets = [rasterio.open(path) for path in sources]
        try:
            # Use the finest source pixel size present. GLO-90 fallbacks are
            # resampled to this output grid but are never described as 30 m data.
            finest_x = min(abs(float(dataset.transform.a)) for dataset in datasets)
            finest_y = min(abs(float(dataset.transform.e)) for dataset in datasets)
            mosaic, transform = merge(
                datasets,
                bounds=(west, south, east, north),
                res=(finest_x, finest_y),
                resampling=rasterio.enums.Resampling.bilinear,
            )
            profile = datasets[0].profile.copy()
            output_dtype = str(profile.get("dtype", "int16"))
            predictor = 3 if output_dtype.startswith("float") else 2
            profile.update(
                driver="GTiff",
                height=mosaic.shape[1],
                width=mosaic.shape[2],
                transform=transform,
                compress="DEFLATE",
                predictor=predictor,
                tiled=True,
                blockxsize=512,
                blockysize=512,
                BIGTIFF="IF_SAFER",
            )
            with rasterio.open(output_path, "w", **profile) as destination:
                destination.write(mosaic)
        finally:
            for dataset in datasets:
                dataset.close()
        manifest = {
            "dataset": "Copernicus DEM GLO-30 Public with GLO-90 fallback",
            "bbox_wgs84": list(bbox),
            "source_buckets": BASES,
            "license": "Copernicus DEM data license",
            "tiles": tile_records,
            "missing_tiles": missing,
            "output_pixel_size_degrees": [finest_x, finest_y],
            "mosaic_path": str(output_path),
            "mosaic_bytes": output_path.stat().st_size,
            "notes": [
                "GLO-30 Public tiles are used where available; GLO-90 is a lower-resolution fallback.",
                "The downstream 30 m sampling grid does not create new source detail when a GLO-90 tile is used.",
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
        print(f"DEM mosaic failed: {exc}", file=sys.stderr)
        return 2


if __name__ == "__main__":
    raise SystemExit(main())
