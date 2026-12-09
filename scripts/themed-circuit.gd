class_name ThemedCircuit
extends CircuitBuilder

# Builds one of the 8 themed tracks from TrackCatalog: applies its custom layout, bridges,
# surface palettes, sky/sun environment, and builds bespoke 3D landmarks and scenery.

@export var track_id: String = "space"

var theme_cfg: Dictionary = {}
var glow_st: SurfaceTool
var has_glow_geometry: bool = false
var tesco_shrub: Array

const TESCO_BLUE := Color(0.02, 0.30, 0.72)
const TESCO_RED := Color(0.88, 0.10, 0.15)
const TESCO_GLASS := Color(0.24, 0.39, 0.49)
const TESCO_FRAME := Color(0.48, 0.52, 0.55)
const TESCO_PARKING := [Rect2(23, -33, 21, 70), Rect2(61, -20, 18, 56)]
const TESCO_DELIVERY_YARD := Rect2(104, -25, 17, 64)

func _enter_tree() -> void:
	theme_cfg = TrackCatalog.get_config(track_id)
	if not theme_cfg.is_empty():
		theme_id = track_id
		points = theme_cfg["points"]
		finish_point = theme_cfg["finish_point"]
		grid_point = theme_cfg["grid_point"]
		pit_entry = theme_cfg.get("pit_entry", Vector2.ZERO)
		pit_exit = theme_cfg.get("pit_exit", Vector2.ZERO)
		pit_side = float(theme_cfg.get("pit_side", -1.0))
		bridge_spans = theme_cfg.get("bridges", [])
		sections_t = theme_cfg.get("sections_t", [])
		kickers_t = theme_cfg.get("kickers_t", [])
		whoops_t = theme_cfg.get("whoops_t", [])
		boost_pads_t = theme_cfg.get("boost_pads_t", [])
		fords_t = theme_cfg.get("fords_t", [])
		custom_palettes = theme_cfg.get("palettes", {})
		gate_names = theme_cfg.get("gate_names", {})
		gate_colours = theme_cfg.get("gate_colours", {})
		start_banner_text = str(theme_cfg.get("banner", "WRECK IT RACERS"))
		build_ground_mesh = bool(theme_cfg.get("build_ground_mesh", true))
		build_default_grandstand = bool(theme_cfg.get("build_default_grandstand", true))
		bridge_style = theme_cfg.get("bridge_style", {})
		barrier_style = theme_cfg.get("barrier_style", {})
		if theme_cfg.has("water_color"):
			water_color = theme_cfg["water_color"]
		scenery_seed = int(theme_cfg.get("seed", 11))
		auto_floor = true
	super()

func _ready() -> void:
	glow_st = SurfaceTool.new()
	glow_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	has_glow_geometry = false
	apply_environment()
	super()
	if has_glow_geometry:
		glow_st.generate_normals()
		var mesh_inst := add_mesh("ThemeGlow", glow_st, TrackMaterials.glow_material())
		mesh_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func apply_environment() -> void:
	var env_cfg: Dictionary = theme_cfg.get("env", {})
	var root := get_parent()
	if root == null:
		return
	GraphicsSettings.apply_to_scene(root, env_cfg, theme_id)
	AmbientWeather.attach_to(root, theme_id)

func add_glow_box(xform: Transform3D, size: Vector3, colour: Color) -> void:
	add_box(glow_st, xform, size, colour)
	has_glow_geometry = true

func ground_material() -> Material:
	var material := super() as ShaderMaterial
	if theme_id == "tesco":
		var lots := {
			"tesco_main_lot": TESCO_PARKING[0],
			"tesco_overflow_lot": TESCO_PARKING[1],
			"tesco_delivery_yard": TESCO_DELIVERY_YARD,
		}
		for parameter in lots:
			var area: Rect2 = lots[parameter]
			material.set_shader_parameter(parameter, Vector4(area.position.x, area.position.y, area.end.x, area.end.y))
	return material

# Per-cell themed procedural scenery (replaces generic pines/rocks from base CircuitBuilder)
func place_theme_scenery(st: SurfaceTool, ground: Vector3, i: int, clear: float, max_height: float, roll: float) -> bool:
	match theme_id:
		"monza":
			if roll < 0.24 and clear > 5.0 and max_height > 4.8:
				add_round_tree(st, ground, rng.randf_range(0.95, 1.45))
			elif roll < 0.34 and clear > 6.0 and max_height > 5.2:
				add_pine(st, ground, rng.randf_range(0.85, 1.3), false)
			elif roll < 0.39 and clear < 6.0 and curvy(i):
				add_tyre_stack(st, ground)
			elif roll < 0.43 and clear > 3.5 and max_height > 4.2:
				add_f1_flag(st, ground, [Color(0.0, 0.56, 0.28), Color(0.95, 0.95, 0.94), Color(0.86, 0.13, 0.10)])
			elif roll < 0.46 and clear > 4.5 and clear < 11.0 and max_height > 3.0:
				add_f1_marshal_post(st, ground, Color(0.86, 0.13, 0.10))
			return true
		"brazil":
			if roll < 0.18 and clear > 5.0 and max_height > 5.0:
				add_palm_tree(st, ground, rng.randf_range(0.9, 1.35))
			elif roll < 0.31 and clear > 5.5 and max_height > 4.8:
				add_round_tree(st, ground, rng.randf_range(0.9, 1.35))
			elif roll < 0.36 and clear < 6.0 and curvy(i):
				add_tyre_stack(st, ground)
			elif roll < 0.41 and clear > 3.5 and max_height > 4.2:
				add_f1_flag(st, ground, [Color(0.0, 0.60, 0.25), Color(1.0, 0.82, 0.08), Color(0.05, 0.28, 0.72)])
			elif roll < 0.44 and clear > 4.5 and clear < 11.0 and max_height > 3.0:
				add_f1_marshal_post(st, ground, Color(0.0, 0.60, 0.25))
			return true
		"space":
			if roll < 0.055 and max_height > 4.0:
				add_space_tower(st, ground, rng.randf_range(0.85, 1.3))
			elif roll < 0.11:
				add_crystal_cluster(st, ground, Color(0.18, 0.88, 1.0) if rng.randf() < 0.5 else Color(0.88, 0.25, 0.96), rng.randf_range(0.7, 1.3))
			elif roll < 0.145 and clear > 8.0 and max_height > 4.0:
				add_space_dome(st, ground)
			return true
		"tesco":
			var spot := Vector2(ground.x, ground.z)
			if Rect2(-30, -32, 23, 72).has_point(spot) or Rect2(11, -10, 12, 36).has_point(spot):
				return true
			if TESCO_DELIVERY_YARD.grow(2.0).has_point(spot):
				return true
			for car_park in TESCO_PARKING:
				if car_park.grow(2.0).has_point(spot):
					return true
			if roll < 0.040 and clear > 4.0 and max_height > 6.5:
				add_floodlight_pole(st, ground)
			elif roll < 0.12 and clear < 6.0:
				add_traffic_cone(st, ground)
			elif roll < 0.17 and clear > 7.0:
				add_hedgerow(st, ground)
			return true
		"volcano":
			if roll < 0.13 and max_height > 4.5:
				add_obsidian_spire(st, ground, rng.randf_range(0.8, 1.6))
			elif roll < 0.22:
				add_rock(st, ground, Vector3(1.1, 0.8, 1.1) * rng.randf_range(0.6, 1.4), Color(0.16, 0.13, 0.14).lightened(rng.randf() * 0.08))
			elif roll < 0.26:
				add_glow_box(Transform3D(Basis(Vector3.UP, rng.randf() * TAU), ground + Vector3(0, 0.25, 0)), Vector3(0.9, 0.5, 0.9), Color(1.0, 0.42, 0.06))
			return true
		"neon_tokyo":
			if roll < 0.14 and clear > 6.5 and max_height > 8.0:
				add_skyscraper(st, ground, clear)
			elif roll < 0.20 and clear < 6.0 and max_height > 5.5:
				add_streetlamp(st, ground, i)
			elif roll < 0.24 and clear > 4.0 and max_height > 4.0:
				add_neon_kiosk(st, ground)
			return true
		"egypt":
			if roll < 0.09 and max_height > 4.8:
				add_palm_tree(st, ground, rng.randf_range(0.85, 1.3))
			elif roll < 0.13 and clear > 6.0 and max_height > 6.0:
				add_obelisk(st, ground, rng.randf_range(0.9, 1.35))
			elif roll < 0.17 and clear > 4.5 and max_height > 4.0:
				add_temple_pillar(st, ground)
			elif roll < 0.23:
				add_rock(st, ground, Vector3(1.0, 0.65, 1.0) * rng.randf_range(0.5, 1.2), SANDSTONE[rng.randi() % 3])
			return true
		"candy":
			if roll < 0.13 and max_height > 4.5:
				add_lollipop(st, ground, rng.randf_range(0.85, 1.35))
			elif roll < 0.19 and max_height > 4.2:
				add_candy_cane(st, ground, rng.randf_range(0.85, 1.25))
			elif roll < 0.23 and clear > 7.5 and max_height > 5.0:
				add_gingerbread_house(st, ground)
			elif roll < 0.27 and clear > 4.5 and max_height > 3.0:
				add_cupcake(st, ground)
			elif roll < 0.34:
				var gum_cols := [Color(1.0, 0.35, 0.6), Color(0.35, 0.9, 0.7), Color(1.0, 0.85, 0.25), Color(0.65, 0.45, 1.0)]
				add_cone(st, ground, 0.65, 0.2, 0.85, 8, gum_cols[rng.randi() % gum_cols.size()])
			return true
		"glacier":
			if roll < 0.32 and max_height > 4.5:
				add_pine(st, ground, rng.randf_range(0.9, 1.35), true)
			elif roll < 0.37 and clear > 7.5 and max_height > 5.5:
				add_ski_chalet(st, ground)
			elif roll < 0.43 and max_height > 3.5:
				add_crystal_cluster(st, ground, Color(0.52, 0.88, 1.0), rng.randf_range(0.8, 1.4))
			elif roll < 0.48 and clear < 6.0 and max_height > 2.2:
				add_slalom_flag(st, ground)
			elif roll < 0.51 and max_height > 2.0:
				add_snowman(st, ground)
			return true
		"jungle":
			if roll < 0.22 and max_height > 5.0:
				add_palm_tree(st, ground, rng.randf_range(0.95, 1.45))
			elif roll < 0.38:
				add_jungle_fern(st, ground, rng.randf_range(0.85, 1.4))
			elif roll < 0.43 and clear > 5.5 and max_height > 4.5:
				add_tiki_totem(st, ground)
			elif roll < 0.50:
				add_rock(st, ground, Vector3(1.1, 0.75, 1.1) * rng.randf_range(0.7, 1.4), Color(0.34, 0.42, 0.32).darkened(rng.randf() * 0.15))
			return true
	return false

