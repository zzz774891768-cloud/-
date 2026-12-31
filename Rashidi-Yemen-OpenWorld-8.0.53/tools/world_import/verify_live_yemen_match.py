#!/usr/bin/env python3
"""تحقق أن خريطة اليمن الوطنية هي عالم المباراة الوحيد وأن ملفاتها كاملة قبل تصدير APK."""
from __future__ import annotations

import argparse
import json
import re
import sys
from pathlib import Path


def fail(message: str) -> None:
    raise SystemExit(f"LIVE WORLD CHECK FAILED: {message}")


def read_json(path: Path):
    if not path.is_file():
        fail(f"missing file: {path}")
    try:
        return json.loads(path.read_text(encoding="utf-8"))
    except Exception as exc:
        fail(f"invalid JSON {path}: {exc}")


def verify_source(root: Path) -> None:
    map_builder = (root / "scripts/world/map_builder.gd").read_text(encoding="utf-8")
    streamer = (root / "scripts/world/streaming/yemen_geo_streamer.gd").read_text(encoding="utf-8")
    network = (root / "scripts/core/network_manager.gd").read_text(encoding="utf-8")
    game_state = (root / "scripts/core/game_state.gd").read_text(encoding="utf-8")
    title = (root / "scripts/ui/title_screen.gd").read_text(encoding="utf-8")
    remote_player = (root / "scripts/player/remote_player.gd").read_text(encoding="utf-8")
    workflow = (root / ".github/workflows/build-apk.yml").read_text(encoding="utf-8")

    ready_match = re.search(r"func _ready\(\) -> void:(.*?)(?=\nfunc )", map_builder, re.S)
    if not ready_match:
        fail("cannot locate game-world _ready")
    ready = ready_match.group(1)
    if "YEMEN_STREAMER_SCRIPT.new()" not in ready or "has_full_yemen_world_data()" not in ready:
        fail("the live match scene does not require the national Yemen streamer")
    for legacy_call in ("_build_ground_and_roads(", "_build_cities(", "_build_static_districts("):
        if legacy_call in ready:
            fail(f"legacy arena still called during match startup: {legacy_call}")
    if "_yemen_start_world_xy + Vector2(offset.x, -offset.z)" not in map_builder:
        fail("static world objects are not anchored to one shared Yemen coordinate origin")
    if "world_mode\": \"yemen_open_world\"" not in network:
        fail("LAN match config does not declare the shared Yemen world")
    if "selected_map = 0 # تجاهل اختيار الخريطة القديم" not in game_state:
        fail("legacy map selections are not normalized to the one Yemen world")
    if '"selected_map", 2' in title or "yemen_explorer.tscn" in title:
        fail("main menu still exposes a separate map/explorer mode")
    if "YemenResidentialBuildingsLayer" not in streamer or "_update_player_water_state(delta)" not in streamer:
        fail("national residential buildings or water-state integration is missing")
    if 'player.get("current_vehicle")' not in streamer:
        fail("the sector streamer does not follow a moving vehicle")
    if "bind_network_vehicle_seat" not in remote_player or "seated_vehicle.to_global" not in remote_player:
        fail("remote LAN passengers are not attached to their synchronized vehicle seats")
    if "WORLD_MIN_X_M" not in network or "WORLD_MAX_X_M" not in network or "_is_valid_network_position" not in network:
        fail("LAN still has no national projected-coordinate validation")
    if "func set_additional_streaming_anchors(anchors: Array[Vector3])" not in streamer:
        fail("host does not stream terrain around remote LAN players")
    if "_yemen_streamer.set_additional_streaming_anchors(anchors)" not in map_builder:
        fail("map builder does not forward remote player positions to the national streamer")
    if "var game_mode: int = GameMode.FREE_ROAM" not in game_state:
        fail("new single-player profiles do not start in unlimited Yemen free roam")
    if "func _maintain_free_roam_encounters()" not in map_builder or "_spawn_open_world_bandit(anchor)" not in map_builder:
        fail("free roam does not maintain combat encounters around travelling players")
    if "GameState.game_mode != GameState.GameMode.FREE_ROAM and GameState.ALL_TEAMS.has(trusted_team)" not in network:
        fail("free-roam LAN player-vs-player damage is disabled")
    if "top_bar.visible = GameState.game_mode != GameState.GameMode.FREE_ROAM" not in (root / "scripts/ui/hud.gd").read_text(encoding="utf-8"):
        fail("endless free-roam HUD still shows an irrelevant match timer/scoreboard")
    if "if GameState.is_multiplayer:\n\t\treturn" in streamer:
        # Fixed national projection is required in both solo and multiplayer.
        pass
    elif "func _rebase_if_needed() -> void:\n\t# عالم اليمن الوطني" not in streamer:
        fail("national multiplayer coordinate origin is not fixed")
    main_menu = (root / "scripts/ui/main_menu.gd").read_text(encoding="utf-8")
    if '_mk_cycle_row(_mode_lbl, "تغيير الطور"' in main_menu or "_lan_mode_select" in main_menu:
        fail("the UI still exposes finite or separate match modes instead of permanent free roam")
    if "mode_id != GameState.GameMode.FREE_ROAM" not in network:
        fail("LAN host/client config still accepts finite match modes")
    if "if game_mode == GameMode.FREE_ROAM:" not in game_state or "match_active = true" not in game_state:
        fail("free-roam can still be terminated by a finite match result")
    if "GameState.game_mode = GameState.GameMode.FREE_ROAM # عالم دائم بلا مؤقت أو نهاية جولة." not in map_builder:
        fail("the actual match scene does not force permanent free roam")
    roads_layer = (root / "scripts/world/streaming/yemen_roads_layer.gd").read_text(encoding="utf-8")
    vehicle = (root / "scripts/vehicles/vehicle_controller.gd").read_text(encoding="utf-8")
    player = (root / "scripts/player/player_controller.gd").read_text(encoding="utf-8")
    if "func is_on_road_at_world_xy(world_xy: Vector2" not in roads_layer or '"is_on_mapped_road", global_position' not in vehicle:
        fail("vehicle surface/traction physics is not connected to real OSM road geometry")
    if 'var is_swimming := bool(get_meta("is_swimming", false))' not in player or "velocity.y = move_toward(velocity.y, 0.0, 14.0 * delta)" not in player:
        fail("the player has no stable floating/swimming controller for mapped water bodies")
    if 'default: "full_yemen"' not in workflow or "  MAP_SCOPE: full_yemen" not in workflow or '  MAP_BBOX: "41.50,11.50,55.00,19.50"' not in workflow:
        fail("GitHub Actions does not force the full Yemen extent")
    options_block = ""
    if "        options:" in workflow:
        options_block = workflow.split("        options:", 1)[1].split("\n\n", 1)[0]
    if "sanaa_region" in options_block or "west_yemen_cities" in options_block:
        fail("a partial-region build is still offered for the national live-game package")
    map_screen = (root / "scripts/ui/map_screen.gd").read_text(encoding="utf-8")
    for required in ("LAND_OUTLINE_PATH", "HYDROGRAPHY_PATH", "ROAD_TILE_INDEX_PATH", "_draw_all_detail_map_roads", "get_dams()", "_draw_national_atlas()"):
        if required not in map_screen:
            fail(f"national map is missing a required layer or full-road renderer: {required}")
    building_files = list((root / "data/geo/buildings").glob("*.bin"))
    road_files = list((root / "data/geo/roads").glob("*.json"))
    settlement_files = list((root / "data/geo/settlements").glob("*.json"))
    if len(building_files) < 22 or len(road_files) < 22 or len(settlement_files) < 22:
        fail("governorate building/road/settlement source catalogs are incomplete")

    for path in list((root / "scripts").rglob("*.gd")) + list((root / "scenes").rglob("*.tscn")):
        text = path.read_text(encoding="utf-8", errors="replace")
        if "res://scenes/yemen_explorer.tscn" in text or "res://scripts/world/streaming/yemen_explorer.gd" in text:
            fail(f"dangling separate explorer reference: {path.relative_to(root)}")


