class_name YemenGeoProjection
extends RefCounted
## إسقاط مسافات جغرافي محلي متطابق مع أدوات استيراد Python، مركزه صنعاء.

const EARTH_RADIUS_M := 6371008.8
const ORIGIN_LAT_DEG := 15.3694
const ORIGIN_LON_DEG := 44.1910

static func lat_lon_to_xy(latitude_deg: float, longitude_deg: float) -> Vector2:
	var lat0 := deg_to_rad(ORIGIN_LAT_DEG)
	var lon0 := deg_to_rad(ORIGIN_LON_DEG)
	var lat := deg_to_rad(latitude_deg)
	var lon := deg_to_rad(longitude_deg)
	var delta_lon := wrapf(lon - lon0, -PI, PI)
	var cos_c := sin(lat0) * sin(lat) + cos(lat0) * cos(lat) * cos(delta_lon)
	var c := acos(clampf(cos_c, -1.0, 1.0))
	var scale := 1.0 if absf(c) < 0.000001 else c / maxf(sinf(c), 0.000001)
	var east := EARTH_RADIUS_M * scale * cos(lat) * sin(delta_lon)
	var north := EARTH_RADIUS_M * scale * (cos(lat0) * sin(lat) - sin(lat0) * cos(lat) * cos(delta_lon))
	return Vector2(east, north)

static func xy_to_lat_lon(east_m: float, north_m: float) -> Vector2:
	var lat0 := deg_to_rad(ORIGIN_LAT_DEG)
	var lon0 := deg_to_rad(ORIGIN_LON_DEG)
	var rho := Vector2(east_m, north_m).length()
	if rho < 0.001:
		return Vector2(ORIGIN_LAT_DEG, ORIGIN_LON_DEG)
	var c := rho / EARTH_RADIUS_M
	var sin_c := sin(c)
	var cos_c := cos(c)
	var lat := asin(clampf(cos_c * sin(lat0) + (north_m * sin_c * cos(lat0) / rho), -1.0, 1.0))
	var lon := lon0 + atan2(east_m * sin_c, rho * cos(lat0) * cos_c - north_m * sin(lat0) * sin_c)
	return Vector2(rad_to_deg(lat), rad_to_deg(lon))

static func tile_for_xy(world_xy: Vector2, tile_size_m: float = 1000.0) -> Vector2i:
	return Vector2i(floori(world_xy.x / tile_size_m), floori(world_xy.y / tile_size_m))

static func tile_key(tile: Vector2i) -> String:
	return "%d_%d" % [tile.x, tile.y]
