from __future__ import annotations

import math
import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[3]
NETWORK = (ROOT / "scripts/core/network_manager.gd").read_text(encoding="utf-8")
STREAMER = (ROOT / "scripts/world/streaming/yemen_geo_streamer.gd").read_text(encoding="utf-8")
MAP_BUILDER = (ROOT / "scripts/world/map_builder.gd").read_text(encoding="utf-8")
GAME_STATE = (ROOT / "scripts/core/game_state.gd").read_text(encoding="utf-8")
HUD = (ROOT / "scripts/ui/hud.gd").read_text(encoding="utf-8")
ROADS = (ROOT / "scripts/world/streaming/yemen_roads_layer.gd").read_text(encoding="utf-8")
VEHICLES = (ROOT / "scripts/vehicles/vehicle_controller.gd").read_text(encoding="utf-8")
PLAYER = (ROOT / "scripts/player/player_controller.gd").read_text(encoding="utf-8")
MAIN_MENU = (ROOT / "scripts/ui/main_menu.gd").read_text(encoding="utf-8")
TITLE_SCREEN = (ROOT / "scripts/ui/title_screen.gd").read_text(encoding="utf-8")
MAP_SCREEN = (ROOT / "scripts/ui/map_screen.gd").read_text(encoding="utf-8")


def _constant(name: str) -> float:
    match = re.search(rf"const {name} := (-?[0-9]+(?:\.[0-9]+)?)", NETWORK)
    if not match:
        raise AssertionError(f"missing network bound {name}")
    return float(match.group(1))


def _project(lat_deg: float, lon_deg: float) -> tuple[float, float]:
    radius = 6371008.8
    lat0 = math.radians(15.3694)
    lon0 = math.radians(44.1910)
    lat = math.radians(lat_deg)
    lon = math.radians(lon_deg)
    delta_lon = (lon - lon0 + math.pi) % (2.0 * math.pi) - math.pi
    cos_c = math.sin(lat0) * math.sin(lat) + math.cos(lat0) * math.cos(lat) * math.cos(delta_lon)
    c = math.acos(max(-1.0, min(1.0, cos_c)))
    scale = 1.0 if abs(c) < 0.000001 else c / max(math.sin(c), 0.000001)
    east = radius * scale * math.cos(lat) * math.sin(delta_lon)
    north = radius * scale * (math.cos(lat0) * math.sin(lat) - math.sin(lat0) * math.cos(lat) * math.cos(delta_lon))
    return east, north


