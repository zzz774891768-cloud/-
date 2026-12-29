from __future__ import annotations
import importlib.util
import json
import subprocess
import sys
import tempfile
import types
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[3]
TOOLS = ROOT / "tools" / "world_import"


class GeoImportTests(unittest.TestCase):
    def test_pyosmium_tag_objects_are_converted_to_dictionary(self):
        sys.modules.setdefault("osmium", types.SimpleNamespace(SimpleHandler=object))
        spec = importlib.util.spec_from_file_location("import_yemen_osm_tags_test", TOOLS / "import_yemen_osm.py")
        module = importlib.util.module_from_spec(spec)
        assert spec and spec.loader
        spec.loader.exec_module(module)
        from types import SimpleNamespace
        tags = [SimpleNamespace(k="highway", v="residential"), SimpleNamespace(k="name:ar", v="شارع تجريبي")]
        self.assertEqual(module._tag_dict(tags), {"highway": "residential", "name:ar": "شارع تجريبي"})

    def test_osm_vector_tiling_clips_features_to_tile_local_coordinates(self):
        # Stub the PBF parser module: this test exercises the pure geometry tiler.
        sys.modules.setdefault("osmium", types.SimpleNamespace(SimpleHandler=object))
        spec = importlib.util.spec_from_file_location("import_yemen_osm_test", TOOLS / "import_yemen_osm.py")
        module = importlib.util.module_from_spec(spec)
        assert spec and spec.loader
        spec.loader.exec_module(module)
        from shapely.geometry import LineString, Polygon
        with tempfile.TemporaryDirectory() as temp:
            store = module.TileStore(Path(temp), 1000.0)
            store.add_geometry("roads", "way/1", LineString([(-10, 250), (1010, 250)]), {"highway": "primary"})
            store.add_geometry("buildings", "way/2", Polygon([(990, 20), (1010, 20), (1010, 40), (990, 40)]), {"building": "yes"})
            manifest = store.write()
            self.assertGreaterEqual(manifest["tile_count"], 3)
            for path in (Path(temp) / "tiles").glob("*.json"):
                data = json.loads(path.read_text(encoding="utf-8"))
                for feature in data["roads"] + data["buildings"]:
                    for x, y in feature["points"]:
                        self.assertGreaterEqual(x, -0.2)
                        self.assertLessEqual(x, 1000.2)
                        self.assertGreaterEqual(y, -0.2)
                        self.assertLessEqual(y, 1000.2)

    def test_admin_boundary_import_creates_sector_files(self):
        with tempfile.TemporaryDirectory() as temp:
            temp_path = Path(temp)
            # A small geographic polygon around Sana'a, used only as a fixture.
            geojson = {
                "type": "FeatureCollection",
                "features": [{
                    "type": "Feature",
                    "properties": {"ADM1_AR": "أمانة العاصمة", "ADM2_AR": "اختبار", "ADM2_PCODE": "TST01"},
                    "geometry": {"type": "Polygon", "coordinates": [[[43.10, 14.70], [43.13, 14.70], [43.13, 14.72], [43.10, 14.72], [43.10, 14.70]]]}
                }]
            }
            source = temp_path / "sample.geojson"
            source.write_text(json.dumps(geojson), encoding="utf-8")
            source.with_suffix(source.suffix + ".manifest.json").write_text(json.dumps({
                "dataset": "Test GeoBoundaries ADM2",
                "download_url": "https://example.invalid/admin.geojson",
                "boundary_year": 2021,
                "boundary_source": "CSO/OCHA",
                "license": "CC BY 3.0 IGO"
            }), encoding="utf-8")
            output = temp_path / "data" / "world" / "boundaries"
            result = subprocess.run([
                sys.executable, str(TOOLS / "import_yemen_admin_boundaries.py"),
                "--input", str(source), "--output", str(output), "--tile-size", "1000"
            ], capture_output=True, text=True, check=False)
            self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
            manifest = json.loads((output.parent / "admin_boundaries_manifest.json").read_text(encoding="utf-8"))
            self.assertEqual(manifest["accepted_features"], 1)
            self.assertEqual(manifest["license"], "CC BY 3.0 IGO")
            self.assertEqual(manifest["boundary_year"], 2021)
            self.assertEqual(manifest["boundary_source"], "CSO/OCHA")
            boundary_files = list(output.glob("*.json"))
            self.assertGreater(len(boundary_files), 1)
            for path in boundary_files:
                payload = json.loads(path.read_text(encoding="utf-8"))
                self.assertGreater(len(payload["boundaries"]), 0)
                self.assertEqual(payload["boundaries"][0]["id"], "TST01")

    def test_dem_converter_writes_compact_uint16_tile_from_geotiff(self):
        import numpy as np
        import rasterio
        from rasterio.transform import from_origin
        with tempfile.TemporaryDirectory() as temp:
            temp_path = Path(temp)
            source = temp_path / "synthetic_dem.tif"
            tiles = temp_path / "tiles"
            output = temp_path / "terrain"
            tiles.mkdir()
            # Sector 0_0 surrounds Sana'a origin in the local AEQD projection.
            (tiles / "0_0.json").write_text(json.dumps({"schema_version": 1}), encoding="utf-8")
            array = np.full((400, 400), 2350.0, dtype=np.float32)
            transform = from_origin(44.14, 15.42, 0.00025, 0.00025)
            with rasterio.open(
                source, "w", driver="GTiff", height=array.shape[0], width=array.shape[1],
                count=1, dtype="float32", crs="EPSG:4326", transform=transform, nodata=-9999.0
            ) as dataset:
                dataset.write(array, 1)
            admin = temp_path / "admin.geojson"
            admin_doc = {"type": "FeatureCollection", "features": [{
                "type": "Feature", "properties": {},
                "geometry": {"type": "Polygon", "coordinates": [[[44.189, 15.369], [44.193, 15.369], [44.193, 15.373], [44.189, 15.373], [44.189, 15.369]]]}
            }]}
            admin.write_text(json.dumps(admin_doc), encoding="utf-8")
            result = subprocess.run([
                sys.executable, str(TOOLS / "import_yemen_dem.py"),
                "--input", str(source), "--tiles", str(tiles), "--admin-geojson", str(admin),
                "--output", str(output), "--tile-size", "10000", "--samples", "8"
            ], capture_output=True, text=True, check=False)
            self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
            tile = output / "0_0.bin"
            self.assertTrue(tile.exists())
            self.assertEqual(tile.stat().st_size, 8 * 8 * 2)
            packed = np.fromfile(tile, dtype="<u2").astype(np.float32)
            heights = packed / 10.0 - 500.0
            self.assertTrue(np.any(np.abs(heights - 2350.0) < 0.5))
            self.assertTrue(np.any(heights == 0.0))  # خارج مضلع اليابسة يُحوّل إلى منسوب البحر
            manifest = json.loads((output.parent / "terrain_manifest.json").read_text(encoding="utf-8"))
            self.assertGreaterEqual(len(manifest["records"]), 1)
            self.assertGreater(manifest["records"][0]["valid_ratio"], 0.1)  # اختبار اصطناعي يغطي جزءًا من بلاطة 10 كم
            self.assertEqual(manifest["coverage_source"], "administrative polygons")


    def test_landuse_polygons_are_tiled_as_real_land_areas(self):
        sys.modules.setdefault("osmium", types.SimpleNamespace(SimpleHandler=object))
        spec = importlib.util.spec_from_file_location("import_yemen_osm_landuse_test", TOOLS / "import_yemen_osm.py")
        module = importlib.util.module_from_spec(spec)
        assert spec and spec.loader
        spec.loader.exec_module(module)
        from shapely.geometry import Polygon
        with tempfile.TemporaryDirectory() as temp:
            store = module.TileStore(Path(temp), 1000.0)
            store.add_geometry("land_areas", "way/farm", Polygon([(-10, 10), (1010, 10), (1010, 990), (-10, 990), (-10, 10)]), {"landuse": "farmland"})
            manifest = store.write()
            self.assertGreaterEqual(manifest["feature_counts"]["land_areas"], 2)
            for path in (Path(temp) / "tiles").glob("*.json"):
                payload = json.loads(path.read_text(encoding="utf-8"))
                self.assertIn("land_areas", payload)
                for area in payload["land_areas"]:
                    for x, y in area["points"]:
                        self.assertGreaterEqual(x, -0.2)
                        self.assertLessEqual(x, 1000.2)
                        self.assertGreaterEqual(y, -0.2)
                        self.assertLessEqual(y, 1000.2)

    def test_named_place_nodes_are_written_to_search_index(self):
        sys.modules.setdefault("osmium", types.SimpleNamespace(SimpleHandler=object))
        spec = importlib.util.spec_from_file_location("import_yemen_osm_places_test", TOOLS / "import_yemen_osm.py")
        module = importlib.util.module_from_spec(spec)
        assert spec and spec.loader
        spec.loader.exec_module(module)
        with tempfile.TemporaryDirectory() as temp:
            store = module.TileStore(Path(temp), 1000.0)
            store.add_poi(44.191, 15.3694, {
                "id": "node/999", "name": "قرية اختبار", "category": "place:village", "style": "mountain_stone"
            })
            manifest = store.write()
            index = json.loads((Path(temp) / "place_index.json").read_text(encoding="utf-8"))
            self.assertEqual(index["count"], 1)
            self.assertEqual(index["places"][0]["name"], "قرية اختبار")
            self.assertEqual(index["places"][0]["id"], "node/999")
            self.assertEqual(manifest["feature_counts"]["pois"], 1)
            self.assertEqual(manifest["feature_counts"]["settlements"], 1)


    def test_n3_road_reference_and_real_road_tags_are_preserved(self):
        sys.modules.setdefault("osmium", types.SimpleNamespace(SimpleHandler=object))
        spec = importlib.util.spec_from_file_location("import_yemen_osm_n3_test", TOOLS / "import_yemen_osm.py")
        module = importlib.util.module_from_spec(spec)
        assert spec and spec.loader
        spec.loader.exec_module(module)
        from types import SimpleNamespace
        class FakeLocation:
            def __init__(self, lon, lat):
                self.lon = lon
                self.lat = lat
            def valid(self):
                return True
        with tempfile.TemporaryDirectory() as temp:
            store = module.TileStore(Path(temp), 1000.0)
            handler = module.YemenHandler(store)
            way = SimpleNamespace(
                id=1001,
                tags=[
                    SimpleNamespace(k="highway", v="primary"),
                    SimpleNamespace(k="ref", v="N3"),
                    SimpleNamespace(k="name:ar", v="طريق صنعاء الحديدة"),
                    SimpleNamespace(k="lanes", v="2"),
                    SimpleNamespace(k="maxspeed", v="50 km/h"),
                    SimpleNamespace(k="width", v="6.5 m"),
                    SimpleNamespace(k="smoothness", v="good"),
                    SimpleNamespace(k="lit", v="yes"),
                ],
                nodes=[
                    SimpleNamespace(location=FakeLocation(43.17, 15.04)),
                    SimpleNamespace(location=FakeLocation(43.18, 15.05)),
                ],
            )
            handler.way(way)
            store.write()
            tile_files = list((Path(temp) / "tiles").glob("*.json"))
            roads = []
            for tile_file in tile_files:
                roads.extend(json.loads(tile_file.read_text(encoding="utf-8"))["roads"])
            # Ways crossing tile boundaries are intentionally split into per-tile
            # fragments. Every fragment must retain the route metadata.
            self.assertGreaterEqual(len(roads), 1)
            for road in roads:
                self.assertEqual(road["ref"], "N3")
                self.assertEqual(road["name"], "طريق صنعاء الحديدة")
                self.assertEqual(road["lanes"], "2")
                self.assertEqual(road["maxspeed"], "50 km/h")
                self.assertEqual(road["width_m"], 6.5)
                self.assertAlmostEqual(road["speed_mps"], 13.889, places=3)
                self.assertEqual(road["width_source"], "OSM width tag")
                self.assertEqual(road["smoothness"], "good")
                self.assertEqual(road["lit"], "yes")

    def test_regional_tile_store_clips_features_and_records_bbox(self):
        sys.modules.setdefault("osmium", types.SimpleNamespace(SimpleHandler=object))
        spec = importlib.util.spec_from_file_location("import_yemen_osm_region_test", TOOLS / "import_yemen_osm.py")
        module = importlib.util.module_from_spec(spec)
        assert spec and spec.loader
        spec.loader.exec_module(module)
        from shapely.geometry import LineString, Point, box
        with tempfile.TemporaryDirectory() as temp:
            region = box(0, 0, 1000, 1000)
            store = module.TileStore(Path(temp), 1000.0, region, (42.35, 13.70, 44.05, 15.90))
            store.add_geometry("roads", "way/in", LineString([(-100, 500), (1100, 500)]), {"highway": "primary"})
            store.add_poi(44.191, 15.3694, {"id": "node/in", "name": "داخل النطاق", "category": "place:village"})
            # Projected point far outside the clip is ignored; add_poi's lon/lat transforms internally.
            manifest = store.write()
            self.assertEqual(manifest["region_bbox_wgs84"], [42.35, 13.70, 44.05, 15.90])
            self.assertGreaterEqual(manifest["tile_count"], 1)

    def test_target_region_script_checks_69_centres_for_hodeidah_raymah_sanaa_amanat_and_mah_wit(self):
        result = subprocess.run([
            sys.executable, str(TOOLS / "verify_target_region.py"),
            "--districts", str(ROOT / "data" / "geo" / "yemen_districts.json"),
            "--bbox", "42.20,13.40,45.10,16.25"
        ], capture_output=True, text=True, check=False)
        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        self.assertIn("69 DISTRICT CENTRES IN THE FIVE TARGET GOVERNORATES", result.stdout)


    def test_road_width_and_speed_tags_use_physical_units(self):
        sys.modules.setdefault("osmium", types.SimpleNamespace(SimpleHandler=object))
        spec = importlib.util.spec_from_file_location("import_yemen_osm_road_physics_test", TOOLS / "import_yemen_osm.py")
        module = importlib.util.module_from_spec(spec)
        assert spec and spec.loader
        spec.loader.exec_module(module)
        self.assertEqual(module._safe_road_width({"width": "12 ft"}, "residential"), 3.66)
        self.assertEqual(module._safe_road_width({"lanes": "3"}, "secondary"), 10.25)
        self.assertAlmostEqual(module._safe_road_speed_mps({"maxspeed": "30 mph"}, "primary"), 13.411, places=3)
        self.assertEqual(module._safe_road_speed_mps({}, "residential"), 8.3)

    def test_godot_hash_values_use_explicit_integer_absolute(self):
        builder = (ROOT / "scripts" / "world" / "streaming" / "yemen_geo_tile_builder.gd").read_text(encoding="utf-8")
        self.assertNotIn("abs(hash(", builder)
        self.assertIn("var hash_value: int = absi(hash(seed_text)) % 13", builder)
        self.assertIn('rng.seed = absi(hash("traffic:" + tile_id))', builder)
        self.assertIn('rng.seed = absi(hash("people:" + tile_id))', builder)

    def test_world_validator_accepts_consistent_minimal_dataset(self):
        spec = importlib.util.spec_from_file_location("validate_yemen_world_test", TOOLS / "validate_yemen_world.py")
        module = importlib.util.module_from_spec(spec)
        assert spec and spec.loader
        spec.loader.exec_module(module)
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            (root / "tiles").mkdir()
            tile = {"schema_version": 1, "roads": [{"points": [[1, 1], [999, 999]]}], "buildings": [{"points": [[10, 10], [20, 10], [20, 20]]}], "pois": [{"x": 4, "y": 5}]}
            (root / "tiles" / "0_0.json").write_text(json.dumps(tile), encoding="utf-8")
            (root / "tile_index.txt").write_text("0_0\n", encoding="utf-8")
            (root / "world_manifest.json").write_text(json.dumps({"schema_version": 1, "tile_size_m": 1000, "tile_index_file": "tile_index.txt"}), encoding="utf-8")
            errors, counts = module.validate(root)
            self.assertEqual(errors, [])
            self.assertEqual(counts["osm_tiles"], 1)
            self.assertEqual(counts["roads"], 1)

    def test_world_validator_rejects_feature_outside_tile(self):
        spec = importlib.util.spec_from_file_location("validate_yemen_world_bounds_test", TOOLS / "validate_yemen_world.py")
        module = importlib.util.module_from_spec(spec)
        assert spec and spec.loader
        spec.loader.exec_module(module)
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            (root / "tiles").mkdir()
            tile = {"schema_version": 1, "roads": [{"points": [[-5, 1], [999, 999]]}], "buildings": [], "pois": []}
            (root / "tiles" / "0_0.json").write_text(json.dumps(tile), encoding="utf-8")
            (root / "tile_index.txt").write_text("0_0\n", encoding="utf-8")
            (root / "world_manifest.json").write_text(json.dumps({"schema_version": 1, "tile_size_m": 1000, "tile_index_file": "tile_index.txt"}), encoding="utf-8")
            errors, _counts = module.validate(root)
            self.assertTrue(any("outside the 1 km tile" in error for error in errors))

    def test_copernicus_dem_tile_names_follow_public_bucket_layout(self):
        spec = importlib.util.spec_from_file_location("download_copernicus_dem_test", TOOLS / "download_copernicus_dem.py")
        module = importlib.util.module_from_spec(spec)
        assert spec and spec.loader
        spec.loader.exec_module(module)
        self.assertEqual(module.tile_stem("GLO30", 15, 43), "Copernicus_DSM_COG_10_N15_00_E043_00_DEM")
        self.assertEqual(module.tile_stem("GLO90", 13, -1), "Copernicus_DSM_COG_30_N13_00_W001_00_DEM")
        result = subprocess.run([sys.executable, str(TOOLS / "download_copernicus_dem.py"), "--help"], capture_output=True, text=True, check=False)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn("--bbox", result.stdout)

    def test_copernicus_mosaic_is_cropped_to_bbox_and_keeps_coverage(self):
        import numpy as np
        import rasterio
        from rasterio.transform import from_origin
        from unittest import mock
        spec = importlib.util.spec_from_file_location("download_copernicus_dem_mosaic_test", TOOLS / "download_copernicus_dem.py")
        module = importlib.util.module_from_spec(spec)
        assert spec and spec.loader
        spec.loader.exec_module(module)
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            tile_dir = root / "tiles"
            tile_dir.mkdir()

            def fake_download(resolution, latitude, longitude, directory):
                stem = module.tile_stem(resolution, latitude, longitude)
                path = directory / f"{stem}.tif"
                array = np.full((10, 10), 100.0 + latitude + longitude, dtype=np.float32)
                with rasterio.open(
                    path, "w", driver="GTiff", height=10, width=10, count=1,
                    dtype="float32", crs="EPSG:4326",
                    transform=from_origin(longitude, latitude + 1, 0.1, 0.1),
                    nodata=-9999.0
                ) as dataset:
                    dataset.write(array, 1)
                return path

            output = root / "regional.tif"
            with mock.patch.object(module, "download_tile", side_effect=fake_download), mock.patch.object(
                sys, "argv", ["download_copernicus_dem.py", "--bbox", "42.20,13.40,45.10,16.25", "--tile-dir", str(tile_dir), "--output", str(output)]
            ):
                self.assertEqual(module.main(), 0)
            self.assertTrue(output.is_file())
            with rasterio.open(output) as dataset:
                self.assertEqual(dataset.crs.to_string(), "EPSG:4326")
                self.assertGreater(dataset.width, 0)
                self.assertGreater(dataset.height, 0)
                self.assertLess(dataset.width, 35)
                self.assertLess(dataset.height, 35)
            manifest = json.loads(output.with_suffix(".tif.manifest.json").read_text(encoding="utf-8"))
            self.assertEqual(len(manifest["tiles"]), 16)
            self.assertEqual(manifest["missing_tiles"], [])

    def test_dem_converter_argument_contract(self):
        result = subprocess.run([
            sys.executable, str(TOOLS / "import_yemen_dem.py"), "--help"
        ], capture_output=True, text=True, check=False)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn("--input", result.stdout)
        self.assertIn("--samples", result.stdout)
        self.assertIn("--bbox", result.stdout)


if __name__ == "__main__":
    unittest.main(verbosity=2)
