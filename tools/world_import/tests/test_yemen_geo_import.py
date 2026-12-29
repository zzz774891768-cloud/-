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
                    "geometry": {"type": "Polygon", "coordinates": [[[44.18, 15.36], [44.21, 15.36], [44.21, 15.38], [44.18, 15.38], [44.18, 15.36]]]}
                }]
            }
            source = temp_path / "sample.geojson"
            source.write_text(json.dumps(geojson), encoding="utf-8")
            output = temp_path / "data" / "world" / "boundaries"
            result = subprocess.run([
                sys.executable, str(TOOLS / "import_yemen_admin_boundaries.py"),
                "--input", str(source), "--output", str(output), "--tile-size", "1000"
            ], capture_output=True, text=True, check=False)
            self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
            manifest = json.loads((output.parent / "admin_boundaries_manifest.json").read_text(encoding="utf-8"))
            self.assertEqual(manifest["accepted_features"], 1)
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

    def test_dem_converter_argument_contract(self):
        result = subprocess.run([
            sys.executable, str(TOOLS / "import_yemen_dem.py"), "--help"
        ], capture_output=True, text=True, check=False)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn("--input", result.stdout)
        self.assertIn("--samples", result.stdout)


if __name__ == "__main__":
    unittest.main(verbosity=2)
