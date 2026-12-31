#!/usr/bin/env python3
"""تحويل طرق ومباني ونقاط خدمة OSM إلى قطاعات محلية جاهزة للبناء ثلاثي الأبعاد في Godot."""
from __future__ import annotations
import argparse
import hashlib
import json
import math
import re
import sys
import sqlite3
from pathlib import Path
from typing import Any

import osmium as osm
from pyproj import CRS, Transformer
from shapely.geometry import LineString, Point, Polygon, box
from shapely.geometry.base import BaseGeometry
from shapely.ops import transform as shapely_transform

ORIGIN_LAT = 15.3694
ORIGIN_LON = 44.1910
EARTH_RADIUS_M = 6371008.8
LOCAL_CRS = CRS.from_proj4(
    f"+proj=aeqd +lat_0={ORIGIN_LAT} +lon_0={ORIGIN_LON} "
    f"+R={EARTH_RADIUS_M} +units=m +no_defs +type=crs"
)
PROJECT = Transformer.from_crs("EPSG:4326", LOCAL_CRS, always_xy=True)
PROJECT_INVERSE = Transformer.from_crs(LOCAL_CRS, "EPSG:4326", always_xy=True)
HIGHWAY_WIDTHS = {
    "motorway": 14.0, "motorway_link": 8.0, "trunk": 12.0, "trunk_link": 8.0,
    "primary": 10.0, "primary_link": 7.0, "secondary": 8.0, "secondary_link": 6.0,
    "tertiary": 7.0, "tertiary_link": 5.5, "residential": 5.5, "living_street": 4.5,
    "unclassified": 4.5, "service": 3.6, "track": 3.2, "road": 5.0,
    "path": 1.7, "footway": 1.6, "pedestrian": 2.2, "steps": 1.4,
    "cycleway": 2.0, "bridleway": 1.8,
}
POI_KEYS = ("place", "amenity", "shop", "tourism", "historic", "leisure", "natural", "man_made", "public_transport", "landuse", "office", "craft", "industrial", "healthcare", "education", "emergency", "railway", "aeroway", "waterway", "power")
DEFAULT_TARGET_BBOX = (41.50, 11.50, 55.00, 19.50)  # غرب/جنوب/شرق/شمال؛ اليمن وسقطرى
MAP_ROAD_TILE_DEGREES = 1.0


def region_style(lat: float, lon: float) -> str:
    if 15.25 <= lat <= 15.48 and 44.05 <= lon <= 44.31:
        return "sanaani_tower"
    if lon >= 52.0 and 11.8 <= lat <= 13.6:
        return "socotra_stone"
    if 47.3 <= lon <= 50.2 and 14.2 <= lat <= 17.2:
        return "hadrami_mud"
    if lon <= 43.8 and 13.0 <= lat <= 16.7:
        return "tihami_coastal"
    if 42.8 <= lon <= 45.4 and 13.0 <= lat <= 17.2:
        return "mountain_stone"
    if lat <= 15.0 and lon >= 44.5:
        return "southern_coastal"
    if lon >= 45.0:
        return "desert_mud"
    return "central_stone"


def _safe_height(tags: dict[str, str], osm_id: str) -> tuple[float, int]:
    height = 0.0
    raw_height = tags.get("height", "")
    if raw_height:
        match = re.search(r"[-+]?[0-9]*\.?[0-9]+", raw_height.replace(",", "."))
        if match:
            height = float(match.group(0))
    levels = 0
    try:
        levels = int(float(tags.get("building:levels", "0").replace(",", ".")))
    except (ValueError, TypeError):
        levels = 0
    if height <= 0 and levels > 0:
        height = levels * 3.15
    if height <= 0:
        # تقدير بصري عند غياب بيانات الارتفاع، وليس قياسًا ميدانيًا.
        style_hint = tags.get("building", "")
        if style_hint in {"church", "mosque", "cathedral", "hospital", "school"}:
            height = 8.0
        else:
            height = 5.5 + (int(hashlib.sha1(str(osm_id).encode()).hexdigest()[:4], 16) % 5) * 1.05
    height = min(48.0, max(2.8, height))
    levels = max(1, min(16, levels if levels > 0 else int(round(height / 3.0))))
    return round(height, 1), levels