# Hero landmarks, sky features, track-specific architectural props
func build_theme_extras() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	match theme_id:
		"monza":
			build_monza_landmarks(st)
		"brazil":
			build_brazil_landmarks(st)
		"space":
			build_space_landmarks(st)
		"tesco":
			build_tesco_landmarks(st)
		"volcano":
			build_volcano_landmarks(st)
		"neon_tokyo":
			build_neon_landmarks(st)
		"egypt":
			build_egypt_landmarks(st)
		"candy":
			build_candy_landmarks(st)
		"glacier":
			build_glacier_landmarks(st)
		"jungle":
			build_jungle_landmarks(st)
	st.generate_normals()
	add_mesh("ThemeLandmarks", st, flat_material())

# ==============================================================================
# 1. SPACE — STARLIGHT ORBIT
# ==============================================================================
func build_space_landmarks(st: SurfaceTool) -> void:
	# Dark lunar abyss floor far below so the orbital highway floats in deep space
	var area: Rect2 = bounds.grow(110.0)
	var abyss := Vector3(area.get_center().x, -14.5, area.get_center().y)
	add_box(st, Transform3D(Basis(), abyss), Vector3(area.size.x, 1.0, area.size.y), Color(0.03, 0.04, 0.09))

	# Sleek sci-fi underside deck & glowing neon trim along the flat orbital road sections
	for i in range(0, count, 2):
		if bridge_h[i] > 0.1:
			continue
		var nxt: int = loop_index(i + 2)
		var p0 := Vector3(path[i].x, VISUAL_Y, path[i].z)
		var p1 := Vector3(path[nxt].x, VISUAL_Y, path[nxt].z)
		var seg: Vector3 = p1 - p0
		if seg.length() < 0.05:
			continue
		var mid: Vector3 = (p0 + p1) * 0.5
		var basis := Basis.looking_at(seg.normalized(), Vector3.UP)
		var w: float = left_w[i] + right_w[i] + 1.0
		var lat_mid: float = (right_w[i] - left_w[i]) * 0.5
		add_box(st, Transform3D(basis, mid + basis.x * lat_mid - Vector3(0, 0.55, 0)), Vector3(w, 0.9, seg.length() + 0.15), Color(0.12, 0.15, 0.24))
		for side in [-1.0, 1.0]:
			var off: float = (right_w[i] if side > 0.0 else left_w[i]) + 0.55
			var col: Color = Color(0.16, 0.92, 1.0) if side > 0.0 else Color(0.95, 0.24, 0.88)
			add_glow_box(Transform3D(basis, mid + rights[i] * side * off + Vector3(0, 0.12, 0)), Vector3(0.2, 0.14, seg.length() + 0.15), col)

	# Glowing starfield scattered around the sky and abyss
	var c := bounds.get_center()
	for s in 240:
		var sx: float = c.x + rng.randf_range(-170.0, 170.0)
		var sz: float = c.y + rng.randf_range(-170.0, 170.0)
		var sy: float = rng.randf_range(-13.0, -5.0) if s % 2 == 0 else rng.randf_range(16.0, 62.0)
		var sz_star: float = rng.randf_range(0.35, 0.95)
		var star_col: Color = [Color(0.9, 0.96, 1.0), Color(0.6, 0.85, 1.0), Color(1.0, 0.88, 0.72), Color(0.9, 0.65, 1.0)][s % 4]
		add_glow_box(Transform3D(Basis(), Vector3(sx, sy, sz)), Vector3.ONE * sz_star, star_col)

	# Giant Ringed Planet & Moon floating in the distant northern cosmos (opposite camera dir)
	var planet_pos := Vector3(c.x - 95.0, 32.0, c.y - 95.0)
	var planet := MeshInstance3D.new()
	var psphere := SphereMesh.new()
	psphere.radius = 24.0
	psphere.height = 48.0
	psphere.radial_segments = 48
	psphere.rings = 24
	psphere.material = TrackMaterials.planet_material()
	planet.mesh = psphere
	planet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	planet.position = planet_pos
	add_child(planet)

	var ring := MeshInstance3D.new()
	var rmesh := TorusMesh.new()
	rmesh.inner_radius = 29.0
	rmesh.outer_radius = 40.0
	rmesh.rings = 64
	rmesh.ring_segments = 12
	rmesh.material = TrackMaterials.planet_ring_material()
	ring.mesh = rmesh
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ring.scale = Vector3(1.0, 0.08, 1.0)
	ring.rotation_degrees = Vector3(24.0, 18.0, -16.0)
	planet.add_child(ring)

	# Glowing silver Moon on the opposite far flank
	var moon := MeshInstance3D.new()
	var msphere := SphereMesh.new()
	msphere.radius = 12.0
	msphere.height = 24.0
	var mmat := StandardMaterial3D.new()
	mmat.albedo_color = Color(0.86, 0.90, 0.96)
	mmat.emission_enabled = true
	mmat.emission = Color(0.55, 0.65, 0.82)
	mmat.emission_energy_multiplier = 0.45
	msphere.material = mmat
	moon.mesh = msphere
	moon.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	moon.position = Vector3(c.x + 115.0, 26.0, c.y - 80.0)
	add_child(moon)

	# Subtle electric-cyan orbital beacon light pools along the track
	for t_l in [0.0, 0.25, 0.50, 0.75]:
		var idx: int = index_at_t(t_l)
		_add_accent_light(path[idx] + Vector3(0, VISUAL_Y + heights[idx] + 4.8, 0), Color(0.22, 0.88, 1.0), 1.8, 22.0)

