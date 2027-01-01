```python
#!/usr/bin/env python3
"""فحص ملفات عالم اليمن المستوردة قبل فتحها في Godot."""
from __future__ import annotations
import argparse
import json
import math
import sys
from pathlib import Path


def _load(path: Path) -> dict:
    value = json.loads(path.read_text(encoding="utf-8"))
    if not isinstance(value, dict):
        raise ValueError(f"JSON root must be an object: {path}")
    return value


def _check_local_points(items: list, label: str, errors: list[str], minimum: int) -> None:
    for index, item in enumerate(items):
        if not isinstance(item, dict):
            errors.append(f"{label}[{index}] is not an object")
            continue
        points = item.get("points", [])
        if not isinstance(points, list) or len(points) < minimum:
            errors.append(f"{label}[{index}] has too few points")
            continue
        for point_index, point in enumerate(points):
            if not isinstance(point, list) or len(point) < 2:
                errors.append(f"{label}[{index}].points[{point_index}] is malformed")
                continue
            x, y = float(point[0]), float(point[1])
            if not math.isfinite(x) or not math.isfinite(y) or x < -0.2 or x > 1000.2 or y < -0.2 or y > 1000.2:
                errors.append(f"{label}[{index}] has a point outside the 1 km tile")
                break


def validate(root: Path) -> tuple[list[str], dict[str, int]]:
    errors: list[str] = []
    counts = {"osm_tiles": 0, "roads": 0, "waterways": 0, "buildings": 0, "land_areas": 0, "pois": 0, "settlements": 0, "boundary_tiles": 0, "dem_tiles": 0, "dem_land_masks": 0}
    manifest_path = root / "world_manifest.json"
    if not manifest_path.is_file():
        return [f"Missing OSM manifest: {manifest_path}"], counts
    try:
        manifest = _load(manifest_path)
    except Exception as exc:
        return [f"Cannot read OSM manifest: {exc}"], counts
    if int(manifest.get("schema_version", 0)) not in (1, 2) or abs(float(manifest.get("tile_size_m", 0)) - 1000.0) > 0.01:
        errors.append("OSM manifest schema/tile size is incompatible (expected schema 1 or 2 and 1000 m)")
    index_path = root / str(manifest.get("tile_index_file", "tile_index.txt"))
    if not index_path.is_file():
        errors.append("Missing OSM tile index")
    else:
        keys = [line.strip() for line in index_path.read_text(encoding="utf-8").splitlines() if line.strip()]
        if len(keys) != len(set(keys)):
            errors.append("OSM tile index contains duplicate keys")
        for key in keys:
            path = root / "tiles" / f"{key}.json"
            if not path.is_file():
                errors.append(f"Missing OSM tile: {key}")
                continue
            try:
                data = _load(path)
                if int(data.get("schema_version", 0)) not in (1, 2):
                    errors.append(f"Unsupported OSM tile schema: {key}")
                    continue
                for feature_key, minimum in (("roads", 2), ("waterways", 2), ("buildings", 3), ("land_areas", 3)):
                    values = data.get(feature_key, [])
                    if not isinstance(values, list):
                        errors.append(f"{key}.{feature_key} is not an array")
                        continue
                    _check_local_points(values, f"{key}.{feature_key}", errors, minimum)
                    counts[feature_key] += len(values)
                pois = data.get("pois", [])
                if not isinstance(pois, list):
                    errors.append(f"{key}.pois is not an array")
                else:
                    for poi in pois:
                        if not isinstance(poi, dict) or not math.isfinite(float(poi.get("x", float("nan")))) or not math.isfinite(float(poi.get("y", float("nan")))):
                            errors.append(f"{key} contains malformed POI coordinates")
                            break
                        if not (-0.2 <= float(poi["x"]) <= 1000.2 and -0.2 <= float(poi["y"]) <= 1000.2):
                            errors.append(f"{key} contains POI outside its 1 km tile")
                            break
                    counts["pois"] += len(pois)
                counts["osm_tiles"] += 1
            except Exception as exc:
                errors.append(f"Cannot validate OSM tile {key}: {exc}")

    place_path = root / "place_index.json"
    if place_path.is_file():
        try:
            index = _load(place_path)
            places = index.get("places", [])
            if not isinstance(places, list) or int(index.get("count", -1)) != len(places):
                errors.append("Settlement search index count mismatch")
            else:
                seen = set()
                for place in places:
                    if not isinstance(place, dict):
                        errors.append("Settlement entry is not an object")
                        continue
                    pid, name = str(place.get("id", "")), str(place.get("name", "")).strip()
                    lat, lon = float(place.get("lat", float("nan"))), float(place.get("lon", float("nan")))
                    if not pid or not name or pid in seen or not math.isfinite(lat) or not math.isfinite(lon):
                        errors.append("Settlement entry has missing/duplicate identity or invalid coordinates")
                        break
                    seen.add(pid)
                counts["settlements"] = len(places)
        except Exception as exc:
            errors.append(f"Cannot validate settlement index: {exc}")

    boundary_dir = root / "boundaries"
    if boundary_dir.is_dir():
        for path in boundary_dir.glob("*.json"):
            try:
                data = _load(path)
                boundaries = data.get("boundaries", [])
                if int(data.get("schema_version", 0)) != 1 or not isinstance(boundaries, list):
                    errors.append(f"Invalid boundary tile: {path.name}")
                    continue
                _check_local_points(boundaries, f"boundary.{path.stem}", errors, 2)
                counts["boundary_tiles"] += 1
            except Exception as exc:
                errors.append(f"Cannot validate boundary tile {path.name}: {exc}")

    terrain_manifest_path = root / "terrain_manifest.json"
    if terrain_manifest_path.is_file():
        try:
            terrain = _load(terrain_manifest_path)
            tile_size = float(terrain.get("tile_size_m", 0))
            samples = int(terrain.get("samples_per_side", 0))
            if abs(tile_size - 10000.0) > 0.01 or samples not in (112, 334):
                errors.append("DEM manifest incompatible: expected 10000 m tiles and 112 (national LOD) or 334 (regional LOD) samples")
            for record in terrain.get("records", []):
                key = str(record.get("tile", ""))
                path = root / "terrain" / f"{key}.bin"
                expected = int(record.get("width", 0)) * int(record.get("depth", 0)) * 2
                if not path.is_file() or path.stat().st_size != expected or expected != samples * samples * 2:
                    errors.append(f"Missing or malformed DEM tile: {key}")
                    continue
                counts["dem_tiles"] += 1
                mask_name = str(record.get("land_mask_file", ""))
                if terrain.get("land_mask_files", False):
                    if not mask_name or Path(mask_name).name != mask_name:
                        errors.append(f"Missing or unsafe land mask filename: {key}")
                    else:
                        mask_path = root / "terrain" / mask_name
                        if not mask_path.is_file() or mask_path.stat().st_size != samples * samples:
                            errors.append(f"Missing or malformed DEM land mask: {key}")
                        else:
                            counts["dem_land_masks"] += 1
        except Exception as exc:
            errors.append(f"Cannot validate DEM manifest: {exc}")
    return errors, counts


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--root", default="data/world", help="مجلد العالم المستورد")
    args = parser.parse_args()
    errors, counts = validate(Path(args.root))
    print(json.dumps(counts, ensure_ascii=False, indent=2))
    if errors:
        for error in errors[:200]:
            print("ERROR: " + error, file=sys.stderr)
        if len(errors) > 200:
            print(f"... and {len(errors) - 200} more errors", file=sys.stderr)
        return 1
    print("YEMEN WORLD DATA: VALID")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
```