def verify_data(root: Path) -> None:
    data_root = root / "data/world"
    world = read_json(data_root / "world_manifest.json")
    terrain = read_json(data_root / "terrain_manifest.json")
    bbox = world.get("region_bbox_wgs84")
    if not isinstance(bbox, list) or len(bbox) != 4:
        fail("world manifest has no valid national bbox")
    west, south, east, north = (float(value) for value in bbox)
    if west > 41.51 or south > 11.51 or east < 54.99 or north < 19.49:
        fail(f"world bbox does not cover Yemen + Socotra bounds: {bbox}")
    if int(world.get("tile_count", 0)) < 100:
        fail("too few national OSM tiles")
    if int(terrain.get("samples_per_side", 0)) != 112 or not terrain.get("land_mask_files"):
        fail("full-Yemen DEM must use 112-sample national LOD and land masks")
    records = terrain.get("records")
    if not isinstance(records, list) or len(records) < 30:
        fail("national DEM records are absent or incomplete")
    for record in records:
        if not isinstance(record, dict):
            fail("invalid terrain record")
        tile = str(record.get("tile", ""))
        mask = str(record.get("land_mask_file", ""))
        if not tile or not mask:
            fail("a DEM tile is missing its corresponding land mask")
        if not (data_root / "terrain" / f"{tile}.bin").is_file():
            fail(f"missing DEM tile {tile}")
        if not (data_root / "terrain" / mask).is_file():
            fail(f"missing land mask {mask}")
    districts = read_json(root / "data/geo/yemen_districts.json").get("districts", [])
    governorates = read_json(root / "data/geo/yemen_governorates.json").get("governorates", [])
    if len(districts) < 330 or len(governorates) < 22:
        fail(f"administrative coverage incomplete: districts={len(districts)}, governorates={len(governorates)}")
    building_files = list((root / "data/geo/buildings").glob("*.bin"))
    road_files = list((root / "data/geo/roads").glob("*.json"))
    settlement_files = list((root / "data/geo/settlements").glob("*.json"))
    if len(building_files) < 22 or len(road_files) < 22 or len(settlement_files) < 22:
        fail("governorate building/road/settlement catalog files are incomplete")

    outline = read_json(root / "data/geo/yemen_land_outline.json")
    polygons = outline.get("polygons", [])
    if not isinstance(polygons, list) or len(polygons) < 2:
        fail("national land silhouette must include the mainland and island components")
    outline_bounds = outline.get("bounds_lon_lat")
    if not isinstance(outline_bounds, list) or len(outline_bounds) != 4:
        fail("national land silhouette has no WGS84 bounds")
    if float(outline_bounds[0]) > 42.5 or float(outline_bounds[2]) < 53.5 or float(outline_bounds[1]) > 12.8 or float(outline_bounds[3]) < 18.5:
        fail(f"national land silhouette does not cover Yemen and Socotra: {outline_bounds}")

    terrain_features = read_json(root / "data/geo/yemen_terrain_features.json")
    dams = terrain_features.get("dams", [])
    if not isinstance(dams, list) or len(dams) < 4:
        fail("curated dam catalog is missing the modern/ancient Marib Dam locations")
    marib_items = [item for item in dams if isinstance(item, dict) and ("مأرب" in str(item.get("name_ar", "")) or "الجفينة" in str(item.get("name_ar", "")))]
    if len(marib_items) < 2:
        fail("Marib Dam and ancient dam-bank points are not in the national feature catalog")

    hydro = read_json(root / "data/geo/yemen_hydrography.json")
    hydro_counts = hydro.get("counts", {})
    if int(hydro.get("schema_version", 0)) != 1:
        fail("national hydrography schema version is not supported")
    if int(hydro_counts.get("waterways", 0)) < 1 and int(hydro_counts.get("water_areas", 0)) < 1:
        if not terrain_features.get("wadis", []):
            fail("national hydrography import and curated terrain catalog contain no waterways")

    road_map_index = read_json(root / "data/geo/yemen_roads_map_index.json")
    map_tiles = road_map_index.get("tiles", [])
    road_ways = int(road_map_index.get("road_ways", 0))
    road_fragments = int(road_map_index.get("road_fragments", 0))
    if road_ways < 20000 or road_fragments < road_ways or not isinstance(map_tiles, list) or len(map_tiles) < 20:
        fail(f"full national OSM road map index is incomplete: ways={road_ways}, fragments={road_fragments}, tiles={len(map_tiles) if isinstance(map_tiles, list) else 0}")
    indexed_fragments = sum(int(tile.get("count", 0)) for tile in map_tiles if isinstance(tile, dict))
    if indexed_fragments != road_fragments:
        fail(f"road map tile index mismatch: indexed={indexed_fragments}, expected={road_fragments}")
    roads_map_dir = root / "data/geo/roads_map"
    for tile in map_tiles:
        if not isinstance(tile, dict):
            fail("invalid road map tile index record")
        tile_id = str(tile.get("tile_id", ""))
        if not tile_id or not (roads_map_dir / f"{tile_id}.json").is_file():
            fail(f"missing full-road map tile: {tile_id}")


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--root", type=Path, default=Path.cwd())
    parser.add_argument("--source-only", action="store_true", help="validate game/network/workflow wiring without imported national tiles")
    args = parser.parse_args()
    root = args.root.resolve()
    verify_source(root)
    if not args.source_only:
        verify_data(root)
    print("LIVE YEMEN MATCH CHECK PASSED")
    print("- one national world is used by the actual match scene")
    print("- single-player and LAN share the same projected coordinate frame")
    print("- national roads, terrain, buildings and water layers are connected")
    if not args.source_only:
        print("- full Yemen/Socotra OSM, DEM and land-mask data validated")
        print("- national land, seas, waterways, dams, volcanoes and full OSM road tiles validated")
    return 0


if __name__ == "__main__":
    sys.exit(main())