# ==============================================================================
# 2. TESCO CAR PARK — BRITISH SUPERSTORE & MULTI-STOREY RAMP
# ==============================================================================
func build_tesco_landmarks(st: SurfaceTool) -> void:
	var cladding := SurfaceTool.new()
	cladding.begin(Mesh.PRIMITIVE_TRIANGLES)
	cladding.set_smooth_group(-1)
	var glass := SurfaceTool.new()
	glass.begin(Mesh.PRIMITIVE_TRIANGLES)
	glass.set_smooth_group(-1)
	var paving := SurfaceTool.new()
	paving.begin(Mesh.PRIMITIVE_TRIANGLES)
	paving.set_smooth_group(-1)
	var wall_white := Color(0.81, 0.83, 0.84)
	var roof_grey := Color(0.36, 0.39, 0.44)

	var store_x: float = -21.0
	var store_z: float = 4.0
	var store_len: float = 64.0
	var store_depth: float = 16.0
	var store_h: float = 8.4
	var store_base := Vector3(store_x, VISUAL_Y, store_z)
	add_box(paving, Transform3D(Basis(), Vector3(-11.0, VISUAL_Y + 0.02, store_z)), Vector3(6.5, 0.06, store_len + 8.0), Color(0.62, 0.63, 0.64))
	add_box(cladding, Transform3D(Basis(), store_base + Vector3(0, store_h * 0.5, 0)), Vector3(store_depth, store_h, store_len), wall_white)
	add_box(cladding, Transform3D(Basis(), store_base + Vector3(0, store_h + 0.16, 0)), Vector3(store_depth + 0.8, 0.32, store_len + 0.8), roof_grey)
	for hz in [-18.0, -4.0, 10.0, 22.0]:
		var unit := store_base + Vector3(-2, store_h + 0.75, hz)
		add_box(st, Transform3D(Basis(), unit), Vector3(3.4, 0.9, 2.6), TESCO_FRAME)
		for slat in 5:
			add_box(st, Transform3D(Basis(), unit + Vector3(1.71, slat * 0.12 - 0.24, 0)), Vector3(0.05, 0.045, 2.15), roof_grey.darkened(0.35))
		add_cone(st, unit + Vector3(0, 0.44, 0), 0.74, 0.74, 0.035, 16, roof_grey)
		for strip in [-0.32, 0.0, 0.32]:
			add_box(st, Transform3D(Basis(), unit + Vector3(0, 0.49, strip)), Vector3(1.25, 0.04, 0.055), TESCO_FRAME)
	var front_x: float = store_x + store_depth * 0.5
	add_box(cladding, Transform3D(Basis(), Vector3(front_x + 0.15, VISUAL_Y + 6.9, store_z)), Vector3(0.35, 2.2, store_len + 0.4), TESCO_BLUE)
	add_box(st, Transform3D(Basis(), Vector3(front_x + 0.28, VISUAL_Y + 5.75, store_z)), Vector3(0.25, 0.14, store_len + 0.4), TESCO_RED)
	add_box(st, Transform3D(Basis(), Vector3(front_x + 0.35, VISUAL_Y + 6.92, store_z)), Vector3(0.25, 2.26, 17.0), Color(0.98, 0.98, 0.99))
	for stripe in 5:
		add_box(st, Transform3D(Basis(), Vector3(front_x + 0.51, VISUAL_Y + 6.20, store_z + 0.9 + stripe * 1.22)), Vector3(0.08, 0.10, 0.91), TESCO_BLUE)

	var front := Transform3D(Basis(), Vector3(front_x, VISUAL_Y, store_z))
	add_box(st, front.translated_local(Vector3(0.08, 0.34, 0)), Vector3(0.3, 0.68, store_len), roof_grey)
	for wz in [-24.0, -15.0, 15.0, 24.0]:
		add_tesco_windows(st, glass, front.translated_local(Vector3(0.21, 0.70, wz)), 7.2, 3.6, 4)
	var lobby := front.translated_local(Vector3(3.35, 0, 0))
	add_tesco_windows(st, glass, lobby, 14.4, 3.9, 8)
	for z in [-1.8, 1.8]:
		add_box(st, lobby.translated_local(Vector3(0.15, 1.07, z)), Vector3(0.09, 0.10, 1.42), TESCO_FRAME)
		add_box(st, lobby.translated_local(Vector3(0.12, 0.18, z)), Vector3(0.10, 0.28, 1.72), TESCO_FRAME.darkened(0.18))
	for side in [-1.0, 1.0]:
		var return_wall := Transform3D(Basis(Vector3.UP, -PI * 0.5 * side), front * Vector3(1.71, 0, 7.2 * side))
		add_tesco_windows(st, glass, return_wall, 3.35, 3.9, 2)
	for dz in [-6.8, -3.6, 3.6, 6.8]:
		add_cone(st, lobby * Vector3(0.85, 0.06, dz), 0.09, 0.09, 0.92, 12, TESCO_FRAME)
	add_box(cladding, front.translated_local(Vector3(1.97, 4.18, 0)), Vector3(4.2, 0.30, 15.4), TESCO_BLUE)
	add_box(st, front.translated_local(Vector3(3.81, 3.97, 0)), Vector3(0.36, 0.14, 15.2), roof_grey)
	var tesco_lbl := make_label("TESCO", 170, 0.013, TESCO_RED)
	tesco_lbl.transform = Transform3D(Basis.looking_at(Vector3.LEFT, Vector3.UP), Vector3(front_x + 0.62, VISUAL_Y + 7.04, store_z + 3.4))
	add_child(tesco_lbl)
	var extra_lbl := make_label("extra", 130, 0.012, TESCO_BLUE)
	extra_lbl.transform = Transform3D(Basis.looking_at(Vector3.LEFT, Vector3.UP), Vector3(front_x + 0.62, VISUAL_Y + 6.96, store_z - 4.1))
	add_child(extra_lbl)
	var entrance := make_label("ENTRANCE", 64, 0.006, Color.WHITE)
	entrance.transform = Transform3D(Basis.looking_at(Vector3.LEFT, Vector3.UP), lobby.origin + Vector3(0.76, 4.17, 0))
	add_child(entrance)

	var canopy_x: float = 16.5
	var canopy_z: float = 8.0
	add_box(cladding, Transform3D(Basis(), Vector3(canopy_x, VISUAL_Y + 5.12, canopy_z)), Vector3(11.0, 0.72, 34.0), TESCO_BLUE)
	add_box(st, Transform3D(Basis(), Vector3(canopy_x, VISUAL_Y + 4.73, canopy_z)), Vector3(11.1, 0.10, 34.1), TESCO_RED)
	add_box(st, Transform3D(Basis(), Vector3(canopy_x, VISUAL_Y + 4.65, canopy_z)), Vector3(10.8, 0.12, 33.8), wall_white)
	for z in range(-7, 25, 4):
		for x in [canopy_x - 3.4, canopy_x + 3.4]:
			add_glow_box(Transform3D(Basis(), Vector3(x, VISUAL_Y + 4.57, float(z))), Vector3(0.25, 0.06, 1.30), Color(0.9, 0.94, 1.0))
	for px in [canopy_x - 4.6, canopy_x + 4.6]:
		for pz in [canopy_z - 14.0, canopy_z, canopy_z + 14.0]:
			var post := Vector3(px, VISUAL_Y, pz)
			add_cone(st, post, 0.24, 0.24, 4.8, 12, wall_white)
			add_cone(st, post, 0.34, 0.30, 0.57, 12, TESCO_BLUE)
	var petrol_lbl := make_label("TESCO PETROL  ·  CLICK + COLLECT", 84, 0.010, Color.WHITE)
	petrol_lbl.transform = Transform3D(Basis.looking_at(Vector3.RIGHT, Vector3.UP), Vector3(canopy_x - 5.65, VISUAL_Y + 5.2, canopy_z))
	add_child(petrol_lbl)

	build_tesco_parking(st)
	# Yellow speed-bump stripes on the road at the whoops
	for w in whoops_t:
		var at: int = index_at_t(float(w["t"]))
		for bump in int(w["count"]):
			var idx: int = loop_index(at + int(bump * WHOOP_GAP))
			var a := cross_section(idx, true)
			var b := cross_section(loop_index(idx + 1), true)
			var lift := Vector3.UP * 0.018
			st.set_color(Color(1.0, 0.80, 0.08))
			for lane in range(3, 9):
				add_quad(st, a[lane] + lift, b[lane] + lift, b[lane + 1] + lift, a[lane + 1] + lift)

	# Loading bays for the lorries on the east side.
	for lorry_z in [-18.0, 6.0, 30.0]:
		var lp := Vector3(TESCO_DELIVERY_YARD.get_center().x, VISUAL_Y, lorry_z)
		if min_clearance_2d(lp, 2) > 4.0:
			add_tesco_lorry(st, lp, PI * 0.5)
			var paint := Color(0.86, 0.71, 0.32)
			for side in [-1.0, 1.0]:
				add_box(st, Transform3D(Basis(), lp + Vector3(0, -0.02, side * 2.1)), Vector3(13.5, 0.01, 0.13), paint)
			add_box(st, Transform3D(Basis(), lp + Vector3(-6.7, -0.02, 0)), Vector3(0.13, 0.01, 4.2), paint)

	# Yellow-and-black Height Restriction Bar before the Level 2 Multi-Storey Ramp Bridge!
	if not bridge_spans.is_empty():
		var br_i: int = loop_index(index_at_t(float(bridge_spans[0]["start_t"])) - 3)
		var f: Vector3 = tangents[br_i]
		var basis := Basis.looking_at(f, Vector3.UP)
		var lp: Vector3 = path[br_i] - rights[br_i] * (left_w[br_i] + 1.0)
		var rp: Vector3 = path[br_i] + rights[br_i] * (right_w[br_i] + 1.0)
		for post in [lp, rp]:
			add_box(st, Transform3D(basis, post + Vector3(0, VISUAL_Y + 2.3, 0)), Vector3(0.32, 4.6, 0.32), YELLOW)
		var bar_mid: Vector3 = (lp + rp) * 0.5 + Vector3(0, VISUAL_Y + 4.3, 0)
		var bar_w: float = lp.distance_to(rp) + 0.5
		add_box(st, Transform3D(basis, bar_mid), Vector3(bar_w, 0.65, 0.25), YELLOW)
		var warn := make_label("MAX HEIGHT 2.1M  ·  MULTI-STOREY", 60, 0.008, INK)
		warn.transform = Transform3D(Basis.looking_at(-f, Vector3.UP), bar_mid + f * 0.16)
		add_child(warn)

	for surface in [[cladding, "TescoCladding", TrackMaterials.Finish.CLADDING],
			[glass, "TescoGlass", TrackMaterials.Finish.GLASS], [paving, "TescoPaving", TrackMaterials.Finish.PAVING]]:
		var surface_tool: SurfaceTool = surface[0]
		surface_tool.generate_normals()
		add_mesh(surface[1], surface_tool, TrackMaterials.structure_material("tesco", TESCO_BLUE, surface[2]))

func add_tesco_windows(st: SurfaceTool, glass: SurfaceTool, xf: Transform3D, length: float, height: float, panes: int) -> void:
	var step := length / panes
	for pane in panes:
		var z := (pane + 0.5) * step - length * 0.5
		var tint := TESCO_GLASS.lightened(0.035 * (pane % 3))
		add_box(glass, xf.translated_local(Vector3(0, height * 0.5, z)), Vector3(0.12, height, step - 0.08), tint)
	for pane in panes + 1:
		var z := pane * step - length * 0.5
		add_box(st, xf.translated_local(Vector3(0.045, height * 0.5, z)), Vector3(0.18, height + 0.10, 0.09), TESCO_FRAME)
	for y in [0.025, height * 0.72, height - 0.025]:
		add_box(st, xf.translated_local(Vector3(0.05, y, 0)), Vector3(0.18, 0.075, length + 0.09), TESCO_FRAME)

func add_pit_garage_details(st: SurfaceTool, rear: Transform3D, length: float) -> void:
	if theme_id != "tesco":
		return
	add_box(st, rear.translated_local(Vector3(0, 0.26, 0.04)), Vector3(length, 0.52, 0.12), TESCO_FRAME)
	add_box(st, rear.translated_local(Vector3(0, 2.72, 0.04)), Vector3(length, 0.42, 0.12), TESCO_BLUE)
	add_box(st, rear.translated_local(Vector3(0, 0.99, 0.06)), Vector3(1.02, 1.98, 0.13), TESCO_FRAME)
	add_box(st, rear.translated_local(Vector3(0, 1.06, 0.13)), Vector3(0.85, 1.80, 0.04), TESCO_GLASS)
	add_box(st, rear.translated_local(Vector3(0.27, 0.92, 0.16)), Vector3(0.06, 0.16, 0.04), TESCO_FRAME)
	for panel in [-0.32, 0.32]:
		add_box(st, rear.translated_local(Vector3(length * panel, 1.74, 0.05)), Vector3(0.88, 0.68, 0.08), TESCO_GLASS)
		add_box(st, rear.translated_local(Vector3(length * panel, 1.42, 0.10)), Vector3(0.95, 0.065, 0.12), TESCO_FRAME)

func build_tesco_parking(st: SurfaceTool) -> void:
	var parking_rng := RandomNumberGenerator.new()
	parking_rng.seed = scenery_seed
	var stripe := Color(0.82, 0.83, 0.80)
	for lot in TESCO_PARKING:
		var street_x: float = lot.get_center().x
		for side in [-1.0, 1.0]:
			var bay_x: float = street_x + (lot.size.x * 0.5 - 3.5) * side
			var start_z: float = lot.position.y + 4.0
			var last_bay := -2
			for bay in int((lot.size.y - 8.0) / 2.8):
				var at := Vector3(bay_x, VISUAL_Y, start_z + bay * 2.8)
				if min_clearance_2d(at, 2) < 3.5:
					continue
				# Meet the back line at its inner edge without stacking coplanar paint.
				var line := at + Vector3(-side * 0.0425, -0.02, -1.4)
				if bay > last_bay + 1:
					add_box(st, Transform3D(Basis(), line), Vector3(4.715, 0.01, 0.11), stripe)
				add_box(st, Transform3D(Basis(), line + Vector3(0, 0, 2.8)), Vector3(4.715, 0.01, 0.11), stripe)
				add_box(st, Transform3D(Basis(), at + Vector3(side * 2.37, -0.02, 0)), Vector3(0.11, 0.01, 2.8), stripe)
				last_bay = bay
				var occupied := parking_rng.randf()
				if occupied < 0.47:
					var yaw: float = -side * PI * 0.5
					if parking_rng.randf() < 0.23:
						yaw += PI
					add_parked_car(st, at, yaw, parking_rng)
		var trolley_bay := Vector3(street_x, VISUAL_Y, lot.end.y - 3.0)
		if min_clearance_2d(trolley_bay, 2) > 4.0:
			add_trolley_shelter(st, trolley_bay)
		for n in 6:
			var crossing := Vector3(street_x - 2.25 + n * 0.9, VISUAL_Y - 0.018, lot.position.y + 1.0)
			if min_clearance_2d(crossing, 2) > 2.0:
				add_box(st, Transform3D(Basis(), crossing), Vector3(0.40, 0.012, 2.35), stripe)