def _safe_road_width(tags: dict[str, str], highway: str) -> float:
    """Prefer mapped width, then lane count, then conservative road-class defaults."""
    raw_width = str(tags.get("width", "")).strip().lower()
    if raw_width:
        match = re.search(r"[0-9]+(?:\.[0-9]+)?", raw_width)
        if match:
            width = float(match.group(0))
            if "ft" in raw_width or "feet" in raw_width or "'" in raw_width:
                width *= 0.3048
            if 1.2 <= width <= 30.0:
                return round(width, 2)
    raw_lanes = str(tags.get("lanes", "")).split(";")[0].strip()
    try:
        lanes = int(float(raw_lanes))
    except (ValueError, TypeError):
        lanes = 0
    if 1 <= lanes <= 8:
        lane_width = 3.25 if highway in {"motorway", "trunk", "primary", "secondary", "tertiary"} else 2.9
        return round(min(30.0, max(1.2, lanes * lane_width + 0.5)), 2)
    return HIGHWAY_WIDTHS.get(highway, 4.0)


def _safe_waterway_width(tags: dict[str, str], waterway: str) -> float:
    raw_width = str(tags.get("width", "")).strip().lower()
    if raw_width:
        match = re.search(r"[0-9]+(?:\.[0-9]+)?", raw_width)
        if match:
            width = float(match.group(0))
            if "ft" in raw_width or "feet" in raw_width or "'" in raw_width:
                width *= 0.3048
            if 0.3 <= width <= 80.0:
                return round(width, 2)
    defaults = {"river": 9.0, "canal": 4.0, "stream": 1.6, "drain": 1.2, "ditch": 0.8, "wadi": 2.0, "tidal_channel": 3.0}
    return defaults.get(waterway, 1.8)


def _safe_road_speed_mps(tags: dict[str, str], highway: str) -> float:
    """Convert an OSM maxspeed tag to metres/second; fallback is a class-based estimate."""
    raw_speed = str(tags.get("maxspeed", "")).strip().lower()
    match = re.search(r"[0-9]+(?:\.[0-9]+)?", raw_speed)
    if match:
        speed = float(match.group(0))
        if "mph" in raw_speed or "m.p.h" in raw_speed:
            speed *= 0.44704
        elif "knots" in raw_speed or "knot" in raw_speed:
            speed *= 0.514444
        else:
            speed /= 3.6
        if 2.0 <= speed <= 35.0:
            return round(speed, 3)
    defaults = {
        "motorway": 27.8, "trunk": 22.2, "primary": 16.7,
        "secondary": 13.9, "tertiary": 11.1,
        "residential": 8.3, "unclassified": 8.3,
        "living_street": 5.6, "service": 5.6,
        "track": 4.2, "road": 8.3, "path": 3.0,
    }
    return defaults.get(highway, 6.0)


def _tag_dict(tags: Any) -> dict[str, str]:
    # PyOsmium TagList yields Tag objects (with .k/.v); retain tuple support for test adapters.
    result: dict[str, str] = {}
    for tag in tags:
        if hasattr(tag, "k") and hasattr(tag, "v"):
            result[str(tag.k)] = str(tag.v)
        else:
            key, value = tag
            result[str(key)] = str(value)
    return result


def _line_parts(geom: BaseGeometry) -> list[LineString]:
    if geom.is_empty:
        return []
    if geom.geom_type == "LineString":
        return [geom] if len(geom.coords) >= 2 else []
    if geom.geom_type == "MultiLineString":
        return [g for g in geom.geoms if len(g.coords) >= 2]
    if geom.geom_type == "GeometryCollection":
        out: list[LineString] = []
        for part in geom.geoms:
            out.extend(_line_parts(part))
        return out
    return []


def _polygon_parts(geom: BaseGeometry) -> list[Polygon]:
    if geom.is_empty:
        return []
    if geom.geom_type == "Polygon":
        return [geom] if len(geom.exterior.coords) >= 4 else []
    if geom.geom_type == "MultiPolygon":
        return [g for g in geom.geoms if len(g.exterior.coords) >= 4]
    if geom.geom_type == "GeometryCollection":
        out: list[Polygon] = []
        for part in geom.geoms:
            out.extend(_polygon_parts(part))
        return out
    return []