class OpenWorldRuntimeSourceTests(unittest.TestCase):
    def test_lan_bounds_cover_national_bbox_and_socotra(self):
        points = [
            (11.5, 41.5), (11.5, 55.0), (19.5, 41.5), (19.5, 55.0),
            (15.3694, 44.1910),  # Sana'a
            (12.8, 45.03),      # Aden
            (14.54, 49.12),     # Mukalla
            (16.7, 52.2),       # Al-Mahrah
            (12.46, 53.82),     # Socotra
        ]
        for lat, lon in points:
            east, north = _project(lat, lon)
            self.assertGreaterEqual(east, _constant("WORLD_MIN_X_M"), (lat, lon, east, north))
            self.assertLessEqual(east, _constant("WORLD_MAX_X_M"), (lat, lon, east, north))
            self.assertGreaterEqual(-north, _constant("WORLD_MIN_Z_M"), (lat, lon, east, north))
            self.assertLessEqual(-north, _constant("WORLD_MAX_Z_M"), (lat, lon, east, north))

    def test_lan_validation_no_longer_uses_small_origin_radius(self):
        self.assertIn("WORLD_MIN_X_M", NETWORK)
        self.assertIn("WORLD_MAX_X_M", NETWORK)
        self.assertNotRegex(NETWORK, r"absf\(pos\.[xz]\)\s*<=\s*2300")
        self.assertNotIn("origin.length() > 700.0", NETWORK)
        self.assertNotIn("end_pos.length() > 700.0", NETWORK)

    def test_server_streams_terrain_around_remote_lan_players(self):
        self.assertIn("func set_additional_streaming_anchors(anchors: Array[Vector3])", STREAMER)
        self.assertIn("_get_stream_center_tiles()", STREAMER)
        self.assertIn("for anchor in _additional_streaming_anchors", STREAMER)
        self.assertIn("_yemen_streamer.set_additional_streaming_anchors(anchors)", MAP_BUILDER)
        self.assertIn("_refresh_network_streaming_anchors()", MAP_BUILDER)
        self.assertRegex(STREAMER, r"anchor_limit := 3 if PerfOptimizer\.is_low_end\(\) else 11")

    def test_free_roam_server_damage_allows_player_versus_player(self):
        self.assertIn(
            "if GameState.game_mode != GameState.GameMode.FREE_ROAM and GameState.ALL_TEAMS.has(trusted_team) and trusted_team == victim_team:",
            NETWORK,
        )
        self.assertIn(
            "if GameState.game_mode != GameState.GameMode.FREE_ROAM and GameState.ALL_TEAMS.has(attacker_team) and attacker_team == _network_peer_team(target_peer_id):",
            NETWORK,
        )
        self.assertIn('"kind": "peer_damage"', NETWORK)

    def test_free_roam_creates_local_hostile_encounters_and_keeps_them_bounded(self):
        self.assertIn("func _maintain_free_roam_encounters()", MAP_BUILDER)
        self.assertIn("_spawn_open_world_bandit(anchor)", MAP_BUILDER)
        self.assertIn('bot.team = "red"', MAP_BUILDER)
        self.assertIn('bot.add_to_group', MAP_BUILDER) if 'bot.add_to_group' in MAP_BUILDER else self.assertIn('add_child(bot)', MAP_BUILDER)
        self.assertIn("if nearest > 1800.0", MAP_BUILDER)

    def test_free_roam_is_default_and_has_no_match_timer_or_scoreboard(self):
        self.assertIn("var game_mode: int = GameMode.FREE_ROAM", GAME_STATE)
        self.assertIn('cfg.set_value("profile", "mode", GameMode.FREE_ROAM)', GAME_STATE)
        self.assertIn('if GameState.game_mode != GameState.GameMode.FREE_ROAM:', MAP_BUILDER)
        self.assertIn('top_bar.visible = GameState.game_mode != GameState.GameMode.FREE_ROAM', HUD)

    def test_vehicle_offroad_physics_uses_real_osm_road_geometry(self):
        self.assertIn("func is_on_road_at_world_xy(world_xy: Vector2", ROADS)
        self.assertIn("points[i + 1] - a", ROADS)
        self.assertIn("distance_squared_to(a + segment * t)", ROADS)
        self.assertIn("func is_on_mapped_road(local_position: Vector3", STREAMER)
        self.assertIn('"is_on_mapped_road", global_position, 3.5', VEHICLES)
        self.assertIn("using_yemen_world", VEHICLES)
        self.assertIn("RoadBuilder.on_road", VEHICLES)  # احتياطي للخرائط القديمة فقط

    def test_player_has_stable_swimming_and_surface_stroke(self):
        self.assertIn('var is_swimming := bool(get_meta("is_swimming", false))', PLAYER)
        self.assertIn("velocity.y = move_toward(velocity.y, 0.0, 14.0 * delta)", PLAYER)
        self.assertIn("velocity.y = 3.2", PLAYER)
        self.assertIn("move_speed * (0.62 if is_swimming else 1.0)", PLAYER)
        self.assertIn("not is_swimming", PLAYER)

    def test_all_entry_points_are_locked_to_permanent_free_roam(self):
        self.assertIn("GameState.game_mode = GameState.GameMode.FREE_ROAM", MAIN_MENU)
        self.assertNotIn('_mk_cycle_row(_mode_lbl, "تغيير الطور"', MAIN_MENU)
        self.assertNotIn("_lan_mode_select", MAIN_MENU)
        self.assertNotIn('_mk_cycle_row(_dur_lbl, "مدة الجولة"', MAIN_MENU)
        self.assertNotIn('_mk_cycle_row(_target_lbl, "هدف القتل"', MAIN_MENU)
        self.assertIn('GameState.player_team = "blue"', MAP_BUILDER)
        self.assertIn("var MODES: Array = [\n\t[GameState.GameMode.FREE_ROAM", TITLE_SCREEN)
        self.assertIn("GameState.game_mode = GameState.GameMode.FREE_ROAM # عالم دائم بلا مؤقت أو نهاية جولة.", MAP_BUILDER)
        self.assertIn("mode_id != GameState.GameMode.FREE_ROAM", NETWORK)
        self.assertIn("game_mode = GameMode.FREE_ROAM", GAME_STATE)
        self.assertIn("if game_mode == GameMode.FREE_ROAM:", GAME_STATE)
        self.assertIn("match_active = true", GAME_STATE)

    def test_national_destination_map_has_full_country_water_dams_and_all_osm_roads(self):
        self.assertIn('const LAND_OUTLINE_PATH := "res://data/geo/yemen_land_outline.json"', MAP_SCREEN)
        self.assertIn('const HYDROGRAPHY_PATH := "res://data/geo/yemen_hydrography.json"', MAP_SCREEN)
        self.assertIn('const ROAD_TILE_INDEX_PATH := "res://data/geo/yemen_roads_map_index.json"', MAP_SCREEN)
        self.assertIn("func _draw_all_detail_map_roads()", MAP_SCREEN)
        self.assertIn("func _visible_road_tiles()", MAP_SCREEN)
        self.assertIn("for dam in GeoFeaturesCatalog.get_dams()", MAP_SCREEN)
        self.assertIn('"name": "البحر الأحمر"', MAP_SCREEN)
        self.assertIn('"name": "خليج عدن"', MAP_SCREEN)
        self.assertIn('"name": "بحر العرب"', MAP_SCREEN)

    def test_protocol_version_was_bumped_after_world_coordinate_change(self):
        self.assertIn('const GAME_VERSION := "8.0.53"', NETWORK)
        self.assertIn("const NETWORK_PROTOCOL_VERSION := 16", NETWORK)


if __name__ == "__main__":
    unittest.main()