func add_tesco_lorry(st: SurfaceTool, pos: Vector3, yaw: float) -> void:
	var xf := Transform3D(Basis(Vector3.UP, yaw), pos)
	add_box(st, xf * Transform3D(Basis(), Vector3(0, 2.2, -1.6)), Vector3(2.6, 3.2, 8.8), Color(0.95, 0.96, 0.98))
	add_box(st, xf.translated_local(Vector3(0, 0.55, -0.65)), Vector3(2.1, 0.42, 10.8), INK)
	add_box(st, xf.translated_local(Vector3(0, 1.3, -1.6)), Vector3(2.64, 0.20, 8.82), TESCO_BLUE)
	add_box(st, xf.translated_local(Vector3(0, 1.60, -1.6)), Vector3(2.64, 0.10, 8.82), TESCO_RED)
	for side in [-1.0, 1.0]:
		for end in [-5.96, 2.78]:
			add_box(st, xf.translated_local(Vector3(side * 1.29, 2.23, end)), Vector3(0.10, 3.18, 0.08), TESCO_FRAME)
		var logo := make_label("TESCO", 105, 0.010, TESCO_RED)
		logo.transform = xf * Transform3D(Basis.looking_at(Vector3.LEFT * side, Vector3.UP), Vector3(side * 1.34, 2.60, -1.60))
		add_child(logo)
	for x in [-0.68, 0.0, 0.68]:
		add_box(st, xf.translated_local(Vector3(x, 2.22, -6.02)), Vector3(0.055, 3.04, 0.05), TESCO_FRAME)
	var cab := xf.translated_local(Vector3(0, 0, 4.12))
	add_tesco_loft(st, cab, Vector3(1.20, 0.48, 1.20), Vector3(1.16, 2.92, 1.08), 0.24, TESCO_BLUE)
	add_tesco_loft(st, cab, Vector3(1.17, 1.66, 1.12), Vector3(1.125, 2.55, 1.109), 0.19, TESCO_GLASS.darkened(0.37))
	add_box(st, cab.translated_local(Vector3(0, 1.10, 1.21)), Vector3(1.26, 0.57, 0.08), INK)
	for row in 4:
		add_box(st, cab.translated_local(Vector3(0, 0.9 + row * 0.13, 1.26)), Vector3(1.19, 0.044, 0.04), TESCO_FRAME)
	for side in [-1.0, 1.0]:
		add_box(st, cab.translated_local(Vector3(side * 0.84, 0.81, 1.20)), Vector3(0.32, 0.19, 0.12), Color(0.89, 0.92, 0.90))
		add_box(st, cab.translated_local(Vector3(side * 1.30, 2.03, 0.73)), Vector3(0.32, 0.28, 0.14), INK)
		for z in [-4.7, -3.5, 2.95, 4.64]:
			add_tesco_wheel(st, xf, side, 1.14, z, 0.52, 0.32)

# ==============================================================================
# 3. VOLCANO — MAGMA CALDERA
# ==============================================================================
func build_volcano_landmarks(st: SurfaceTool) -> void:
	# Animated flowing molten lava pools flanking the caldera
	var c := bounds.get_center()
	var lava_st := SurfaceTool.new()
	lava_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var has_lava: bool = false
	var lava_spots: Array[Vector3] = [
		Vector3(c.x + 42.0, VISUAL_Y + 0.03, c.y + 8.0),
		Vector3(c.x - 16.0, VISUAL_Y + 0.03, c.y + 22.0),
		Vector3(c.x + 12.0, VISUAL_Y + 0.03, c.y - 34.0),
	]
	for spot in lava_spots:
		if min_clearance_2d(spot, 2) > 6.0:
			add_box(lava_st, Transform3D(Basis(Vector3.UP, rng.randf() * TAU), spot), Vector3(16.0, 0.08, 14.0), Color(1.0, 0.45, 0.08))
			has_lava = true
			_add_accent_light(spot + Vector3(0, 3.2, 0), Color(1.0, 0.36, 0.06), 2.4, 24.0)

	# Three colossal smoking volcano cones ringing the outer horizon
	var cones: Array = [
		[Vector3(c.x - 90.0, VISUAL_Y - 1.0, c.y - 85.0), 42.0, 12.0, 38.0],
		[Vector3(c.x + 110.0, VISUAL_Y - 1.0, c.y - 70.0), 36.0, 10.0, 32.0],
		[Vector3(c.x + 25.0, VISUAL_Y - 1.0, c.y + 115.0), 34.0, 9.0, 28.0],
	]
	for vc in cones:
		var pos: Vector3 = vc[0]
		add_cone(st, pos, float(vc[1]), float(vc[2]), float(vc[3]), 11, Color(0.18, 0.13, 0.14))
		add_box(lava_st, Transform3D(Basis(), pos + Vector3(0, float(vc[3]) - 0.5, 0)), Vector3(float(vc[2]) * 1.45, 1.0, float(vc[2]) * 1.45), Color(1.0, 0.42, 0.05))
		has_lava = true

	if has_lava:
		lava_st.generate_normals()
		var lava_mesh := add_mesh("VolcanoLava", lava_st, TrackMaterials.lava_material())
		lava_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

# ==============================================================================
# 4. NEON TOKYO — CYBERPUNK EXPRESSWAY
# ==============================================================================
func build_neon_landmarks(st: SurfaceTool) -> void:
	# Glowing cyber-neon edge lines running along the entire Tokyo expressway
	for i in range(0, count, 2):
		if bridge_h[i] > 0.1:
			continue
		var nxt: int = loop_index(i + 2)
		var p0 := Vector3(path[i].x, VISUAL_Y + heights[i], path[i].z)
		var p1 := Vector3(path[nxt].x, VISUAL_Y + heights[nxt], path[nxt].z)
		var seg: Vector3 = p1 - p0
		if seg.length() < 0.05:
			continue
		var mid: Vector3 = (p0 + p1) * 0.5
		var basis := Basis.looking_at(seg.normalized(), Vector3.UP)
		for side in [-1.0, 1.0]:
			var off: float = (right_w[i] if side > 0.0 else left_w[i]) + 0.55
			var col: Color = Color(0.08, 0.95, 1.0) if side > 0.0 else Color(1.0, 0.16, 0.66)
			add_glow_box(Transform3D(basis, mid + rights[i] * side * off + Vector3(0, 0.88, 0)), Vector3(0.16, 0.14, seg.length() + 0.12), col)

	# Iconic Neon Tokyo overhead signs along the expressway
	var signs: Array = [
		[0.12, "TOKYO DRIFT", Color(0.08, 0.95, 1.0)],
		[0.27, "NITRO 24H", Color(1.0, 0.18, 0.66)],
		[0.82, "SHIBUYA RUN", Color(1.0, 0.82, 0.15)],
	]
	for entry in signs:
		var i: int = index_at_t(float(entry[0]))
		var f: Vector3 = tangents[i]
		var basis := Basis.looking_at(f, Vector3.UP)
		var y0: float = VISUAL_Y + heights[i]
		var lp: Vector3 = path[i] - rights[i] * (left_w[i] + 1.2)
		var rp: Vector3 = path[i] + rights[i] * (right_w[i] + 1.2)
		for post in [lp, rp]:
			add_box(st, Transform3D(basis, post + Vector3(0, y0 + 2.6, 0)), Vector3(0.35, 5.2, 0.35), Color(0.18, 0.20, 0.28))
		var top: Vector3 = (lp + rp) * 0.5 + Vector3(0, y0 + 4.8, 0)
		var w: float = lp.distance_to(rp) + 0.6
		add_box(st, Transform3D(basis, top), Vector3(w, 1.15, 0.24), Color(0.06, 0.07, 0.14))
		add_glow_box(Transform3D(basis, top - Vector3(0, 0.64, 0)), Vector3(w, 0.14, 0.28), entry[2])
		var lbl := make_label(str(entry[1]), 82, 0.0095, entry[2])
		lbl.transform = Transform3D(Basis.looking_at(-f, Vector3.UP), top + f * 0.16)
		add_child(lbl)
		# Cast live colored neon gantry glow onto wet asphalt puddles & passing car hoods
		_add_accent_light(top - Vector3(0, 1.4, 0), entry[2], 2.8, 22.0)

	# Extra atmospheric cyber-neon light pools at start line & mid-circuit
	_add_accent_light(path[finish_index] + Vector3(0, VISUAL_Y + 4.4, 0), Color(0.14, 0.92, 1.0), 2.4, 22.0)
	_add_accent_light(path[index_at_t(0.54)] + Vector3(0, VISUAL_Y + heights[index_at_t(0.54)] + 4.4, 0), Color(1.0, 0.18, 0.68), 2.4, 22.0)

# ==============================================================================
# 5. EGYPT — PHARAOH'S DUNES
# ==============================================================================
func build_egypt_landmarks(st: SurfaceTool) -> void:
	var c := bounds.get_center()
	# Three monumental Golden Pyramids on the outer desert horizon
	var pyramids: Array = [
		[Vector3(c.x - 82.0, VISUAL_Y - 0.5, c.y - 72.0), 34.0, 28.0],
		[Vector3(c.x - 32.0, VISUAL_Y - 0.5, c.y - 94.0), 25.0, 21.0],
		[Vector3(c.x + 104.0, VISUAL_Y - 0.5, c.y - 68.0), 28.0, 23.0],
	]
	for pyr in pyramids:
		var pos: Vector3 = pyr[0]
		var r: float = float(pyr[1])
		var h: float = float(pyr[2])
		add_cone(st, pos, r, 0.0, h, 4, Color(0.90, 0.74, 0.42))
		# Gleaming golden capstone
		add_cone(st, pos + Vector3(0, h * 0.82, 0), r * 0.18, 0.0, h * 0.18 + 0.1, 4, Color(1.0, 0.84, 0.22))

	# Turquoise Nile Oasis pool flanking the ford under the aqueduct bridge
	if not fords_t.is_empty():
		var fi: int = index_at_t(float(fords_t[0]["t"]))
		var oasis_st := SurfaceTool.new()
		oasis_st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var has_oasis: bool = false
		for side in [-1.0, 1.0]:
			var pool_p: Vector3 = path[fi] + rights[fi] * side * (half_width(fi, side) + 8.5)
			if min_clearance_2d(pool_p, 2) > 4.0:
				add_box(oasis_st, Transform3D(Basis(Vector3.UP, 0.3), Vector3(pool_p.x, VISUAL_Y + 0.03, pool_p.z)), Vector3(11.0, 0.06, 14.0), Color(0.14, 0.72, 0.76))
				has_oasis = true
		if has_oasis:
			oasis_st.generate_normals()
			var oasis_mesh := add_mesh("EgyptOasis", oasis_st, TrackMaterials.water_material(Color(0.14, 0.72, 0.76, 0.88)))
			oasis_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