class TileStore:
    """مخزن وسيط على SQLite لتجنب الاحتفاظ بكل مباني وطرق اليمن في RAM."""

    def __init__(self, output: Path, tile_size: float, clip_geometry: BaseGeometry | None = None, region_bbox: tuple[float, float, float, float] | None = None):
        self.output = output
        self.output.mkdir(parents=True, exist_ok=True)
        self.tile_size = tile_size
        self.clip_geometry = clip_geometry
        self.region_bbox = region_bbox
        self.counts = {"roads": 0, "waterways": 0, "buildings": 0, "land_areas": 0, "pois": 0, "settlements": 0, "discarded": 0}
        self.settlements: dict[str, dict[str, Any]] = {}
        self.db_path = output / "_osm_import_staging.sqlite"
        # يبدأ الاستيراد من الصفر ولا يضم بقايا تشغيل انقطع سابقًا.
        for stale in (self.db_path, output / "_osm_import_staging.sqlite-journal", output / "_osm_import_staging.sqlite-wal", output / "_osm_import_staging.sqlite-shm"):
            if stale.exists():
                stale.unlink()
        tiles_dir = output / "tiles"
        if tiles_dir.exists():
            for old_tile in tiles_dir.glob("*.json"):
                old_tile.unlink()
        for stale in (output / "tile_index.txt", output / "world_manifest.json"):
            if stale.exists():
                stale.unlink()
        self.connection = sqlite3.connect(self.db_path)
        self.connection.execute("PRAGMA journal_mode=OFF")
        self.connection.execute("PRAGMA synchronous=OFF")
        self.connection.execute("PRAGMA temp_store=FILE")
        self.connection.execute("PRAGMA cache_size=-32768")
        self.connection.execute(
            "CREATE TABLE IF NOT EXISTS features (tile_x INTEGER NOT NULL, tile_z INTEGER NOT NULL, kind TEXT NOT NULL, payload TEXT NOT NULL)"
        )
        self.connection.execute("CREATE INDEX IF NOT EXISTS idx_features_tile ON features(tile_x, tile_z, kind)")
        self.pending = 0

    def _insert(self, ix: int, iz: int, kind: str, item: dict[str, Any]) -> None:
        self.connection.execute(
            "INSERT INTO features(tile_x, tile_z, kind, payload) VALUES (?, ?, ?, ?)",
            (ix, iz, kind, json.dumps(item, ensure_ascii=False, separators=(",", ":"))),
        )
        self.pending += 1
        if self.pending >= 5000:
            self.connection.commit()
            self.pending = 0

    def _tile_range(self, minx: float, miny: float, maxx: float, maxy: float):
        ix0 = math.floor(minx / self.tile_size)
        ix1 = math.floor((maxx - 1e-6) / self.tile_size)
        iz0 = math.floor(miny / self.tile_size)
        iz1 = math.floor((maxy - 1e-6) / self.tile_size)
        for ix in range(ix0, ix1 + 1):
            for iz in range(iz0, iz1 + 1):
                yield ix, iz

    def add_geometry(self, kind: str, osm_id: str, geom: BaseGeometry, props: dict[str, Any]) -> None:
        if self.clip_geometry is not None:
            try:
                geom = geom.intersection(self.clip_geometry)
            except Exception:
                self.counts["discarded"] += 1
                return
        if geom.is_empty:
            self.counts["discarded"] += 1
            return
        for ix, iz in self._tile_range(*geom.bounds):
            tile_box = box(ix * self.tile_size, iz * self.tile_size, (ix + 1) * self.tile_size, (iz + 1) * self.tile_size)
            clipped = geom.intersection(tile_box)
            for part in (_line_parts(clipped) if kind in {"roads", "waterways"} else _polygon_parts(clipped)):
                if kind in {"roads", "waterways"}:
                    pts = [[round(x - ix * self.tile_size, 1), round(y - iz * self.tile_size, 1)] for x, y in part.coords]
                    if len(pts) < 2:
                        continue
                    item = dict(props)
                    item.update({"id": str(osm_id), "points": pts})
                else:
                    # تُحفظ البصمة الخارجية؛ فتحات الأفنية الداخلية ليست ممثلة بعد.
                    pts = [[round(x - ix * self.tile_size, 1), round(y - iz * self.tile_size, 1)] for x, y in list(part.exterior.coords)[:-1]]
                    if len(pts) < 3:
                        continue
                    item = dict(props)
                    item.update({"id": str(osm_id), "points": pts})
                self._insert(ix, iz, kind, item)
                self.counts[kind] += 1

    def add_poi(self, lon: float, lat: float, props: dict[str, Any]) -> None:
        x, y = PROJECT.transform(lon, lat)
        if self.clip_geometry is not None and not self.clip_geometry.covers(Point(x, y)):
            return
        ix, iz = math.floor(x / self.tile_size), math.floor(y / self.tile_size)
        item = dict(props)
        item.update({"x": round(x - ix * self.tile_size, 1), "y": round(y - iz * self.tile_size, 1)})
        self._insert(ix, iz, "pois", item)
        self.counts["pois"] += 1
        # فهرس مستقل للمستوطنات المسماة، ليبحث اللاعب عن القرى والبلدات لا المديريات فقط.
        category = str(props.get("category", ""))
        name = str(props.get("name", "")).strip()
        osm_id = str(props.get("id", ""))
        if category.startswith("place:") and name and osm_id:
            self.settlements[osm_id] = {
                "id": osm_id,
                "name": name,
                "category": category,
                "lat": round(float(lat), 7),
                "lon": round(float(lon), 7),
                "x": round(float(x), 1),
                "y": round(float(y), 1),
                "style": str(props.get("style", "central_stone")),
            }

    def write(self) -> dict[str, Any]:
        tiles_dir = self.output / "tiles"
        tiles_dir.mkdir(parents=True, exist_ok=True)
        self.connection.commit()
        tile_count = 0
        index_path = self.output / "tile_index.txt"
        cursor = self.connection.execute(
            "SELECT tile_x, tile_z, kind, payload FROM features ORDER BY tile_x, tile_z, kind"
        )
        current_key: tuple[int, int] | None = None
        payload: dict[str, list[dict[str, Any]]] = {"roads": [], "waterways": [], "buildings": [], "land_areas": [], "pois": []}

        def flush_tile(key: tuple[int, int], tile_payload: dict[str, list[dict[str, Any]]]) -> None:
            data = {
                "schema_version": 1,
                "tile_size_m": self.tile_size,
                "tile_x": key[0],
                "tile_z": key[1],
                "projection": "AEQD_Sanaa_15.3694_44.1910_R6371008.8",
                "source": "OpenStreetMap contributors; Geofabrik public Yemen extract",
                "roads": tile_payload["roads"],
                "waterways": tile_payload["waterways"],
                "buildings": tile_payload["buildings"],
                "land_areas": tile_payload["land_areas"],
                "pois": tile_payload["pois"],
            }
            path = tiles_dir / f"{key[0]}_{key[1]}.json"
            path.write_text(json.dumps(data, ensure_ascii=False, separators=(",", ":")), encoding="utf-8")

        with index_path.open("w", encoding="utf-8") as index_file:
            for ix, iz, kind, raw_payload in cursor:
                key = (int(ix), int(iz))
                if current_key is not None and key != current_key:
                    flush_tile(current_key, payload)
                    index_file.write(f"{current_key[0]}_{current_key[1]}\n")
                    tile_count += 1
                    payload = {"roads": [], "waterways": [], "buildings": [], "land_areas": [], "pois": []}
                current_key = key
                payload[str(kind)].append(json.loads(raw_payload))
            if current_key is not None:
                flush_tile(current_key, payload)
                index_file.write(f"{current_key[0]}_{current_key[1]}\n")
                tile_count += 1

        place_index = {
            "schema_version": 1,
            "dataset": "Named OSM settlements in Yemen",
            "source": "OpenStreetMap contributors",
            "license": "ODbL-1.0",
            "attribution": "© OpenStreetMap contributors",
            "projection": "AEQD_Sanaa_15.3694_44.1910_R6371008.8",
            "count": len(self.settlements),
            "places": sorted(self.settlements.values(), key=lambda item: (item["name"], item["id"])),
        }
        (self.output / "place_index.json").write_text(json.dumps(place_index, ensure_ascii=False, separators=(",", ":")), encoding="utf-8")
        self.counts["settlements"] = len(self.settlements)
        self.connection.close()
        if self.db_path.exists():
            self.db_path.unlink()
        return {
            "schema_version": 2,
            "dataset": "Yemen OSM vector tiles",
            "origin": {"lat": ORIGIN_LAT, "lon": ORIGIN_LON},
            "projection": "Azimuthal Equidistant sphere R=6371008.8 m centered on Sana'a",
            "tile_size_m": self.tile_size,
            "tile_count": tile_count,
            "tile_index_file": "tile_index.txt",
            "feature_counts": self.counts,
            "sources": [{"name": "OpenStreetMap contributors", "url": "https://www.openstreetmap.org/copyright", "license": "ODbL-1.0", "attribution": "© OpenStreetMap contributors"}],
            "region_bbox_wgs84": list(self.region_bbox) if self.region_bbox else None,
            "limitations": [
                "Coverage depends on volunteer mapping and is incomplete in some rural areas.",
                "Building heights are estimated when OSM has no height or levels tag.",
                "Named settlements are indexed when mapped as OSM place nodes or closed ways.",
                "Way-based multipolygon relations are not yet reconstructed by this importer.",
                "Interior courtyard rings are omitted from simple building footprints.",
                "OSM geometries are not aerial imagery and do not describe facade details."
            ]
        }