# ==============================================================================
# 6. CANDY KINGDOM — SUGAR RUSH
# ==============================================================================
func build_candy_landmarks(st: SurfaceTool) -> void:
	# Giant rainbow sugar arches over two festive stretches
	for t_arch in [0.10, 0.48]:
		var i: int = index_at_t(t_arch)
		var f: Vector3 = tangents[i]
		var basis := Basis.looking_at(f, Vector3.UP)
		var lp: Vector3 = path[i] - rights[i] * (left_w[i] + 1.4)
		var rp: Vector3 = path[i] + rights[i] * (right_w[i] + 1.4)
		var rainbow := [Color(1.0, 0.30, 0.48), Color(1.0, 0.76, 0.20), Color(0.32, 0.90, 0.56), Color(0.32, 0.76, 1.0)]
		for post in [lp, rp]:
			for seg_k in 5:
				add_cone(st, post + Vector3(0, VISUAL_Y + seg_k * 0.95, 0), 0.34, 0.34, 0.95, 8, Color(1.0, 0.30, 0.50) if seg_k % 2 == 0 else Color.WHITE)
		var w: float = lp.distance_to(rp) + 0.6
		for b_idx in rainbow.size():
			var top: Vector3 = (lp + rp) * 0.5 + Vector3(0, VISUAL_Y + 4.4 + b_idx * 0.28, 0)
			add_box(st, Transform3D(basis, top), Vector3(w, 0.26, 0.45), rainbow[b_idx])

# ==============================================================================
# 7. GLACIER PEAK — ALPINE SKI RESORT
# ==============================================================================
func build_glacier_landmarks(st: SurfaceTool) -> void:
	# Towering snow-capped alpine peaks around the northern & western ridge
	var c := bounds.get_center()
	var peaks: Array = [
		[Vector3(c.x - 95.0, VISUAL_Y - 1.0, c.y - 75.0), 38.0, 34.0],
		[Vector3(c.x - 105.0, VISUAL_Y - 1.0, c.y + 35.0), 34.0, 30.0],
		[Vector3(c.x + 68.0, VISUAL_Y - 1.0, c.y - 82.0), 32.0, 28.0],
	]
	for pk in peaks:
		var pos: Vector3 = pk[0]
		var r: float = float(pk[1])
		var h: float = float(pk[2])
		add_cone(st, pos, r, 0.0, h, 7, Color(0.68, 0.78, 0.90))
		add_cone(st, pos + Vector3(0, h * 0.45, 0), r * 0.56, 0.0, h * 0.56, 7, SNOW_WHITE)

	# Ski-lift pylons near the mountain pass
	for t_lift in [0.12, 0.30, 0.52]:
		var i: int = index_at_t(t_lift)
		var pos: Vector3 = path[i] + rights[i] * (right_w[i] + 9.0)
		if min_clearance_2d(pos, 2) > 4.0:
			var g := Vector3(pos.x, VISUAL_Y, pos.z)
			add_box(st, Transform3D(Basis(), g + Vector3(0, 4.5, 0)), Vector3(0.45, 9.0, 0.45), Color(0.84, 0.22, 0.16))
			add_box(st, Transform3D(Basis(), g + Vector3(0, 8.6, 0)), Vector3(5.2, 0.35, 0.4), Color(0.32, 0.36, 0.42))

# ==============================================================================
# 8. JURASSIC JUNGLE — PREHISTORIC RAINFOREST & RUINS
# ==============================================================================
func build_jungle_landmarks(st: SurfaceTool) -> void:
	# Stepped Ancient Mayan Temple Pyramids rising out of the jungle canopy
	var c := bounds.get_center()
	for tpos in [Vector3(c.x - 72.0, VISUAL_Y, c.y - 60.0), Vector3(c.x + 88.0, VISUAL_Y, c.y - 66.0)]:
		var y: float = 0.0
		for tier in 5:
			var w: float = 20.0 - tier * 3.4
			var h: float = 2.6
			add_box(st, Transform3D(Basis(), tpos + Vector3(0, y + h * 0.5, 0)), Vector3(w, h, w), Color(0.46, 0.48, 0.40) if tier % 2 == 0 else Color(0.38, 0.44, 0.32))
			y += h
		add_box(st, Transform3D(Basis(), tpos + Vector3(0, y + 1.5, 0)), Vector3(5.0, 3.0, 5.0), Color(0.50, 0.52, 0.44))

	# Giant prehistoric Dinosaur Rib-Cage Bone Arches curving over the jungle trail!
	for t_rib in [0.19, 0.30, 0.72]:
		var i: int = index_at_t(t_rib)
		var f: Vector3 = tangents[i]
		var r: Vector3 = rights[i]
		for k in 3:
			var idx: int = loop_index(i + k * 4)
			var base_y: float = VISUAL_Y + heights[idx]
			for side in [-1.0, 1.0]:
				var p0: Vector3 = path[idx] + rights[idx] * side * (half_width(idx, side) + 1.6) + Vector3(0, base_y, 0)
				var p1: Vector3 = p0 + Vector3(0, 3.4, 0) - rights[idx] * side * 0.6
				var p2: Vector3 = path[idx] + rights[idx] * side * 1.4 + Vector3(0, base_y + 5.6, 0)
				var bone := Color(0.92, 0.88, 0.78)
				add_tube(st, p0, p1, 0.34, 0.26, 6, bone)
				add_tube(st, p1, p2, 0.26, 0.14, 6, bone.lightened(0.05))

# ==============================================================================
# PROCEDURAL THEME PROP HELPERS
# ==============================================================================

func add_space_tower(st: SurfaceTool, at: Vector3, s: float) -> void:
	add_cone(st, at, 0.35 * s, 0.2 * s, 4.6 * s, 6, Color(0.30, 0.34, 0.46))
	add_box(st, Transform3D(Basis(Vector3.UP, rng.randf() * TAU), at + Vector3(0, 3.6 * s, 0)), Vector3(2.8 * s, 0.16 * s, 1.1 * s), Color(0.14, 0.34, 0.76))
	add_glow_box(Transform3D(Basis(), at + Vector3(0, 4.9 * s, 0)), Vector3(0.42, 0.42, 0.42) * s, Color(0.20, 0.94, 1.0))

func add_space_dome(st: SurfaceTool, at: Vector3) -> void:
	add_cone(st, at, 3.4, 2.8, 1.6, 10, Color(0.76, 0.80, 0.88))
	add_cone(st, at + Vector3(0, 1.6, 0), 2.8, 0.6, 1.7, 10, Color(0.86, 0.90, 0.96))
	add_glow_box(Transform3D(Basis(), at + Vector3(0, 1.1, 0)), Vector3(6.2, 0.32, 0.6), Color(0.18, 0.90, 1.0))

func add_crystal_cluster(st: SurfaceTool, at: Vector3, col: Color, s: float) -> void:
	for k in 3:
		var ang: float = rng.randf() * TAU
		var top: Vector3 = at + Vector3(cos(ang) * 0.55 * s, (1.4 + rng.randf() * 1.4) * s, sin(ang) * 0.55 * s)
		add_tube(st, at + Vector3(cos(ang) * 0.25, 0, sin(ang) * 0.25), top, 0.36 * s, 0.0, 5, col.darkened(k * 0.08))

func add_parked_car(st: SurfaceTool, at: Vector3, yaw: float, parking_rng: RandomNumberGenerator) -> void:
	var paints := [Color(0.68, 0.15, 0.14), Color(0.16, 0.32, 0.58), Color(0.72, 0.74, 0.77),
		Color(0.21, 0.23, 0.26), Color(0.89, 0.89, 0.86), Color(0.27, 0.44, 0.35), Color(0.83, 0.58, 0.17)]
	var col: Color = paints[parking_rng.randi() % paints.size()]
	var size := parking_rng.randf_range(0.88, 1.06)
	var xf := Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * size), at)
	var hatch := parking_rng.randf() < 0.60
	var roof_height := 1.56 if hatch else 1.39
	var roof_length := 0.88 if hatch else 0.76
	add_tesco_loft(st, xf, Vector3(0.80, 0.30, 1.90), Vector3(0.91, 0.58, 2.01), 0.24, col.darkened(0.16))
	add_tesco_loft(st, xf, Vector3(0.91, 0.58, 2.01), Vector3(0.85, 0.91, 1.87), 0.25, col)
	var cabin := xf.translated_local(Vector3(0, 0, -0.24))
	add_tesco_loft(st, cabin, Vector3(0.80, 0.90, 1.23), Vector3(0.64, roof_height - 0.09, roof_length), 0.19, TESCO_GLASS.darkened(0.38))
	add_tesco_loft(st, cabin, Vector3(0.64, roof_height - 0.09, roof_length), Vector3(0.60, roof_height, roof_length - 0.10), 0.17, col)
	for side in [-1.0, 1.0]:
		for z in [-1.17, 1.22]:
			add_tesco_wheel(st, xf, side, 0.83, z, 0.34, 0.23)
		add_box(st, xf.translated_local(Vector3(side * 0.85, 1.01, 0.75)), Vector3(0.23, 0.12, 0.16), col)
		add_box(st, xf.translated_local(Vector3(side * 0.63, 0.68, 1.97)), Vector3(0.38, 0.16, 0.065), Color(0.91, 0.94, 0.92))
		add_box(st, xf.translated_local(Vector3(side * 0.65, 0.72, -1.97)), Vector3(0.30, 0.13, 0.065), TESCO_RED)
	add_box(st, xf.translated_local(Vector3(0, 0.50, 1.99)), Vector3(0.74, 0.18, 0.055), INK)
	add_box(st, xf.translated_local(Vector3(0, 0.51, -1.99)), Vector3(0.36, 0.115, 0.055), Color(0.83, 0.64, 0.13))

# Connect two chamfered cross-sections. Their widths and lengths are half-extents.
func add_tesco_loft(st: SurfaceTool, xf: Transform3D, low: Vector3, high: Vector3, bevel: float, col: Color) -> void:
	var a := tesco_body_ring(xf, low, bevel)
	var b := tesco_body_ring(xf, high, bevel)
	st.set_color(col)
	for k in a.size():
		var next := (k + 1) % a.size()
		add_quad(st, a[k], a[next], b[next], b[k])
		st.add_vertex(xf * Vector3(0, high.y, 0))
		st.add_vertex(b[k])
		st.add_vertex(b[next])

func tesco_body_ring(xf: Transform3D, size: Vector3, d: float) -> PackedVector3Array:
	var x := size.x
	var y := size.y
	var z := size.z
	return PackedVector3Array([
		xf * Vector3(-x + d, y, -z), xf * Vector3(x - d, y, -z),
		xf * Vector3(x, y, -z + d), xf * Vector3(x, y, z - d),
		xf * Vector3(x - d, y, z), xf * Vector3(-x + d, y, z),
		xf * Vector3(-x, y, z - d), xf * Vector3(-x, y, -z + d),
	])

func add_tesco_wheel(st: SurfaceTool, xf: Transform3D, side: float, x: float, z: float, radius: float, width: float) -> void:
	var inner := xf * Vector3((x - width * 0.5) * side, radius, z)
	var outer := xf * Vector3((x + width * 0.5) * side, radius, z)
	var scaled_radius := radius * xf.basis.x.length()
	add_tube(st, inner, outer, scaled_radius, scaled_radius, 14, TYRE)
	add_tube(st, outer, outer + xf.basis.x * (side * 0.018), scaled_radius * 0.60, scaled_radius * 0.60, 12, TESCO_FRAME)

func add_floodlight_pole(st: SurfaceTool, at: Vector3) -> void:
	add_cone(st, at, 0.31, 0.24, 0.21, 12, TESCO_FRAME)
	add_cone(st, at, 0.11, 0.06, 6.65, 12, TESCO_FRAME)
	for side in [-1.0, 1.0]:
		var lamp := at + Vector3(side * 0.92, 6.78, 0)
		add_tube(st, at + Vector3(0, 6.32, 0), lamp, 0.052, 0.052, 8, TESCO_FRAME)
		add_box(st, Transform3D(Basis(), lamp), Vector3(0.63, 0.13, 0.34), INK)
		add_glow_box(Transform3D(Basis(), lamp - Vector3(0, 0.071, 0)), Vector3(0.52, 0.026, 0.27), Color(1.0, 0.96, 0.82))

func add_trolley_shelter(st: SurfaceTool, at: Vector3) -> void:
	var roof := PackedVector3Array()
	for i in 9:
		var angle := PI * i / 8.0
		roof.append(Vector3(cos(angle) * 1.2, 1.75 + sin(angle) * 0.74, 0))
	var end := Vector3(0, 0, 2.15)
	for i in roof.size() - 1:
		st.set_color(TESCO_GLASS.lightened(0.21 + 0.025 * (i % 2)))
		add_quad(st, at + roof[i] + end, at + roof[i + 1] + end, at + roof[i + 1] - end, at + roof[i] - end)
		for z in [-2.15, 0.0, 2.15]:
			var rib := at + Vector3(0, 0.028, z)
			add_tube(st, rib + roof[i], rib + roof[i + 1], 0.045, 0.045, 6, TESCO_BLUE)
	for x in [-1.2, 1.2]:
		for z in [-2.15, 0.0, 2.15]:
			add_cone(st, at + Vector3(x, 0, z), 0.058, 0.058, 1.78, 8, TESCO_BLUE)
		add_tube(st, at + Vector3(x, 0.9, -2.15), at + Vector3(x, 0.9, 2.15), 0.035, 0.035, 7, TESCO_FRAME)
	for tz in [-1.0, -0.4, 0.2, 0.8]:
		var cart := at + Vector3(0, 0, tz)
		for x in [-0.34, 0.34]:
			add_tube(st, cart + Vector3(x * 0.72, 0.15, 0.39), cart + Vector3(x, 0.84, -0.42), 0.029, 0.029, 6, TESCO_FRAME)
			for y in [0.52, 0.67, 0.83]:
				add_tube(st, cart + Vector3(x, y, -0.41), cart + Vector3(x, y, 0.30), 0.024, 0.024, 6, TESCO_FRAME)
			for z in [-0.25, 0.24]:
				add_tube(st, cart + Vector3(x * 0.8, 0.46, z), cart + Vector3(x, 0.83, z), 0.017, 0.017, 6, TESCO_FRAME)
				add_tesco_wheel(st, Transform3D(Basis(), cart), signf(x), 0.25, z, 0.075, 0.038)
		for y in [0.48, 0.57, 0.66, 0.75, 0.83]:
			add_box(st, Transform3D(Basis(), cart + Vector3(0, y, 0.30)), Vector3(0.66, 0.022, 0.028), TESCO_FRAME)
		add_box(st, Transform3D(Basis(), cart + Vector3(0, 0.84, -0.42)), Vector3(0.72, 0.075, 0.055), TESCO_BLUE)

func add_traffic_cone(st: SurfaceTool, at: Vector3) -> void:
	add_box(st, Transform3D(Basis(), at + Vector3(0, 0.04, 0)), Vector3(0.5, 0.08, 0.5), Color(0.14, 0.14, 0.16))
	var orange := Color(1.0, 0.36, 0.05)
	add_cone(st, at + Vector3(0, 0.08, 0), 0.22, 0.151, 0.28, 12, orange)
	add_cone(st, at + Vector3(0, 0.36, 0), 0.151, 0.107, 0.18, 12, Color.WHITE)
	add_cone(st, at + Vector3(0, 0.54, 0), 0.107, 0.045, 0.26, 12, orange)

func add_hedgerow(st: SurfaceTool, at: Vector3) -> void:
	if tesco_shrub.is_empty():
		var shrub := SphereMesh.new()
		shrub.radial_segments = 10
		shrub.rings = 5
		tesco_shrub = shrub.get_mesh_arrays()
	var vertices: PackedVector3Array = tesco_shrub[Mesh.ARRAY_VERTEX]
	var indices: PackedInt32Array = tesco_shrub[Mesh.ARRAY_INDEX]
	var xf := Transform3D(Basis(Vector3.UP, rng.randf() * TAU), at)
	var hedge_green := Color(0.26, 0.39, 0.20)
	add_box(st, xf.translated_local(Vector3(0, 0.07, 0)), Vector3(1.5, 0.19, 3.75), Color(0.45, 0.45, 0.40))
	add_box(st, xf.translated_local(Vector3(0, 0.17, 0)), Vector3(1.30, 0.028, 3.58), Color(0.22, 0.18, 0.13))
	for z in [-1.20, -0.58, 0.10, 0.73, 1.25]:
		var centre := Vector3(rng.randf_range(-0.10, 0.10), rng.randf_range(0.56, 0.71), z)
		var size := Vector3(1.25, rng.randf_range(0.90, 1.20), 1.02)
		st.set_color(hedge_green.lightened(rng.randf_range(0.0, 0.075)))
		for idx in indices:
			st.add_vertex(xf * (centre + vertices[idx] * size))

func add_obsidian_spire(st: SurfaceTool, at: Vector3, s: float) -> void:
	add_cone(st, at, 1.2 * s, 0.15 * s, 4.2 * s, 6, Color(0.14, 0.11, 0.14))
	add_cone(st, at + Vector3(0.6 * s, 0, 0.4 * s), 0.7 * s, 0.1 * s, 2.6 * s, 5, Color(0.20, 0.14, 0.16))

func add_skyscraper(st: SurfaceTool, at: Vector3, clear: float) -> void:
	var h: float = clampf(rng.randf_range(8.0, 22.0), 8.0, clear * 1.4)
	var w: float = rng.randf_range(4.2, 7.2)
	var d: float = rng.randf_range(4.2, 7.2)
	var b := Basis(Vector3.UP, [0.0, PI * 0.5][rng.randi() % 2])
	add_box(st, Transform3D(b, at + Vector3(0, h * 0.5, 0)), Vector3(w, h, d), Color(0.10, 0.11, 0.19).lightened(rng.randf() * 0.06))
	var win_col: Color = [Color(0.12, 0.92, 1.0), Color(1.0, 0.20, 0.68), Color(1.0, 0.84, 0.30), Color(0.82, 0.88, 1.0)][rng.randi() % 4]
	var y: float = 2.2
	while y < h - 1.2:
		add_glow_box(Transform3D(b, at + Vector3(0, y, 0)), Vector3(w + 0.12, 0.55, d + 0.12), win_col)
		y += 2.2
	add_glow_box(Transform3D(b, at + Vector3(0, h + 0.4, 0)), Vector3(w * 0.5, 0.6, d * 0.5), win_col)

func add_streetlamp(st: SurfaceTool, at: Vector3, i: int) -> void:
	var toward: Vector3 = (path[i] - at)
	toward.y = 0.0
	if toward.length() < 0.1:
		return
	var dir: Vector3 = toward.normalized()
	var b := Basis.looking_at(dir, Vector3.UP)
	add_cone(st, at, 0.12, 0.08, 5.2, 6, Color(0.26, 0.28, 0.36))
	add_box(st, Transform3D(b, at + Vector3(0, 5.1, 0) + dir * 0.85), Vector3(0.14, 0.14, 1.8), Color(0.26, 0.28, 0.36))
	add_glow_box(Transform3D(b, at + Vector3(0, 4.96, 0) + dir * 1.55), Vector3(0.32, 0.14, 0.65), Color(0.45, 0.92, 1.0))

func add_neon_kiosk(st: SurfaceTool, at: Vector3) -> void:
	var b := Basis(Vector3.UP, rng.randf() * TAU)
	add_box(st, Transform3D(b, at + Vector3(0, 1.5, 0)), Vector3(2.8, 3.0, 2.2), Color(0.14, 0.15, 0.24))
	var col: Color = Color(1.0, 0.18, 0.66) if rng.randf() < 0.5 else Color(0.12, 0.94, 1.0)
	add_glow_box(Transform3D(b, at + Vector3(0, 2.8, 0)), Vector3(3.1, 0.48, 2.5), col)

func add_palm_tree(st: SurfaceTool, at: Vector3, s: float) -> void:
	var lean := Vector3(rng.randf_range(-0.6, 0.6), 0, rng.randf_range(-0.6, 0.6))
	var mid: Vector3 = at + Vector3(0, 2.4 * s, 0) + lean * 0.5
	var top: Vector3 = at + Vector3(0, 4.6 * s, 0) + lean
	add_tube(st, at, mid, 0.28 * s, 0.22 * s, 6, Color(0.56, 0.38, 0.22))
	add_tube(st, mid, top, 0.22 * s, 0.15 * s, 6, Color(0.62, 0.42, 0.24))
	for k in 6:
		var ang: float = TAU * k / 6.0 + rng.randf() * 0.2
		var dir := Vector3(cos(ang), 0.15, sin(ang))
		var tip: Vector3 = top + dir * (2.3 * s) - Vector3(0, 0.5 * s, 0)
		add_tube(st, top, tip, 0.26 * s, 0.04 * s, 4, Color(0.22, 0.64, 0.28).darkened(rng.randf() * 0.12))