class YemenHandler(osm.SimpleHandler):
    def __init__(self, store: TileStore):
        super().__init__()
        self.store = store
        self.atlas_waterways: list[dict[str, Any]] = []
        self.atlas_water_areas: list[dict[str, Any]] = []
        self.atlas_dams: list[dict[str, Any]] = []
        self._atlas_seen: set[str] = set()
        self.map_roads_table = "map_roads"
        self.store.connection.execute(
            "CREATE TABLE IF NOT EXISTS map_roads (tile_id TEXT NOT NULL, payload TEXT NOT NULL)"
        )
        self.store.connection.execute("CREATE INDEX IF NOT EXISTS idx_map_roads_tile ON map_roads(tile_id)")
        self.map_road_count = 0
        self.map_road_fragments = 0
        self.map_roads_dir = self.store.output.parent / "geo" / "roads_map"
        self.map_roads_index_path = self.store.output.parent / "geo" / "yemen_roads_map_index.json"
        self.map_roads_dir.mkdir(parents=True, exist_ok=True)
        for stale in self.map_roads_dir.glob("*.json"):
            stale.unlink()
        if self.map_roads_index_path.exists():
            self.map_roads_index_path.unlink()

    def _to_lat_lon_points(self, coords: list[tuple[float, float]]) -> list[list[float]]:
        points: list[list[float]] = []
        for x, y in coords:
            lon, lat = PROJECT_INVERSE.transform(x, y)
            points.append([round(float(lat), 6), round(float(lon), 6)])
        return points

    def _clipped_geometry(self, geom: Any) -> Any:
        if self.store.clip_geometry is not None:
            try:
                geom = geom.intersection(self.store.clip_geometry)
            except Exception:
                return geom.__class__()
        return geom

    def _record_map_road(self, osm_id: str, geom: Any, tags: dict[str, str], highway: str) -> None:
        """Export the complete OSM road network into 1° WGS84 map tiles.

        This is separate from the 1 km gameplay tiles: the national map can now
        draw all roads at useful zoom levels without loading the full country.
        """
        clipped = self._clipped_geometry(geom)
        if clipped.is_empty:
            return
        geographic = shapely_transform(lambda x, y, z=None: PROJECT_INVERSE.transform(x, y), clipped)
        simplified = geographic.simplify(0.000035, preserve_topology=True)
        for line in _line_parts(simplified):
            min_lon, min_lat, max_lon, max_lat = line.bounds
            ix0 = math.floor(min_lon / MAP_ROAD_TILE_DEGREES)
            ix1 = math.floor((max_lon - 1e-10) / MAP_ROAD_TILE_DEGREES)
            iy0 = math.floor(min_lat / MAP_ROAD_TILE_DEGREES)
            iy1 = math.floor((max_lat - 1e-10) / MAP_ROAD_TILE_DEGREES)
            for ix in range(ix0, ix1 + 1):
                for iy in range(iy0, iy1 + 1):
                    cell = box(ix * MAP_ROAD_TILE_DEGREES, iy * MAP_ROAD_TILE_DEGREES,
                               (ix + 1) * MAP_ROAD_TILE_DEGREES, (iy + 1) * MAP_ROAD_TILE_DEGREES)
                    fragment = line.intersection(cell)
                    for segment in _line_parts(fragment):
                        coordinates = list(segment.coords)
                        if len(coordinates) < 2:
                            continue
                        points = [[round(float(lat), 6), round(float(lon), 6)] for lon, lat in coordinates]
                        tile_id = f"{ix}_{iy}"
                        payload = {
                            "id": osm_id,
                            "hw": highway,
                            "name_ar": tags.get("name:ar", tags.get("name", "")),
                            "ref": tags.get("ref", ""),
                            "points": points,
                        }
                        self.store.connection.execute(
                            "INSERT INTO map_roads(tile_id, payload) VALUES (?, ?)",
                            (tile_id, json.dumps(payload, ensure_ascii=False, separators=(",", ":"))),
                        )
                        self.map_road_fragments += 1
        self.map_road_count += 1
        if self.map_road_count % 5000 == 0:
            self.store.connection.commit()

    def write_map_roads(self) -> dict[str, Any]:
        """Stream all map-road fragments into compact viewport-loadable files."""
        self.store.connection.commit()
        cursor = self.store.connection.execute(
            "SELECT tile_id, payload FROM map_roads ORDER BY tile_id"
        )
        current_tile = None
        records: list[dict[str, Any]] = []
        index: list[dict[str, Any]] = []

        def flush(tile_id: str, items: list[dict[str, Any]]) -> None:
            if not items:
                return
            path = self.map_roads_dir / f"{tile_id}.json"
            path.write_text(json.dumps({
                "schema_version": 1,
                "source": "OpenStreetMap contributors",
                "license": "ODbL-1.0",
                "attribution": "© OpenStreetMap contributors",
                "tile_degrees": MAP_ROAD_TILE_DEGREES,
                "tile_id": tile_id,
                "roads": items,
            }, ensure_ascii=False, separators=(",", ":")), encoding="utf-8")
            ix_text, iy_text = tile_id.split("_", 1)
            ix, iy = int(ix_text), int(iy_text)
            index.append({
                "tile_id": tile_id,
                "file": f"roads_map/{tile_id}.json",
                "count": len(items),
                "min_lon": ix * MAP_ROAD_TILE_DEGREES,
                "max_lon": (ix + 1) * MAP_ROAD_TILE_DEGREES,
                "min_lat": iy * MAP_ROAD_TILE_DEGREES,
                "max_lat": (iy + 1) * MAP_ROAD_TILE_DEGREES,
            })

        for tile_id, raw_payload in cursor:
            tile_id = str(tile_id)
            if current_tile is not None and tile_id != current_tile:
                flush(current_tile, records)
                records = []
            current_tile = tile_id
            records.append(json.loads(raw_payload))
        if current_tile is not None:
            flush(current_tile, records)

        result = {
            "schema_version": 1,
            "source": "OpenStreetMap contributors",
            "license": "ODbL-1.0",
            "attribution": "© OpenStreetMap contributors",
            "tile_degrees": MAP_ROAD_TILE_DEGREES,
            "road_ways": self.map_road_count,
            "road_fragments": self.map_road_fragments,
            "tiles": index,
        }
        self.map_roads_index_path.parent.mkdir(parents=True, exist_ok=True)
        self.map_roads_index_path.write_text(json.dumps(result, ensure_ascii=False, separators=(",", ":")), encoding="utf-8")
        return {"road_ways": self.map_road_count, "road_fragments": self.map_road_fragments, "tiles": len(index)}

    def _record_atlas_waterway(self, osm_id: str, geom: Any, tags: dict[str, str], waterway: str) -> None:
        clipped = self._clipped_geometry(geom)
        if clipped.is_empty:
            return
        for index, line in enumerate(_line_parts(clipped.simplify(12.0, preserve_topology=True))):
            points = self._to_lat_lon_points(list(line.coords))
            if len(points) < 2:
                continue
            feature_id = osm_id if index == 0 else f"{osm_id}:{index}"
            self.atlas_waterways.append({
                "id": feature_id,
                "name_ar": tags.get("name:ar", tags.get("name", "")),
                "kind": waterway,
                "intermittent": tags.get("intermittent", "no"),
                "seasonal": tags.get("seasonal", "no"),
                "points": points,
            })

    def _record_atlas_water_area(self, osm_id: str, geom: Any, tags: dict[str, str], water_kind: str) -> None:
        clipped = self._clipped_geometry(geom)
        if clipped.is_empty:
            return
        simplified = clipped.simplify(18.0, preserve_topology=True)
        for index, polygon in enumerate(_polygon_parts(simplified)):
            exterior = list(polygon.exterior.coords)
            points = self._to_lat_lon_points(exterior[:-1])
            if len(points) < 3:
                continue
            feature_id = osm_id if index == 0 else f"{osm_id}:{index}"
            self.atlas_water_areas.append({
                "id": feature_id,
                "name_ar": tags.get("name:ar", tags.get("name", "")),
                "water_kind": water_kind,
                "points": points,
            })

    def _record_atlas_dam(self, osm_id: str, geom: Any, tags: dict[str, str], point: tuple[float, float] | None = None) -> None:
        if osm_id in self._atlas_seen:
            return
        self._atlas_seen.add(osm_id)
        if point is None:
            clipped = self._clipped_geometry(geom)
            if clipped.is_empty:
                return
            center = clipped.representative_point()
            x, y = center.x, center.y
        else:
            x, y = point
        lon, lat = PROJECT_INVERSE.transform(x, y)
        if not (11.5 <= lat <= 19.5 and 41.5 <= lon <= 55.0):
            return
        line_points: list[list[float]] = []
        if geom is not None and not geom.is_empty:
            clipped = self._clipped_geometry(geom)
            line_parts = _line_parts(clipped.simplify(8.0, preserve_topology=True))
            if line_parts:
                line_points = self._to_lat_lon_points(list(line_parts[0].coords))
        self.atlas_dams.append({
            "id": osm_id,
            "name_ar": tags.get("name:ar", tags.get("name", "سد مائي")),
            "lat": round(float(lat), 6),
            "lon": round(float(lon), 6),
            "kind": "dam",
            "points": line_points,
        })

    def write_map_hydrography(self, path: Path) -> dict[str, int]:
        path.parent.mkdir(parents=True, exist_ok=True)
        payload = {
            "schema_version": 1,
            "source": "OpenStreetMap contributors",
            "license": "ODbL-1.0",
            "attribution": "© OpenStreetMap contributors",
            "waterways": self.atlas_waterways,
            "water_areas": self.atlas_water_areas,
            "dams": self.atlas_dams,
            "counts": {
                "waterways": len(self.atlas_waterways),
                "water_areas": len(self.atlas_water_areas),
                "dams": len(self.atlas_dams),
            },
        }
        path.write_text(json.dumps(payload, ensure_ascii=False, separators=(",", ":")), encoding="utf-8")
        return payload["counts"]

    def _project_way(self, way: Any) -> list[tuple[float, float]]:
        result = []
        for node in way.nodes:
            if not node.location.valid():
                return []
            x, y = PROJECT.transform(node.location.lon, node.location.lat)
            result.append((x, y))
        return result

    def way(self, way: Any) -> None:
        tags = _tag_dict(way.tags)
        coords = self._project_way(way)
        if len(coords) < 2:
            return
        osm_id = f"way/{way.id}"
        if "highway" in tags:
            try:
                geom = LineString(coords)
                highway = tags.get("highway", "road")
                self._record_map_road(osm_id, geom, tags, highway)
                self.store.add_geometry("roads", osm_id, geom, {
                    "highway": highway,
                    "width_m": _safe_road_width(tags, highway),
                    "speed_mps": _safe_road_speed_mps(tags, highway),
                    "surface": tags.get("surface", "unknown"),
                    "width_source": "OSM width tag" if tags.get("width") else ("OSM lane count" if tags.get("lanes") else "highway class estimate"),
                    "name": tags.get("name:ar", tags.get("name", "")),
                    "ref": tags.get("ref", ""),
                    "lanes": tags.get("lanes", ""),
                    "maxspeed": tags.get("maxspeed", ""),
                    "smoothness": tags.get("smoothness", ""),
                    "lit": tags.get("lit", "no"),
                    "bridge": tags.get("bridge", "no") != "no",
                    "tunnel": tags.get("tunnel", "no") != "no",
                    "oneway": tags.get("oneway", "no"),
                })
            except Exception:
                self.store.counts["discarded"] += 1
        waterway = tags.get("waterway", "")
        if waterway in {"river", "stream", "canal", "drain", "ditch", "wadi", "tidal_channel"}:
            try:
                water_geom = LineString(coords)
                water_props = {
                    "waterway": waterway,
                    "name": tags.get("name:ar", tags.get("name", "")),
                    "intermittent": tags.get("intermittent", "no"),
                    "width_m": _safe_waterway_width(tags, waterway),
                    "seasonal": tags.get("seasonal", "no"),
                }
                self.store.add_geometry("waterways", osm_id, water_geom, water_props)
                self._record_atlas_waterway(osm_id, water_geom, tags, waterway)
            except Exception:
                self.store.counts["discarded"] += 1
        elif waterway == "dam" or tags.get("man_made", "") == "dam":
            self._record_atlas_dam(osm_id, LineString(coords), tags)

        landuse = tags.get("landuse", "")
        natural = tags.get("natural", "")
        water = tags.get("water", "")
        land_area_types = {
            "farmland", "orchard", "vineyard", "farmyard", "plant_nursery", "meadow", "grass", "forest", "scrub",
            "residential", "commercial", "industrial", "retail", "quarry", "cemetery", "recreation_ground", "village_green",
            "allotments", "brownfield", "construction", "landfill", "railway", "military"
        }
        is_water_area = (natural in {"water", "wetland", "bay"} or water in {"lake", "pond", "reservoir", "river", "oxbow", "lagoon"}
                         or tags.get("landuse", "") == "reservoir" or tags.get("waterway", "") == "riverbank")
        if (landuse in land_area_types or is_water_area or natural == "beach") and len(coords) >= 4 and coords[0] == coords[-1]:
            try:
                area_polygon = Polygon(coords)
                if not area_polygon.is_valid:
                    area_polygon = area_polygon.buffer(0)
                area_props = {
                    "landuse": ("water" if is_water_area and natural != "wetland" else ("wetland" if natural == "wetland" else ("beach" if natural == "beach" else landuse))),
                    "area_type": "water" if is_water_area else "land",
                    "water_kind": water or natural or tags.get("waterway", ""),
                    "name": tags.get("name:ar", tags.get("name", "")),
                    "crop": tags.get("crop", ""),
                    "irrigation": tags.get("irrigation", ""),
                    "style": region_style(way.nodes[0].location.lat, way.nodes[0].location.lon)
                }
                self.store.add_geometry("land_areas", osm_id, area_polygon, area_props)
                if is_water_area:
                    self._record_atlas_water_area(osm_id, area_polygon, tags, str(area_props["water_kind"]))
            except Exception:
                self.store.counts["discarded"] += 1
        building = tags.get("building") or tags.get("building:part")
        if building and len(coords) >= 4 and coords[0] == coords[-1]:
            try:
                polygon = Polygon(coords)
                if not polygon.is_valid:
                    polygon = polygon.buffer(0)
                centroid = polygon.representative_point()
                lon, lat = PROJECT.transform(centroid.x, centroid.y, direction="INVERSE")
                height, levels = _safe_height(tags, osm_id)
                self.store.add_geometry("buildings", osm_id, polygon, {
                    "building": building,
                    "style": region_style(lat, lon),
                    "height_m": height,
                    "levels": levels,
                    "name": tags.get("name:ar", tags.get("name", "")),
                    "material": tags.get("building:material", "unknown"),
                    "roof": tags.get("roof:shape", "flat"),
                })
            except Exception:
                self.store.counts["discarded"] += 1
        if any(k in tags for k in POI_KEYS):
            try:
                centroid = LineString(coords).centroid
                lon, lat = PROJECT.transform(centroid.x, centroid.y, direction="INVERSE")
                self.store.add_poi(lon, lat, {
                    "id": osm_id,
                    "name": tags.get("name:ar", tags.get("name", "")),
                    "category": next((f"{k}:{tags[k]}" for k in POI_KEYS if k in tags), "place"),
                    "style": region_style(lat, lon),
                })
            except Exception:
                pass

    def node(self, node: Any) -> None:
        tags = _tag_dict(node.tags)
        if not any(k in tags for k in POI_KEYS) or not node.location.valid():
            return
        self.store.add_poi(node.location.lon, node.location.lat, {
            "id": f"node/{node.id}",
            "name": tags.get("name:ar", tags.get("name", "")),
            "category": next((f"{k}:{tags[k]}" for k in POI_KEYS if k in tags), "place"),
            "style": region_style(node.location.lat, node.location.lon),
        })
        if tags.get("waterway", "") == "dam" or tags.get("man_made", "") == "dam":
            x, y = PROJECT.transform(node.location.lon, node.location.lat)
            self._record_atlas_dam(f"node/{node.id}", None, tags, (x, y))


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--input", required=True, help="ملف PBF من Geofabrik")
    parser.add_argument("--output", default="data/world")
    parser.add_argument("--tile-size", type=float, default=1000.0)
    parser.add_argument("--bbox", default=",".join(str(v) for v in DEFAULT_TARGET_BBOX), help="نطاق غرب,جنوب,شرق,شمال بدرجات WGS84؛ الافتراضي يغطي اليمن كاملاً وسقطرى، مع قص DEM/الحدود على مضلعات اليابسة")
    args = parser.parse_args()
    source = Path(args.input)
    if not source.is_file():
        print(f"PBF not found: {source}", file=sys.stderr)
        return 2
    if abs(args.tile_size - 1000.0) > 0.001:
        print("tile-size must be 1000 metres to match the in-game streaming grid", file=sys.stderr)
        return 2
    try:
        bbox_values = tuple(float(part.strip()) for part in args.bbox.split(","))
        if len(bbox_values) != 4:
            raise ValueError("expected four values")
        min_lon, min_lat, max_lon, max_lat = bbox_values
        if not (-180.0 <= min_lon < max_lon <= 180.0 and -90.0 <= min_lat < max_lat <= 90.0):
            raise ValueError("coordinates out of range")
        bbox_wgs84 = box(min_lon, min_lat, max_lon, max_lat)
        clip_geometry = shapely_transform(lambda x, y, z=None: PROJECT.transform(x, y), bbox_wgs84)
    except Exception as exc:
        print(f"Invalid --bbox (west,south,east,north): {exc}", file=sys.stderr)
        return 2
    output = Path(args.output)
    store = TileStore(output, args.tile_size, clip_geometry, bbox_values)
    handler = YemenHandler(store)
    print(f"Importing {source} …")
    handler.apply_file(str(source), locations=True, idx="flex_mem")
    hydro_path = output.parent / "geo" / "yemen_hydrography.json"
    hydro_counts = handler.write_map_hydrography(hydro_path)
    map_road_counts = handler.write_map_roads()
    manifest = store.write()
    manifest["map_hydrography_file"] = str(hydro_path)
    manifest["map_hydrography_counts"] = hydro_counts
    manifest["map_roads_index_file"] = str(handler.map_roads_index_path)
    manifest["map_roads_counts"] = map_road_counts
    (output / "world_manifest.json").write_text(json.dumps(manifest, ensure_ascii=False, indent=2), encoding="utf-8")
    print(json.dumps(manifest["feature_counts"], ensure_ascii=False, indent=2))
    print(f"Wrote {manifest['tile_count']} tiles to {output / 'tiles'}")
    print("Attribution: © OpenStreetMap contributors (ODbL-1.0)")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