func add_obelisk(st: SurfaceTool, at: Vector3, s: float) -> void:
	add_box(st, Transform3D(Basis(), at + Vector3(0, 0.4 * s, 0)), Vector3(1.6, 0.8, 1.6) * s, Color(0.82, 0.66, 0.40))
	add_cone(st, at + Vector3(0, 0.8 * s, 0), 0.72 * s, 0.42 * s, 4.8 * s, 4, Color(0.90, 0.76, 0.50))
	add_cone(st, at + Vector3(0, 5.6 * s, 0), 0.42 * s, 0.0, 0.9 * s, 4, Color(1.0, 0.84, 0.20))

func add_temple_pillar(st: SurfaceTool, at: Vector3) -> void:
	var h: float = rng.randf_range(2.2, 4.4)
	add_cone(st, at, 0.52, 0.48, h, 8, Color(0.88, 0.74, 0.48))
	add_box(st, Transform3D(Basis(), at + Vector3(0, h + 0.18, 0)), Vector3(1.3, 0.36, 1.3), Color(0.82, 0.66, 0.42))

func add_lollipop(st: SurfaceTool, at: Vector3, s: float) -> void:
	var cols := [Color(1.0, 0.30, 0.58), Color(0.28, 0.84, 1.0), Color(1.0, 0.84, 0.20), Color(0.45, 0.92, 0.55), Color(0.76, 0.42, 1.0)]
	var col: Color = cols[rng.randi() % cols.size()]
	add_cone(st, at, 0.12 * s, 0.12 * s, 3.0 * s, 6, Color.WHITE)
	var head_b := Basis(Vector3.UP, rng.randf() * TAU)
	add_box(st, Transform3D(head_b, at + Vector3(0, 3.8 * s, 0)), Vector3(1.9 * s, 1.9 * s, 0.45 * s), col)
	add_box(st, Transform3D(head_b, at + Vector3(0, 3.8 * s, 0)), Vector3(1.1 * s, 1.1 * s, 0.52 * s), Color.WHITE)
	add_box(st, Transform3D(head_b, at + Vector3(0, 3.8 * s, 0)), Vector3(0.55 * s, 0.55 * s, 0.58 * s), col.lightened(0.15))

func add_candy_cane(st: SurfaceTool, at: Vector3, s: float) -> void:
	var yaw: float = rng.randf() * TAU
	var b := Basis(Vector3.UP, yaw)
	for k in 5:
		add_cone(st, at + Vector3(0, k * 0.68 * s, 0), 0.24 * s, 0.24 * s, 0.68 * s, 8, Color(0.96, 0.16, 0.26) if k % 2 == 0 else Color.WHITE)
	var top: Vector3 = at + Vector3(0, 3.4 * s, 0)
	var hook1: Vector3 = top + b.x * 0.8 * s + Vector3(0, 0.5 * s, 0)
	var hook2: Vector3 = top + b.x * 1.4 * s - Vector3(0, 0.2 * s, 0)
	add_tube(st, top, hook1, 0.24 * s, 0.24 * s, 8, Color(0.96, 0.16, 0.26))
	add_tube(st, hook1, hook2, 0.24 * s, 0.24 * s, 8, Color.WHITE)

func add_gingerbread_house(st: SurfaceTool, at: Vector3) -> void:
	var b := Basis(Vector3.UP, rng.randf() * TAU)
	var xf := Transform3D(b, at)
	add_box(st, xf * Transform3D(Basis(), Vector3(0, 1.6, 0)), Vector3(4.2, 3.2, 3.8), Color(0.76, 0.46, 0.22))
	add_cone(st, at + Vector3(0, 3.2, 0), 3.4, 0.0, 2.2, 4, Color(1.0, 0.96, 0.98))
	add_box(st, xf * Transform3D(Basis(), Vector3(0, 1.0, 1.94)), Vector3(1.0, 1.8, 0.12), Color(0.98, 0.34, 0.56))

func add_cupcake(st: SurfaceTool, at: Vector3) -> void:
	add_cone(st, at, 1.05, 1.35, 1.25, 10, Color(0.95, 0.72, 0.42))
	add_cone(st, at + Vector3(0, 1.25, 0), 1.45, 0.5, 0.95, 10, Color(1.0, 0.56, 0.80))
	add_cone(st, at + Vector3(0, 2.2, 0), 0.34, 0.2, 0.45, 8, Color(0.92, 0.10, 0.18))

func add_ski_chalet(st: SurfaceTool, at: Vector3) -> void:
	var b := Basis(Vector3.UP, rng.randf() * TAU)
	var xf := Transform3D(b, at)
	add_box(st, xf * Transform3D(Basis(), Vector3(0, 1.7, 0)), Vector3(5.0, 3.4, 4.2), Color(0.56, 0.36, 0.22))
	add_cone(st, at + Vector3(0, 3.4, 0), 4.0, 0.0, 2.4, 4, SNOW_WHITE)
	add_glow_box(xf * Transform3D(Basis(), Vector3(0, 1.8, 2.15)), Vector3(1.6, 1.1, 0.12), Color(1.0, 0.84, 0.36))

func add_slalom_flag(st: SurfaceTool, at: Vector3) -> void:
	var col: Color = UIStyle.RED if rng.randf() < 0.5 else UIStyle.SKY
	add_cone(st, at, 0.05, 0.05, 2.1, 5, col)
	add_box(st, Transform3D(Basis(), at + Vector3(0.32, 1.75, 0)), Vector3(0.65, 0.5, 0.05), col)

func add_jungle_fern(st: SurfaceTool, at: Vector3, s: float) -> void:
	for k in 5:
		var ang: float = TAU * k / 5.0 + rng.randf() * 0.25
		var tip: Vector3 = at + Vector3(cos(ang) * 1.4 * s, 0.85 * s, sin(ang) * 1.4 * s)
		add_tube(st, at + Vector3(0, 0.1, 0), tip, 0.22 * s, 0.04 * s, 4, Color(0.16, 0.56, 0.24).lightened(rng.randf() * 0.14))

func add_tiki_totem(st: SurfaceTool, at: Vector3) -> void:
	add_cone(st, at, 0.58, 0.52, 4.2, 8, Color(0.42, 0.26, 0.16))
	add_box(st, Transform3D(Basis(), at + Vector3(0, 3.2, 0)), Vector3(1.3, 0.4, 0.5), Color(0.52, 0.34, 0.20))
	add_glow_box(Transform3D(Basis(), at + Vector3(0, 4.45, 0)), Vector3(0.5, 0.5, 0.5), Color(1.0, 0.52, 0.10))

# ==============================================================================
# 9. MONZA GP — AUTODROMO NAZIONALE MONZA (ITALIAN F1 GP)
# ==============================================================================
func build_monza_landmarks(st: SurfaceTool) -> void:
	var tricolore: Array[Color] = [Color(0.0, 0.56, 0.28), Color(0.95, 0.95, 0.94), Color(0.86, 0.13, 0.10)]
	var tifosi: Array[Color] = [Color(0.88, 0.08, 0.08), Color(0.92, 0.16, 0.10), Color(0.96, 0.96, 0.96), Color(0.0, 0.56, 0.28), Color(1.0, 0.82, 0.10)]

	# Iconic overhead F1 sponsor / corner gantries
	add_f1_gantry(st, 0.21, "VARIANTE DEL RETTIFILO", tricolore, Color(0.86, 0.13, 0.10))
	add_f1_gantry(st, 0.35, "DRS ZONE · CURVA GRANDE", tricolore, Color(0.0, 0.56, 0.28))
	add_f1_gantry(st, 0.48, "CURVE DI LESMO", tricolore, Color(0.86, 0.13, 0.10))
	add_f1_gantry(st, 0.63, "VARIANTE ASCARI", tricolore, Color(0.0, 0.56, 0.28))
	add_f1_gantry(st, 0.86, "DRS ZONE · PARABOLICA", tricolore, Color(0.86, 0.13, 0.10))

	# FIA Race Control Tower & Monza Paddock Club behind the pit lane
	var tower_pos: Vector3 = path[finish_index] + rights[finish_index] * pit_side * (base_w[finish_index] + GARAGE_SETBACK + 10.5)
	add_f1_control_tower(st, Vector3(tower_pos.x, VISUAL_Y, tower_pos.z), Color(0.86, 0.13, 0.10), "MONZA F1")

	# Tifosi grandstands at Variante del Rettifilo & Curva Parabolica
	add_f1_grandstand(st, 0.23, -1.0, 26, Color(0.76, 0.10, 0.10), tifosi)
	add_f1_grandstand(st, 0.91, -1.0, 30, Color(0.14, 0.16, 0.22), tifosi)

	# Historic Monza high-speed banking concrete tribute outside the south straight
	var bank_origin := Vector3(-30.0, VISUAL_Y, 68.0)
	var bank_basis := Basis(Vector3.UP, 0.32) * Basis(Vector3.FORWARD, 0.42)
	add_box(st, Transform3D(bank_basis, bank_origin + Vector3(0, 3.0, 0)), Vector3(11.0, 0.8, 42.0), Color(0.68, 0.68, 0.66))
	add_box(st, Transform3D(bank_basis, bank_origin + Vector3(-4.8, 5.2, 0)), Vector3(0.8, 1.4, 42.0), Color(0.86, 0.13, 0.10))
	for k in range(-18, 20, 6):
		var p: Vector3 = bank_origin + Basis(Vector3.UP, 0.32) * Vector3(-4.0, 0.0, float(k))
		add_box(st, Transform3D(Basis(Vector3.UP, 0.32), p + Vector3(0, 2.3, 0)), Vector3(0.9, 4.6, 0.9), Color(0.56, 0.56, 0.54))

# ==============================================================================
# 10. BRAZIL GP — AUTÓDROMO JOSÉ CARLOS PACE (INTERLAGOS)
# ==============================================================================
func build_brazil_landmarks(st: SurfaceTool) -> void:
	var brazil_cols: Array[Color] = [Color(0.0, 0.60, 0.25), Color(1.0, 0.82, 0.08), Color(0.05, 0.28, 0.72)]
	var torcida: Array[Color] = [Color(1.0, 0.84, 0.06), Color(0.0, 0.62, 0.26), Color(0.08, 0.34, 0.82), Color(0.96, 0.96, 0.96), Color(1.0, 0.78, 0.14)]

	# Iconic Interlagos overhead gantries
	add_f1_gantry(st, 0.17, "SENNA S", brazil_cols, Color(1.0, 0.82, 0.08))
	add_f1_gantry(st, 0.31, "DRS ZONE · RETA OPOSTA", brazil_cols, Color(0.0, 0.60, 0.25))
	add_f1_gantry(st, 0.43, "DESCIDA DO LAGO", brazil_cols, Color(1.0, 0.82, 0.08))
	add_f1_gantry(st, 0.58, "FERRADURA · LARANJINHA", brazil_cols, Color(0.05, 0.28, 0.72))
	add_f1_gantry(st, 0.93, "JUNÇÃO · SUBIDA DOS BOXES", brazil_cols, Color(0.0, 0.60, 0.25))

	# Interlagos Race Control Tower & Paddock
	var tower_pos: Vector3 = path[finish_index] + rights[finish_index] * pit_side * (base_w[finish_index] + GARAGE_SETBACK + 10.5)
	add_f1_control_tower(st, Vector3(tower_pos.x, VISUAL_Y, tower_pos.z), Color(0.0, 0.60, 0.25), "INTERLAGOS")

	# Vibrant Brazilian grandstands overlooking the Senna S and Junção
	add_f1_grandstand(st, 0.18, 1.0, 26, Color(0.0, 0.50, 0.24), torcida)
	add_f1_grandstand(st, 0.92, 1.0, 28, Color(0.06, 0.24, 0.62), torcida)

	# Twin Reservoirs ("Interlagos" = Between the Lakes) framing the outer horizon with animated water
	var lake_st := SurfaceTool.new()
	lake_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for lake in [
		{"pos": Vector3(-56.0, VISUAL_Y + 0.02, 24.0), "size": Vector3(44.0, 0.08, 92.0)},
		{"pos": Vector3(212.0, VISUAL_Y + 0.02, 22.0), "size": Vector3(52.0, 0.08, 118.0)},
	]:
		add_box(lake_st, Transform3D(Basis(), lake["pos"]), lake["size"], Color(0.14, 0.48, 0.80))
	lake_st.generate_normals()
	var lake_mesh := add_mesh("InterlagosLakes", lake_st, TrackMaterials.water_material(Color(0.12, 0.46, 0.78, 0.90)))
	lake_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	# Distant São Paulo skyline high-rise apartment towers overlooking the circuit hills
	var tower_rng := RandomNumberGenerator.new()
	tower_rng.seed = 1991
	var facades := [Color(0.86, 0.84, 0.78), Color(0.76, 0.80, 0.84), Color(0.90, 0.82, 0.72), Color(0.70, 0.75, 0.82)]
	for k in 24:
		var ang: float = -0.35 + float(k) * 0.145
		var dist: float = 115.0 + tower_rng.randf_range(8.0, 34.0)
		var pos := Vector3(84.0 + cos(ang) * dist, VISUAL_Y, 10.0 + sin(ang) * dist)
		if min_clearance_2d(pos, 2) < 18.0:
			continue
		var h: float = tower_rng.randf_range(14.0, 32.0)
		var w: float = tower_rng.randf_range(6.0, 10.5)
		var d: float = tower_rng.randf_range(6.0, 10.5)
		var col: Color = facades[k % facades.size()]
		add_box(st, Transform3D(Basis(), pos + Vector3(0, h * 0.5, 0)), Vector3(w, h, d), col)
		add_box(st, Transform3D(Basis(), pos + Vector3(0, h + 0.45, 0)), Vector3(w * 0.72, 0.9, d * 0.72), col.darkened(0.18))

# Shared F1 circuit architectural helpers
func add_f1_gantry(st: SurfaceTool, t_pos: float, label_text: String, stripe_colors: Array[Color], accent: Color) -> void:
	var i: int = index_at_t(t_pos)
	var forward: Vector3 = tangents[i]
	var right: Vector3 = rights[i]
	var basis := Basis.looking_at(forward, Vector3.UP)
	var lp: Vector3 = path[i] - right * (left_w[i] + 1.4)
	var rp: Vector3 = path[i] + right * (right_w[i] + 1.4)
	var h: float = 5.4
	for post in [lp, rp]:
		add_box(st, Transform3D(basis, post + Vector3(0, VISUAL_Y + h * 0.5, 0)), Vector3(0.55, h, 0.55), Color(0.84, 0.86, 0.90))
		add_box(st, Transform3D(basis, post + Vector3(0, VISUAL_Y + 0.65, 0)), Vector3(0.85, 1.3, 0.85), accent)
	var mid: Vector3 = (lp + rp) * 0.5 + Vector3(0, VISUAL_Y + h, 0)
	var span_w: float = lp.distance_to(rp) + 0.9
	add_box(st, Transform3D(basis, mid), Vector3(span_w, 1.25, 0.62), Color(0.08, 0.09, 0.13))
	# Tricolor / national racing top ribbon
	var segs: int = stripe_colors.size()
	if segs > 0:
		var seg_w: float = span_w / float(segs)
		for s in segs:
			var frac: float = (float(s) + 0.5) / float(segs)
			var c: Vector3 = lp.lerp(rp, frac) + Vector3(0, VISUAL_Y + h + 0.74, 0)
			add_box(st, Transform3D(basis, c), Vector3(seg_w + 0.05, 0.24, 0.66), stripe_colors[s])
	add_glow_box(Transform3D(basis, mid - Vector3(0, 0.68, 0)), Vector3(span_w - 0.6, 0.14, 0.66), accent)
	for facing in [-1.0, 1.0]:
		var lbl := make_label(label_text, 74, 0.009, Color.WHITE)
		var look: Vector3 = -forward * facing
		lbl.transform = Transform3D(Basis.looking_at(look, Vector3.UP), mid - look * 0.34)
		add_child(lbl)

func add_f1_control_tower(st: SurfaceTool, at: Vector3, accent: Color, title_text: String) -> void:
	if min_clearance_2d(at, 2) < 9.0:
		return
	var b := Basis()
	# Sleek white concrete base & glass race-control deck
	add_box(st, Transform3D(b, at + Vector3(0, 4.0, 0)), Vector3(6.4, 8.0, 6.4), Color(0.92, 0.93, 0.95))
	add_box(st, Transform3D(b, at + Vector3(0, 8.8, 0)), Vector3(8.2, 2.2, 8.2), Color(0.14, 0.20, 0.30))
	add_box(st, Transform3D(b, at + Vector3(0, 10.25, 0)), Vector3(8.8, 0.7, 8.8), Color(0.94, 0.95, 0.97))
	add_box(st, Transform3D(b, at + Vector3(0, 7.55, 0)), Vector3(8.4, 0.36, 8.4), accent)
	add_glow_box(Transform3D(b, at + Vector3(0, 10.72, 0)), Vector3(7.6, 0.22, 7.6), accent)
	# Communications mast & radar dish on roof
	add_cone(st, at + Vector3(0, 10.6, 0), 0.18, 0.06, 4.6, 6, Color(0.75, 0.78, 0.82))
	add_glow_box(Transform3D(b, at + Vector3(0, 15.2, 0)), Vector3(0.45, 0.45, 0.45), Color(1.0, 0.18, 0.12))
	var lbl := make_label(title_text, 84, 0.011, accent)
	lbl.transform = Transform3D(Basis.looking_at(Vector3(-1, 0, 0), Vector3.UP), at + Vector3(-4.5, 10.25, 0))
	add_child(lbl)

func add_f1_grandstand(st: SurfaceTool, t_pos: float, side: float, length_m: int, roof_col: Color, fan_cols: Array[Color]) -> void:
	var centre_i: int = index_at_t(t_pos)
	var half: int = length_m / 2
	var s: int = -half
	while s < half:
		var i: int = loop_index(centre_i + s)
		var j: int = loop_index(centre_i + s + 2)
		var out: Vector3 = rights[i] * side
		var a: Vector3 = path[i] + out * (half_width(i, side) + 4.4)
		var b: Vector3 = path[j] + out * (half_width(j, side) + 4.4)
		var mid_test: Vector3 = (a + b) * 0.5 + out * 3.5
		if min_clearance_2d(mid_test, 2) < 4.0:
			s += 2
			continue
		var along: Vector3 = b - a
		if along.length() < 0.2:
			s += 2
			continue
		var basis := Basis.looking_at(along.normalized(), Vector3.UP)
		for step in 5:
			var c: Vector3 = (a + b) * 0.5 + out * (step * 1.05 + 0.55) + Vector3(0, VISUAL_Y + step * 0.55 + 0.3, 0)
			add_box(st, Transform3D(basis, c), Vector3(1.05, 0.58, along.length() + 0.04), Color(0.56, 0.58, 0.63) if step % 2 == 0 else Color(0.62, 0.64, 0.69))
			for f in 3:
				if rng.randf() < 0.78:
					var fan: Vector3 = c + basis.z * (f - 1) * 0.62 + Vector3(0, 0.44, 0) - out * 0.1
					add_box(st, Transform3D(basis, fan), Vector3(0.36, 0.42, 0.36), fan_cols[rng.randi() % fan_cols.size()])
		var back: Vector3 = (a + b) * 0.5 + out * 5.8
		if (s + half) % 8 == 0:
			add_box(st, Transform3D(basis, back + Vector3(0, VISUAL_Y + 2.4, 0)), Vector3(0.24, 4.8, 0.24), Color(0.28, 0.30, 0.36))
		add_box(st, Transform3D(basis, back - out * 2.2 + Vector3(0, VISUAL_Y + 4.9, 0)), Vector3(5.6, 0.22, along.length() + 0.04), roof_col)
		s += 2

func add_f1_flag(st: SurfaceTool, at: Vector3, cols: Array[Color]) -> void:
	add_cone(st, at, 0.07, 0.05, 4.8, 6, Color(0.82, 0.84, 0.88))
	var yaw: float = rng.randf() * TAU
	var b := Basis(Vector3.UP, yaw)
	var n: int = maxi(cols.size(), 1)
	var stripe_w: float = 1.6 / float(n)
	for k in n:
		var pos: Vector3 = at + Vector3(0, 4.2, 0) + b.x * (0.2 + (float(k) + 0.5) * stripe_w)
		add_box(st, Transform3D(b, pos), Vector3(stripe_w + 0.02, 0.92, 0.06), cols[k])

func add_f1_marshal_post(st: SurfaceTool, at: Vector3, accent: Color) -> void:
	var b := Basis(Vector3.UP, rng.randf() * TAU)
	add_box(st, Transform3D(b, at + Vector3(0, 1.05, 0)), Vector3(1.8, 2.1, 1.5), Color(0.90, 0.91, 0.93))
	add_box(st, Transform3D(b, at + Vector3(0, 2.22, 0)), Vector3(2.2, 0.22, 1.9), accent)

func _add_accent_light(pos: Vector3, col: Color, energy: float, range_m: float) -> void:
	var light := OmniLight3D.new()
	light.position = pos
	light.light_color = col
	light.light_energy = energy
	light.omni_range = range_m
	light.omni_attenuation = 1.45
	light.shadow_enabled = false
	add_child(light)
