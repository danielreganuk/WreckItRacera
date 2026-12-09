class_name TrackCatalog
extends RefCounted

# Central registry of the 8 themed tracks (layouts, bridges, surfaces, features, lighting, palettes)
# plus 2D preview geometry helpers for all tracks shown in the menu's Track Selector.

const T := Vehicle.Surface.TARMAC
const G := Vehicle.Surface.GRAVEL
const S := Vehicle.Surface.SAND
const I := Vehicle.Surface.SNOW
const M := Vehicle.Surface.MUD

static var _cache: Dictionary = {}

static func get_config(track_id: String) -> Dictionary:
	if _cache.is_empty():
		_cache = _build_catalog()
	return _cache.get(track_id, {})

static func _build_catalog() -> Dictionary:
	return {
		"monza": {
			"id": "monza",
			"theme": "ITALIAN F1 GP",
			"f1": true,
			"accent": Color(0.86, 0.13, 0.10),
			"bg_tint": Color(0.06, 0.14, 0.09),
			"banner": "MONZA GP · TEMPLE OF SPEED",
			"seed": 1922,
			"build_ground_mesh": true,
			"build_default_grandstand": true,
			"points": PackedVector2Array([
				Vector2(0, 56), Vector2(0, 28), Vector2(0, 0), Vector2(0, -28), Vector2(0, -56),
				Vector2(8, -76), Vector2(26, -84), Vector2(44, -80),
				Vector2(62, -92), Vector2(86, -98), Vector2(112, -94),
				Vector2(134, -80), Vector2(148, -68), Vector2(162, -64),
				Vector2(172, -46), Vector2(174, -22),
				Vector2(160, -4), Vector2(154, 14), Vector2(164, 34), Vector2(158, 52),
				Vector2(142, 66), Vector2(124, 68),
				Vector2(108, 82), Vector2(84, 92), Vector2(54, 96), Vector2(24, 94), Vector2(6, 80),
			]),
			"finish_point": Vector2(0, 10),
			"grid_point": Vector2(0, 18),
			"pit_entry": Vector2(0, 44),
			"pit_exit": Vector2(0, -50),
			"pit_side": 1.0,
			"bridges": [],
			"sections_t": [
				{"t": 0.0, "surface": T, "width": 5.8},
			],
			"kickers_t": [],
			"whoops_t": [],
			"boost_pads_t": [0.15, 0.35, 0.86],
			"fords_t": [],
			"palettes": {
				T: [Color(0.18, 0.46, 0.24), Color(0.15, 0.39, 0.20), Color(0.28, 0.29, 0.32), Color(0.16, 0.17, 0.20), Color(0.12, 0.13, 0.15), Color(0.20, 0.21, 0.24)],
			},
			"gate_names": {},
			"gate_colours": {},
			"barrier_style": {
				"kind": "f1_kerb",
				"colors": [Color(0.0, 0.56, 0.28), Color(0.95, 0.95, 0.94), Color(0.86, 0.13, 0.10)],
				"post": Color(0.28, 0.30, 0.34),
			},
			"env": {
				"bg": Color(0.42, 0.70, 0.96),
				"sky_top": Color(0.14, 0.42, 0.84),
				"sky_horizon": Color(0.68, 0.84, 0.98),
				"ground_horizon": Color(0.46, 0.62, 0.56),
				"ground_bottom": Color(0.14, 0.24, 0.18),
				"ambient": Color(0.68, 0.78, 0.90),
				"ambient_energy": 0.92,
				"sun_color": Color(1.0, 0.96, 0.86),
				"sun_energy": 1.48,
				"glow": 0.85,
				"fog_color": Color(0.68, 0.82, 0.95),
				"fog_begin": 72.0,
				"fog_end": 220.0,
				"fog_density": 0.48,
				"exposure": 1.05,
			},
		},

		"brazil": {
			"id": "brazil",
			"theme": "SÃO PAULO F1 GP",
			"f1": true,
			"accent": Color(1.0, 0.82, 0.08),
			"bg_tint": Color(0.06, 0.15, 0.10),
			"banner": "INTERLAGOS · BRAZIL GP",
			"seed": 1940,
			"build_ground_mesh": true,
			"build_default_grandstand": true,
			"points": PackedVector2Array([
				Vector2(0, -44), Vector2(0, -18), Vector2(0, 8), Vector2(0, 34), Vector2(0, 54),
				Vector2(12, 74), Vector2(32, 82), Vector2(50, 78),
				Vector2(68, 88), Vector2(94, 88), Vector2(118, 76), Vector2(140, 56), Vector2(156, 30),
				Vector2(164, 0), Vector2(158, -28), Vector2(138, -46), Vector2(112, -44),
				Vector2(92, -28), Vector2(92, -2), Vector2(110, 14), Vector2(116, 34),
				Vector2(102, 52), Vector2(80, 50), Vector2(68, 34), Vector2(52, 18),
				Vector2(44, -2), Vector2(56, -22), Vector2(60, -46), Vector2(46, -66),
				Vector2(22, -74), Vector2(6, -64),
			]),
			"finish_point": Vector2(0, -6),
			"grid_point": Vector2(0, -14),
			"pit_entry": Vector2(0, -38),
			"pit_exit": Vector2(0, 48),
			"pit_side": -1.0,
			"bridges": [],
			"sections_t": [
				{"t": 0.0, "surface": T, "width": 5.8},
			],
			"kickers_t": [],
			"whoops_t": [],
			"boost_pads_t": [0.10, 0.31, 0.95],
			"fords_t": [],
			"palettes": {
				T: [Color(0.20, 0.50, 0.25), Color(0.17, 0.42, 0.21), Color(0.29, 0.30, 0.33), Color(0.17, 0.18, 0.21), Color(0.13, 0.14, 0.16), Color(0.21, 0.22, 0.25)],
			},
			"gate_names": {},
			"gate_colours": {},
			"barrier_style": {
				"kind": "f1_kerb",
				"colors": [Color(0.0, 0.60, 0.25), Color(1.0, 0.82, 0.08), Color(0.95, 0.95, 0.94)],
				"post": Color(0.28, 0.30, 0.34),
			},
			"env": {
				"bg": Color(0.38, 0.72, 0.94),
				"sky_top": Color(0.12, 0.46, 0.82),
				"sky_horizon": Color(0.72, 0.88, 0.96),
				"ground_horizon": Color(0.48, 0.64, 0.52),
				"ground_bottom": Color(0.14, 0.26, 0.16),
				"ambient": Color(0.72, 0.80, 0.86),
				"ambient_energy": 0.94,
				"sun_color": Color(1.0, 0.94, 0.78),
				"sun_energy": 1.52,
				"glow": 0.88,
				"fog_color": Color(0.70, 0.85, 0.92),
				"fog_begin": 70.0,
				"fog_end": 215.0,
				"fog_density": 0.50,
				"exposure": 1.06,
			},
		},

		"space": {
			"id": "space",
			"theme": "SPACE STATION",
			"accent": Color(0.18, 0.88, 1.0),
			"bg_tint": Color(0.05, 0.07, 0.16),
			"banner": "STARLIGHT ORBIT",
			"seed": 42,
			"build_ground_mesh": false,
			"build_default_grandstand": true,
			"points": PackedVector2Array([
				Vector2(0, -32), Vector2(0, -12), Vector2(0, 8), Vector2(0, 28), Vector2(0, 46),
				Vector2(12, 66), Vector2(34, 72), Vector2(56, 62),
				Vector2(56, 40), Vector2(56, 18), Vector2(56, -4), Vector2(56, -26),
				Vector2(60, -50), Vector2(78, -66), Vector2(102, -62), Vector2(118, -42), Vector2(116, -18), Vector2(100, -4),
				Vector2(78, -4), Vector2(56, -4), Vector2(34, -4),
				Vector2(24, -22), Vector2(24, -44), Vector2(14, -58), Vector2(2, -52),
			]),
			"finish_point": Vector2(0, -6),
			"grid_point": Vector2(0, -13),
			"pit_entry": Vector2(0, -28),
			"pit_exit": Vector2(0, 36),
			"pit_side": 1.0,
			"bridges": [
				{"start_t": 0.28, "end_t": 0.49, "height": 6.0, "ramp": 34.0, "label": "ORBITAL OVERPASS"},
			],
			"sections_t": [
				{"t": 0.0, "surface": T, "width": 5.6},
				{"t": 0.52, "surface": I, "width": 5.8},
				{"t": 0.72, "surface": T, "width": 5.6},
			],
			"kickers_t": [
				{"t": 0.19, "height": 1.5, "run_up": 8.0, "sign": "WARP JUMP"},
			],
			"whoops_t": [],
			"boost_pads_t": [0.10, 0.38, 0.75, 0.81],
			"fords_t": [],
			"palettes": {
				T: [Color(0.04, 0.05, 0.11), Color(0.08, 0.11, 0.22), Color(0.16, 0.82, 0.96), Color(0.14, 0.16, 0.24), Color(0.10, 0.12, 0.18), Color(0.22, 0.26, 0.36)],
				I: [Color(0.05, 0.08, 0.18), Color(0.12, 0.22, 0.42), Color(0.75, 0.35, 1.0), Color(0.32, 0.56, 0.88), Color(0.22, 0.42, 0.76), Color(0.55, 0.82, 1.0)],
			},
			"gate_names": {I: "ZERO-G ICE DECK"},
			"gate_colours": {I: Color(0.35, 0.85, 1.0)},
			"bridge_style": {
				"deck": Color(0.14, 0.17, 0.26),
				"rail": Color(0.20, 0.24, 0.36),
				"accent": Color(0.18, 0.94, 1.0),
				"pillar": Color(0.18, 0.22, 0.34),
				"arch": Color(0.22, 0.26, 0.40),
				"glow": true,
				"pillar_floor_y": -14.0,
			},
			"barrier_style": {
				"kind": "rails",
				"primary": Color(0.15, 0.88, 1.0),
				"secondary": Color(0.92, 0.24, 0.88),
				"post": Color(0.22, 0.26, 0.38),
			},
			"env": {
				"bg": Color(0.02, 0.03, 0.09),
				"sky_top": Color(0.01, 0.015, 0.05),
				"sky_horizon": Color(0.07, 0.11, 0.24),
				"ground_horizon": Color(0.04, 0.05, 0.14),
				"ground_bottom": Color(0.01, 0.01, 0.03),
				"sky_energy": 0.75,
				"ambient": Color(0.36, 0.48, 0.78),
				"ambient_energy": 1.05,
				"sun_color": Color(0.84, 0.93, 1.0),
				"sun_energy": 1.38,
				"glow": 1.55,
				"fog_density": 0.0,
				"exposure": 1.08,
				"contrast": 1.10,
				"saturation": 1.12,
			},
		},

		"tesco": {
			"id": "tesco",
			"theme": "SUPERSTORE CAR PARK",
			"accent": Color(0.04, 0.34, 0.78),
			"bg_tint": Color(0.08, 0.12, 0.20),
			"banner": "TESCO EXTRA GP",
			"seed": 19,
			"build_ground_mesh": true,
			"build_default_grandstand": false,
			"points": PackedVector2Array([
				Vector2(0, -30), Vector2(0, -10), Vector2(0, 10), Vector2(0, 30), Vector2(0, 46),
				Vector2(16, 54), Vector2(36, 54), Vector2(54, 54), Vector2(74, 54), Vector2(92, 46),
				Vector2(98, 26), Vector2(86, 10), Vector2(86, -10), Vector2(96, -28), Vector2(88, -46),
				Vector2(68, -52), Vector2(54, -36),
				Vector2(54, -12), Vector2(54, 14), Vector2(54, 38), Vector2(54, 54), Vector2(54, 74),
				Vector2(36, 86), Vector2(6, 86), Vector2(-24, 76), Vector2(-40, 50), Vector2(-40, 18), Vector2(-40, -14), Vector2(-32, -44), Vector2(-12, -54), Vector2(0, -44),
			]),
			"finish_point": Vector2(0, -4),
			"grid_point": Vector2(0, -11),
			"pit_entry": Vector2(0, -26),
			"pit_exit": Vector2(0, 36),
			"pit_side": -1.0,
			"bridges": [
				{"start_t": 0.50, "end_t": 0.70, "height": 5.8, "ramp": 34.0, "label": "LEVEL 2 CAR PARK"},
			],
			"sections_t": [
				{"t": 0.0, "surface": T, "width": 5.6},
				{"t": 0.34, "surface": G, "width": 5.0},
				{"t": 0.48, "surface": T, "width": 5.6},
			],
			"kickers_t": [
				{"t": 0.80, "height": 1.35, "run_up": 8.0, "sign": "RAMP"},
			],
			"whoops_t": [
				{"t": 0.21, "height": 0.38, "count": 4, "sign": "SPEED BUMPS"},
			],
			"boost_pads_t": [0.11, 0.60, 0.87],
			"fords_t": [
				{"t": 0.16, "length": 11.0, "sign": "PUDDLE"},
			],
			"palettes": {
				T: [Color(0.28, 0.30, 0.34), Color(0.32, 0.34, 0.38), Color(0.92, 0.92, 0.92), Color(0.23, 0.24, 0.27), Color(0.19, 0.20, 0.23), Color(0.27, 0.28, 0.31)],
				G: [Color(0.24, 0.46, 0.26), Color(0.45, 0.46, 0.42), Color(0.62, 0.60, 0.56), Color(0.58, 0.56, 0.52), Color(0.48, 0.46, 0.42), Color(0.66, 0.64, 0.60)],
			},
			"gate_names": {G: "OVERFLOW CAR PARK"},
			"gate_colours": {G: Color(0.05, 0.38, 0.85)},
			"bridge_style": {
				"deck": Color(0.56, 0.58, 0.61),
				"rail": Color(0.74, 0.76, 0.78),
				"accent": Color(1.0, 0.80, 0.08),
				"pillar": Color(0.62, 0.64, 0.67),
				"arch": Color(0.04, 0.34, 0.78),
				"glow": false,
			},
			"barrier_style": {
				"kind": "bollards",
				"primary": Color(0.04, 0.34, 0.78),
				"secondary": Color(0.92, 0.14, 0.16),
				"post": Color(0.66, 0.68, 0.70),
			},
			"env": {
				"bg": Color(0.46, 0.58, 0.74),
				"sky_top": Color(0.24, 0.38, 0.62),
				"sky_horizon": Color(0.72, 0.78, 0.86),
				"ground_horizon": Color(0.46, 0.50, 0.54),
				"ground_bottom": Color(0.20, 0.22, 0.24),
				"ambient": Color(0.66, 0.72, 0.80),
				"ambient_energy": 0.96,
				"sun_color": Color(1.0, 0.97, 0.91),
				"sun_energy": 1.18,
				"glow": 0.85,
				"fog_color": Color(0.68, 0.74, 0.82),
				"fog_begin": 70.0,
				"fog_end": 210.0,
				"fog_density": 0.50,
				"exposure": 1.04,
			},
		},

		"volcano": {
			"id": "volcano",
			"theme": "VOLCANIC CALDERA",
			"accent": Color(1.0, 0.36, 0.08),
			"bg_tint": Color(0.18, 0.06, 0.04),
			"banner": "MAGMA CALDERA",
			"seed": 77,
			"build_ground_mesh": true,
			"build_default_grandstand": true,
			"points": PackedVector2Array([
				Vector2(0, -32), Vector2(0, -12), Vector2(0, 8), Vector2(0, 28), Vector2(0, 46),
				Vector2(18, 56), Vector2(46, 56), Vector2(74, 56),
				Vector2(98, 44), Vector2(104, 18), Vector2(88, -4), Vector2(102, -28), Vector2(94, -52), Vector2(68, -60),
				Vector2(48, -44), Vector2(46, -16), Vector2(46, 16), Vector2(46, 42), Vector2(46, 68),
				Vector2(32, 88), Vector2(4, 92), Vector2(-24, 80), Vector2(-38, 52), Vector2(-36, 18), Vector2(-36, -16), Vector2(-28, -44), Vector2(-10, -54), Vector2(0, -44),
			]),
			"finish_point": Vector2(0, -8),
			"grid_point": Vector2(0, -15),
			"pit_entry": Vector2.ZERO,
			"pit_exit": Vector2.ZERO,
			"pit_side": -1.0,
			"bridges": [
				{"start_t": 0.08, "end_t": 0.25, "height": 6.2, "ramp": 32.0, "label": "LAVA BRIDGE"},
			],
			"sections_t": [
				{"t": 0.0, "surface": T, "width": 5.4},
				{"t": 0.27, "surface": G, "width": 4.9},
				{"t": 0.56, "surface": S, "width": 5.2},
				{"t": 0.78, "surface": T, "width": 5.4},
			],
			"kickers_t": [
				{"t": 0.36, "height": 1.75, "run_up": 9.0, "sign": "LAVA JUMP"},
				{"t": 0.85, "height": 1.4, "run_up": 8.0, "sign": "CRATER HOP"},
			],
			"whoops_t": [
				{"t": 0.62, "height": 0.42, "count": 4, "sign": "ASH RIDGES"},
			],
			"boost_pads_t": [0.16, 0.50, 0.90],
			"fords_t": [
				{"t": 0.69, "length": 11.0, "sign": "HOT SPRING"},
			],
			"water_color": Color(0.95, 0.42, 0.14, 0.78),
			"palettes": {
				T: [Color(0.20, 0.14, 0.14), Color(0.28, 0.16, 0.13), Color(0.92, 0.35, 0.08), Color(0.18, 0.16, 0.18), Color(0.12, 0.11, 0.13), Color(0.24, 0.21, 0.22)],
				G: [Color(0.24, 0.15, 0.13), Color(0.36, 0.22, 0.16), Color(0.42, 0.28, 0.22), Color(0.34, 0.26, 0.24), Color(0.24, 0.18, 0.17), Color(0.42, 0.33, 0.30)],
				S: [Color(0.32, 0.14, 0.10), Color(0.55, 0.24, 0.12), Color(0.46, 0.24, 0.18), Color(0.42, 0.25, 0.20), Color(0.30, 0.17, 0.14), Color(0.52, 0.32, 0.24)],
			},
			"gate_names": {G: "BASALT RIDGE", S: "ASH CANYON"},
			"gate_colours": {G: Color(1.0, 0.42, 0.12), S: Color(1.0, 0.65, 0.15)},
			"bridge_style": {
				"deck": Color(0.18, 0.16, 0.17),
				"rail": Color(0.28, 0.24, 0.24),
				"accent": Color(1.0, 0.38, 0.06),
				"pillar": Color(0.16, 0.13, 0.14),
				"arch": Color(0.24, 0.18, 0.18),
				"glow": true,
			},
			"barrier_style": {
				"kind": "rails",
				"primary": Color(0.26, 0.22, 0.22),
				"secondary": Color(1.0, 0.38, 0.08),
				"post": Color(0.14, 0.12, 0.13),
			},
			"env": {
				"bg": Color(0.38, 0.14, 0.08),
				"sky_top": Color(0.14, 0.05, 0.06),
				"sky_horizon": Color(0.72, 0.28, 0.10),
				"ground_horizon": Color(0.38, 0.12, 0.05),
				"ground_bottom": Color(0.10, 0.04, 0.03),
				"ambient": Color(0.72, 0.36, 0.22),
				"ambient_energy": 0.92,
				"sun_color": Color(1.0, 0.68, 0.40),
				"sun_energy": 1.48,
				"glow": 1.55,
				"fog_color": Color(0.46, 0.18, 0.10),
				"fog_begin": 58.0,
				"fog_end": 190.0,
				"fog_density": 0.62,
				"exposure": 1.08,
				"contrast": 1.10,
				"saturation": 1.14,
			},
		},

		"neon_tokyo": {
			"id": "neon_tokyo",
			"theme": "CYBER EXPRESSWAY",
			"accent": Color(1.0, 0.16, 0.64),
			"bg_tint": Color(0.08, 0.04, 0.16),
			"banner": "NEON TOKYO",
			"seed": 88,
			"build_ground_mesh": true,
			"build_default_grandstand": true,
			"points": PackedVector2Array([
				Vector2(0, -32), Vector2(0, -12), Vector2(0, 8), Vector2(0, 28), Vector2(0, 44),
				Vector2(16, 54), Vector2(36, 54), Vector2(56, 54), Vector2(76, 54),
				Vector2(92, 38), Vector2(92, 12), Vector2(92, -14), Vector2(92, -38),
				Vector2(108, -52), Vector2(128, -42), Vector2(134, -16), Vector2(126, 6), Vector2(110, 12),
				Vector2(92, 12), Vector2(72, 12),
				Vector2(54, 18), Vector2(46, 36), Vector2(46, 54), Vector2(46, 74),
				Vector2(28, 86), Vector2(0, 86), Vector2(-26, 74), Vector2(-38, 46), Vector2(-38, 14), Vector2(-38, -18), Vector2(-28, -44), Vector2(-10, -52), Vector2(0, -44),
			]),
			"finish_point": Vector2(0, -6),
			"grid_point": Vector2(0, -13),
			"pit_entry": Vector2(0, -28),
			"pit_exit": Vector2(0, 34),
			"pit_side": -1.0,
			"bridges": [
				{"start_t": 0.44, "end_t": 0.74, "height": 6.0, "ramp": 36.0, "label": "WANGAN SKYWAY"},
			],
			"sections_t": [
				{"t": 0.0, "surface": T, "width": 5.6},
			],
			"kickers_t": [
				{"t": 0.85, "height": 1.45, "run_up": 8.0, "sign": "SKY RAMP"},
			],
			"whoops_t": [],
			"boost_pads_t": [0.14, 0.29, 0.53, 0.65, 0.89],
			"fords_t": [],
			"palettes": {
				T: [Color(0.06, 0.06, 0.13), Color(0.10, 0.08, 0.20), Color(1.0, 0.18, 0.66), Color(0.13, 0.14, 0.20), Color(0.09, 0.10, 0.15), Color(0.20, 0.22, 0.30)],
			},
			"gate_names": {},
			"gate_colours": {},
			"bridge_style": {
				"deck": Color(0.12, 0.13, 0.22),
				"rail": Color(0.18, 0.20, 0.30),
				"accent": Color(1.0, 0.16, 0.64),
				"pillar": Color(0.16, 0.18, 0.28),
				"arch": Color(0.18, 0.20, 0.32),
				"glow": true,
			},
			"barrier_style": {
				"kind": "rails",
				"primary": Color(0.08, 0.92, 1.0),
				"secondary": Color(1.0, 0.16, 0.64),
				"post": Color(0.18, 0.19, 0.28),
			},
			"env": {
				"bg": Color(0.04, 0.03, 0.12),
				"sky_top": Color(0.02, 0.02, 0.09),
				"sky_horizon": Color(0.18, 0.10, 0.34),
				"ground_horizon": Color(0.10, 0.06, 0.22),
				"ground_bottom": Color(0.02, 0.02, 0.06),
				"sky_energy": 0.85,
				"ambient": Color(0.46, 0.38, 0.78),
				"ambient_energy": 1.05,
				"sun_color": Color(0.84, 0.80, 1.0),
				"sun_energy": 1.25,
				"glow": 1.65,
				"fog_color": Color(0.10, 0.07, 0.24),
				"fog_begin": 62.0,
				"fog_end": 195.0,
				"fog_density": 0.58,
				"exposure": 1.08,
				"contrast": 1.10,
				"saturation": 1.15,
			},
		},

		"egypt": {
			"id": "egypt",
			"theme": "ANCIENT PYRAMIDS",
			"accent": Color(0.96, 0.72, 0.18),
			"bg_tint": Color(0.20, 0.14, 0.06),
			"banner": "PHARAOH'S DUNES",
			"seed": 33,
			"build_ground_mesh": true,
			"build_default_grandstand": true,
			"points": PackedVector2Array([
				Vector2(0, -30), Vector2(0, -10), Vector2(0, 10), Vector2(0, 28),
				Vector2(16, 40), Vector2(38, 40), Vector2(58, 40), Vector2(80, 40),
				Vector2(102, 32), Vector2(112, 10), Vector2(102, -12), Vector2(90, -26), Vector2(96, -48), Vector2(78, -60), Vector2(60, -50),
				Vector2(58, -26), Vector2(58, -2), Vector2(58, 20), Vector2(58, 40), Vector2(58, 62),
				Vector2(40, 76), Vector2(12, 76), Vector2(-14, 66), Vector2(-28, 42), Vector2(-30, 12), Vector2(-30, -16), Vector2(-24, -42), Vector2(-8, -50), Vector2(0, -42),
			]),
			"finish_point": Vector2(0, -6),
			"grid_point": Vector2(0, -13),
			"pit_entry": Vector2.ZERO,
			"pit_exit": Vector2.ZERO,
			"pit_side": -1.0,
			"bridges": [
				{"start_t": 0.51, "end_t": 0.72, "height": 5.8, "ramp": 34.0, "label": "ROYAL AQUEDUCT"},
			],
			"sections_t": [
				{"t": 0.0, "surface": T, "width": 5.4},
				{"t": 0.12, "surface": S, "width": 5.3},
				{"t": 0.42, "surface": G, "width": 4.9},
				{"t": 0.52, "surface": T, "width": 5.4},
				{"t": 0.74, "surface": S, "width": 5.3},
				{"t": 0.90, "surface": T, "width": 5.4},
			],
			"kickers_t": [
				{"t": 0.30, "height": 1.65, "run_up": 9.0, "sign": "DUNE JUMP"},
			],
			"whoops_t": [
				{"t": 0.80, "height": 0.40, "count": 4, "sign": "SAND DUNES"},
			],
			"boost_pads_t": [0.24, 0.62, 0.92],
			"fords_t": [
				{"t": 0.19, "length": 13.0, "sign": "NILE OASIS"},
			],
			"water_color": Color(0.14, 0.72, 0.76, 0.74),
			"palettes": {
				T: [Color(0.92, 0.78, 0.50), Color(0.84, 0.68, 0.42), Color(0.95, 0.76, 0.24), Color(0.76, 0.64, 0.46), Color(0.66, 0.54, 0.38), Color(0.84, 0.72, 0.54)],
				S: [Color(0.95, 0.80, 0.48), Color(0.90, 0.72, 0.42), Color(0.86, 0.66, 0.36), Color(0.97, 0.84, 0.56), Color(0.84, 0.66, 0.38), Color(0.99, 0.88, 0.64)],
				G: [Color(0.86, 0.70, 0.44), Color(0.76, 0.58, 0.36), Color(0.70, 0.50, 0.32), Color(0.78, 0.60, 0.40), Color(0.62, 0.45, 0.29), Color(0.84, 0.66, 0.46)],
			},
			"gate_names": {S: "GREAT DUNES", G: "TEMPLE RUINS"},
			"gate_colours": {S: Color(0.98, 0.72, 0.16), G: Color(0.88, 0.50, 0.22)},
			"bridge_style": {
				"deck": Color(0.84, 0.68, 0.44),
				"rail": Color(0.90, 0.76, 0.52),
				"accent": Color(0.16, 0.66, 0.76),
				"pillar": Color(0.82, 0.66, 0.42),
				"arch": Color(0.88, 0.72, 0.44),
				"glow": false,
			},
			"barrier_style": {
				"kind": "blocks",
				"primary": Color(0.88, 0.72, 0.46),
				"secondary": Color(0.76, 0.58, 0.34),
				"post": Color(0.72, 0.54, 0.32),
			},
			"env": {
				"bg": Color(0.86, 0.80, 0.64),
				"sky_top": Color(0.24, 0.56, 0.88),
				"sky_horizon": Color(0.96, 0.86, 0.66),
				"ground_horizon": Color(0.88, 0.72, 0.48),
				"ground_bottom": Color(0.58, 0.42, 0.24),
				"ambient": Color(0.86, 0.76, 0.56),
				"ambient_energy": 0.96,
				"sun_color": Color(1.0, 0.92, 0.72),
				"sun_energy": 1.46,
				"glow": 0.95,
				"fog_color": Color(0.92, 0.82, 0.62),
				"fog_begin": 66.0,
				"fog_end": 205.0,
				"fog_density": 0.52,
				"exposure": 1.04,
			},
		},

		"candy": {
			"id": "candy",
			"theme": "SUGAR RUSH",
			"accent": Color(1.0, 0.42, 0.72),
			"bg_tint": Color(0.20, 0.08, 0.15),
			"banner": "CANDY KINGDOM",
			"seed": 55,
			"build_ground_mesh": true,
			"build_default_grandstand": true,
			"points": PackedVector2Array([
				Vector2(0, -28), Vector2(0, -8), Vector2(0, 12), Vector2(0, 32),
				Vector2(14, 54), Vector2(38, 56),
				Vector2(54, 30), Vector2(66, 0), Vector2(80, -30),
				Vector2(98, -50), Vector2(120, -42), Vector2(124, -14), Vector2(110, 8),
				Vector2(116, 36), Vector2(102, 56), Vector2(80, 36), Vector2(66, 0), Vector2(50, -34),
				Vector2(36, -56), Vector2(12, -56), Vector2(0, -44),
			]),
			"finish_point": Vector2(0, -4),
			"grid_point": Vector2(0, -11),
			"pit_entry": Vector2.ZERO,
			"pit_exit": Vector2.ZERO,
			"pit_side": -1.0,
			"bridges": [
				{"start_t": 0.65, "end_t": 0.87, "height": 5.6, "ramp": 32.0, "label": "WAFER BRIDGE"},
			],
			"sections_t": [
				{"t": 0.0, "surface": T, "width": 5.5},
				{"t": 0.22, "surface": M, "width": 5.2},
				{"t": 0.40, "surface": I, "width": 5.6},
				{"t": 0.64, "surface": T, "width": 5.5},
			],
			"kickers_t": [
				{"t": 0.56, "height": 1.6, "run_up": 8.0, "sign": "SUGAR JUMP"},
			],
			"whoops_t": [
				{"t": 0.14, "height": 0.40, "count": 4, "sign": "GUMDROPS"},
			],
			"boost_pads_t": [0.08, 0.76, 0.92],
			"fords_t": [],
			"palettes": {
				T: [Color(0.56, 0.92, 0.74), Color(1.0, 0.74, 0.86), Color(1.0, 0.42, 0.68), Color(0.96, 0.84, 0.64), Color(0.88, 0.72, 0.50), Color(0.99, 0.90, 0.74)],
				M: [Color(0.98, 0.72, 0.84), Color(0.55, 0.32, 0.22), Color(0.42, 0.22, 0.14), Color(0.36, 0.18, 0.10), Color(0.26, 0.12, 0.06), Color(0.46, 0.24, 0.14)],
				I: [Color(0.76, 0.92, 1.0), Color(0.96, 0.86, 0.98), Color(1.0, 0.60, 0.82), Color(0.98, 0.92, 0.99), Color(0.86, 0.78, 0.96), Color(1.0, 0.98, 1.0)],
			},
			"gate_names": {M: "CHOCOLATE RIVER", I: "FROSTING DRIFT"},
			"gate_colours": {M: Color(0.56, 0.28, 0.14), I: Color(0.98, 0.54, 0.84)},
			"bridge_style": {
				"deck": Color(0.94, 0.76, 0.50),
				"rail": Color(1.0, 0.56, 0.78),
				"accent": Color(1.0, 0.98, 0.96),
				"pillar": Color(0.98, 0.86, 0.68),
				"arch": Color(1.0, 0.34, 0.58),
				"glow": false,
			},
			"barrier_style": {
				"kind": "candy",
				"primary": Color(1.0, 0.34, 0.56),
				"secondary": Color(1.0, 0.98, 0.96),
				"post": Color(0.98, 0.92, 0.95),
			},
			"env": {
				"bg": Color(0.98, 0.76, 0.90),
				"sky_top": Color(0.68, 0.54, 0.96),
				"sky_horizon": Color(1.0, 0.82, 0.92),
				"ground_horizon": Color(0.96, 0.74, 0.86),
				"ground_bottom": Color(0.66, 0.46, 0.64),
				"ambient": Color(0.92, 0.82, 0.94),
				"ambient_energy": 0.98,
				"sun_color": Color(1.0, 0.97, 0.94),
				"sun_energy": 1.30,
				"glow": 1.05,
				"fog_color": Color(0.98, 0.82, 0.92),
				"fog_begin": 68.0,
				"fog_end": 210.0,
				"fog_density": 0.45,
				"exposure": 1.02,
				"saturation": 1.12,
			},
		},

		"glacier": {
			"id": "glacier",
			"theme": "ALPINE SKI RESORT",
			"accent": Color(0.38, 0.82, 1.0),
			"bg_tint": Color(0.06, 0.14, 0.22),
			"banner": "GLACIER PEAK",
			"seed": 64,
			"build_ground_mesh": true,
			"build_default_grandstand": true,
			"points": PackedVector2Array([
				Vector2(0, -34), Vector2(0, -14), Vector2(0, 6), Vector2(0, 26), Vector2(0, 46),
				Vector2(-16, 64), Vector2(-40, 66), Vector2(-58, 50),
				Vector2(-58, 26), Vector2(-58, 2), Vector2(-58, -22), Vector2(-58, -44),
				Vector2(-74, -62), Vector2(-98, -60), Vector2(-114, -40), Vector2(-112, -16), Vector2(-96, -4),
				Vector2(-76, -4), Vector2(-58, -4), Vector2(-38, -4),
				Vector2(-26, -24), Vector2(-28, -48), Vector2(-14, -60), Vector2(0, -50),
			]),
			"finish_point": Vector2(0, -6),
			"grid_point": Vector2(0, -13),
			"pit_entry": Vector2(0, -30),
			"pit_exit": Vector2(0, 36),
			"pit_side": -1.0,
			"bridges": [
				{"start_t": 0.65, "end_t": 0.87, "height": 6.0, "ramp": 34.0, "label": "ALPINE SKY BRIDGE"},
			],
			"sections_t": [
				{"t": 0.0, "surface": T, "width": 5.5},
				{"t": 0.20, "surface": I, "width": 5.8},
				{"t": 0.56, "surface": G, "width": 5.0},
				{"t": 0.70, "surface": T, "width": 5.5},
			],
			"kickers_t": [
				{"t": 0.17, "height": 1.7, "run_up": 9.0, "sign": "SKI JUMP"},
			],
			"whoops_t": [],
			"boost_pads_t": [0.35, 0.76, 0.93],
			"fords_t": [
				{"t": 0.41, "length": 11.0, "sign": "ICE MELT"},
			],
			"water_color": Color(0.28, 0.74, 0.96, 0.76),
			"palettes": {
				T: [Color(0.92, 0.96, 1.0), Color(0.84, 0.90, 0.98), Color(0.24, 0.62, 0.94), Color(0.26, 0.30, 0.36), Color(0.20, 0.24, 0.30), Color(0.32, 0.36, 0.42)],
				I: [Color(0.94, 0.97, 1.0), Color(0.84, 0.92, 1.0), Color(0.68, 0.88, 0.99), Color(0.66, 0.86, 0.98), Color(0.50, 0.76, 0.94), Color(0.82, 0.94, 1.0)],
				G: [Color(0.90, 0.94, 0.98), Color(0.76, 0.80, 0.84), Color(0.62, 0.60, 0.58), Color(0.68, 0.66, 0.64), Color(0.54, 0.52, 0.50), Color(0.76, 0.74, 0.72)],
			},
			"gate_names": {I: "GLACIER RUN", G: "MOUNTAIN PASS"},
			"gate_colours": {I: Color(0.32, 0.80, 1.0), G: Color(0.98, 0.52, 0.16)},
			"bridge_style": {
				"deck": Color(0.48, 0.32, 0.20),
				"rail": Color(0.66, 0.46, 0.30),
				"accent": Color(0.96, 0.36, 0.14),
				"pillar": Color(0.42, 0.48, 0.56),
				"arch": Color(0.88, 0.26, 0.18),
				"glow": false,
			},
			"barrier_style": {},
			"env": {
				"bg": Color(0.62, 0.80, 0.98),
				"sky_top": Color(0.18, 0.48, 0.88),
				"sky_horizon": Color(0.80, 0.92, 1.0),
				"ground_horizon": Color(0.76, 0.86, 0.96),
				"ground_bottom": Color(0.42, 0.56, 0.72),
				"ambient": Color(0.72, 0.84, 0.98),
				"ambient_energy": 1.02,
				"sun_color": Color(0.96, 0.98, 1.0),
				"sun_energy": 1.38,
				"glow": 1.0,
				"fog_color": Color(0.80, 0.90, 0.99),
				"fog_begin": 68.0,
				"fog_end": 210.0,
				"fog_density": 0.48,
				"exposure": 1.02,
			},
		},

		"jungle": {
			"id": "jungle",
			"theme": "PREHISTORIC RAINFOREST",
			"accent": Color(0.24, 0.82, 0.38),
			"bg_tint": Color(0.05, 0.15, 0.08),
			"banner": "JURASSIC JUNGLE",
			"seed": 91,
			"build_ground_mesh": true,
			"build_default_grandstand": true,
			"points": PackedVector2Array([
				Vector2(0, -30), Vector2(0, -10), Vector2(0, 10), Vector2(0, 30),
				Vector2(10, 52), Vector2(32, 64), Vector2(56, 56), Vector2(78, 66), Vector2(102, 56), Vector2(112, 32), Vector2(96, 16),
				Vector2(74, 24), Vector2(58, 12), Vector2(58, -14), Vector2(58, -40),
				Vector2(68, -62), Vector2(92, -68), Vector2(114, -52), Vector2(116, -26), Vector2(98, -14),
				Vector2(78, -14), Vector2(58, -14), Vector2(38, -14),
				Vector2(26, -34), Vector2(20, -56), Vector2(4, -56), Vector2(-4, -42),
			]),
			"finish_point": Vector2(0, -6),
			"grid_point": Vector2(0, -13),
			"pit_entry": Vector2.ZERO,
			"pit_exit": Vector2.ZERO,
			"pit_side": -1.0,
			"bridges": [
				{"start_t": 0.41, "end_t": 0.61, "height": 5.8, "ramp": 34.0, "label": "TEMPLE BRIDGE"},
			],
			"sections_t": [
				{"t": 0.0, "surface": T, "width": 5.2},
				{"t": 0.15, "surface": M, "width": 4.9},
				{"t": 0.38, "surface": T, "width": 5.2},
				{"t": 0.62, "surface": G, "width": 4.9},
				{"t": 0.77, "surface": M, "width": 5.1},
				{"t": 0.91, "surface": T, "width": 5.2},
			],
			"kickers_t": [
				{"t": 0.25, "height": 1.6, "run_up": 8.0, "sign": "LOG JUMP"},
			],
			"whoops_t": [
				{"t": 0.68, "height": 0.42, "count": 4, "sign": "TREE ROOTS"},
			],
			"boost_pads_t": [0.10, 0.51, 0.94],
			"fords_t": [
				{"t": 0.81, "length": 14.0, "sign": "RIVER FORD"},
			],
			"water_color": Color(0.18, 0.64, 0.56, 0.76),
			"palettes": {
				T: [Color(0.14, 0.42, 0.22), Color(0.22, 0.46, 0.24), Color(0.56, 0.58, 0.50), Color(0.46, 0.48, 0.42), Color(0.36, 0.38, 0.33), Color(0.54, 0.56, 0.48)],
				M: [Color(0.11, 0.36, 0.18), Color(0.24, 0.34, 0.16), Color(0.42, 0.28, 0.16), Color(0.35, 0.22, 0.12), Color(0.22, 0.14, 0.07), Color(0.43, 0.29, 0.16)],
				G: [Color(0.14, 0.44, 0.22), Color(0.34, 0.44, 0.24), Color(0.58, 0.44, 0.28), Color(0.66, 0.50, 0.34), Color(0.50, 0.36, 0.22), Color(0.72, 0.56, 0.38)],
			},
			"gate_names": {M: "RAPTOR SWAMP", G: "RUIN TRAIL"},
			"gate_colours": {M: Color(0.30, 0.86, 0.38), G: Color(0.96, 0.74, 0.20)},
			"bridge_style": {
				"deck": Color(0.44, 0.46, 0.40),
				"rail": Color(0.54, 0.56, 0.48),
				"accent": Color(0.32, 0.72, 0.30),
				"pillar": Color(0.40, 0.42, 0.36),
				"arch": Color(0.50, 0.52, 0.44),
				"glow": false,
			},
			"barrier_style": {
				"kind": "blocks",
				"primary": Color(0.48, 0.50, 0.42),
				"secondary": Color(0.34, 0.48, 0.28),
				"post": Color(0.38, 0.40, 0.34),
			},
			"env": {
				"bg": Color(0.44, 0.74, 0.64),
				"sky_top": Color(0.14, 0.48, 0.62),
				"sky_horizon": Color(0.66, 0.88, 0.76),
				"ground_horizon": Color(0.32, 0.52, 0.36),
				"ground_bottom": Color(0.10, 0.22, 0.14),
				"ambient": Color(0.48, 0.70, 0.54),
				"ambient_energy": 0.96,
				"sun_color": Color(1.0, 0.96, 0.80),
				"sun_energy": 1.36,
				"glow": 0.98,
				"fog_color": Color(0.56, 0.78, 0.68),
				"fog_begin": 62.0,
				"fog_end": 195.0,
				"fog_density": 0.55,
				"exposure": 1.04,
				"saturation": 1.10,
			},
		},
	}

# Catmull-Rom 2D sampling (matches CircuitBuilder) for crisp overhead track previews in the menu
static func sample_loop(points: PackedVector2Array, samples_per_seg: int = 12) -> PackedVector2Array:
	var out := PackedVector2Array()
	var n: int = points.size()
	if n < 3:
		return points
	for j in n:
		var p0: Vector2 = points[(j - 1 + n) % n]
		var p1: Vector2 = points[j]
		var p2: Vector2 = points[(j + 1) % n]
		var p3: Vector2 = points[(j + 2) % n]
		for k in samples_per_seg:
			var t: float = float(k) / float(samples_per_seg)
			var t2: float = t * t
			var t3: float = t2 * t
			var p: Vector2 = 0.5 * ((2.0 * p1) + (-p0 + p2) * t + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2 + (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t3)
			out.append(p)
	return out

# Returns structured 2D preview info for ANY track entry in RaceSettings.TRACKS:
# {pts: PackedVector2Array, closed: bool, bridges: Array[{start_t, end_t}], accent: Color,
#  bg: Color, road_color: Color, bridge_color: Color, theme: String, length_m: int,
#  has_pit: bool, has_bridges: bool, tags: Array[String]}
static func preview_for(track_entry: Dictionary) -> Dictionary:
	var tid: String = str(track_entry.get("id", ""))
	if tid != "" and not get_config(tid).is_empty():
		var cfg: Dictionary = get_config(tid)
		var pts: PackedVector2Array = sample_loop(cfg["points"], 14)
		var length_m: int = _polyline_length(pts, true)
		var tags: Array[String] = []
		if bool(cfg.get("f1", false)):
			tags.append("F1 GP")
		var brs: Array = cfg.get("bridges", [])
		if not brs.is_empty():
			tags.append("BRIDGE" if brs.size() == 1 else "%d BRIDGES" % brs.size())
		if cfg.get("pit_entry", Vector2.ZERO) != Vector2.ZERO:
			tags.append("PIT LANE")
		if not cfg.get("kickers_t", []).is_empty():
			tags.append("JUMPS")
		if not cfg.get("whoops_t", []).is_empty():
			tags.append("BUMPS")
		if not cfg.get("fords_t", []).is_empty():
			tags.append("SPLASH")
		if not cfg.get("boost_pads_t", []).is_empty():
			tags.append("DRS" if bool(cfg.get("f1", false)) else "BOOSTS")
		return {
			"pts": pts,
			"closed": true,
			"bridges": brs,
			"accent": cfg["accent"],
			"bg": cfg["bg_tint"],
			"road_color": Color(0.84, 0.88, 0.94),
			"bridge_color": cfg["accent"].lightened(0.25),
			"theme": cfg["theme"],
			"length_m": length_m,
			"has_pit": cfg.get("pit_entry", Vector2.ZERO) != Vector2.ZERO,
			"has_bridges": not brs.is_empty(),
			"tags": tags,
		}

	if track_entry.get("custom", false):
		var design: Dictionary = RaceSettings.custom_design()
		var traced: Dictionary = TrackDesign.trace(design)
		return {
			"pts": traced["pos"],
			"closed": true,
			"bridges": [],
			"accent": UIStyle.YELLOW,
			"bg": Color(0.08, 0.11, 0.18),
			"road_color": Color(0.86, 0.88, 0.92),
			"bridge_color": UIStyle.YELLOW,
			"theme": "TRACK BUILDER",
			"length_m": int(round(traced["length"])),
			"has_pit": int(design.get("pit", 0)) != 0,
			"has_bridges": false,
			"tags": ["CUSTOM"],
		}

	var scene: String = str(track_entry.get("scene", ""))
	if scene.ends_with("wildlands.tscn"):
		var wild_pts := PackedVector2Array([
			Vector2(0, -38.25), Vector2(0, -17), Vector2(0, 4.25), Vector2(0, 25.5), Vector2(2.55, 44.2),
			Vector2(13.6, 56.1), Vector2(28.9, 59.5), Vector2(47.6, 59.5), Vector2(64.6, 60.35), Vector2(81.6, 59.5),
			Vector2(96.05, 54.4), Vector2(102.85, 42.5), Vector2(102.85, 28.9), Vector2(105.4, 15.3), Vector2(110.5, 3.4),
			Vector2(105.4, -10.2), Vector2(96.9, -20.4), Vector2(98.6, -30.6), Vector2(107.1, -39.1), Vector2(108.8, -51),
			Vector2(100.3, -60.35), Vector2(86.7, -59.5), Vector2(71.4, -62.9), Vector2(56.1, -71.4), Vector2(39.1, -73.1),
			Vector2(22.1, -78.2), Vector2(6.8, -82.45), Vector2(-10.2, -79.05), Vector2(-18.7, -68), Vector2(-11.9, -52.7),
		])
		var pts := sample_loop(wild_pts, 10)
		return {
			"pts": pts,
			"closed": true,
			"bridges": [],
			"accent": Color(0.95, 0.56, 0.18),
			"bg": Color(0.14, 0.10, 0.06),
			"road_color": Color(0.90, 0.84, 0.72),
			"bridge_color": UIStyle.YELLOW,
			"theme": "MULTI-TERRAIN",
			"length_m": _polyline_length(pts, true),
			"has_pit": true,
			"has_bridges": false,
			"tags": ["PIT LANE", "JUMPS", "ICE", "MUD", "SPLASH"],
		}
	if scene.ends_with("main.tscn"):
		var sprint_pts := PackedVector2Array([
			Vector2(3.75, 11.2), Vector2(3.75, 18.7), Vector2(-11.2, 18.7), Vector2(-11.2, 3.75),
			Vector2(-18.7, -3.75), Vector2(-18.7, -18.7), Vector2(3.75, -18.7), Vector2(3.75, 3.75),
		])
		return {
			"pts": sprint_pts,
			"closed": true,
			"bridges": [],
			"accent": UIStyle.SKY,
			"bg": Color(0.06, 0.12, 0.18),
			"road_color": Color(0.84, 0.88, 0.94),
			"bridge_color": UIStyle.SKY,
			"theme": "CLASSIC CIRCUIT",
			"length_m": _polyline_length(sprint_pts, true),
			"has_pit": false,
			"has_bridges": false,
			"tags": ["TARMAC", "FAST LAPS"],
		}
	if scene.ends_with("timberline.tscn"):
		var timber_pts := PackedVector2Array([
			Vector2(3.75, -22), Vector2(3.75, 22), Vector2(-11.2, 22), Vector2(-11.2, 30),
			Vector2(-34, 30), Vector2(-34, -8), Vector2(-26, -8), Vector2(-26, -15), Vector2(-34, -15), Vector2(-34, -31),
			Vector2(-29, -39), Vector2(-20, -42.5), Vector2(-11, -41.5), Vector2(-3, -45), Vector2(4, -52),
			Vector2(12, -55), Vector2(19, -51), Vector2(19, -42), Vector2(13, -35.5), Vector2(4.5, -30.5),
		])
		return {
			"pts": timber_pts,
			"closed": true,
			"bridges": [],
			"accent": Color(0.34, 0.78, 0.44),
			"bg": Color(0.06, 0.14, 0.10),
			"road_color": Color(0.84, 0.88, 0.80),
			"bridge_color": Color(0.34, 0.78, 0.44),
			"theme": "FOREST RALLY",
			"length_m": _polyline_length(timber_pts, true),
			"has_pit": false,
			"has_bridges": false,
			"tags": ["GRAVEL", "JUMP"],
		}
	# Gauntlet (straight obstacle sprint)
	var gauntlet_pts := PackedVector2Array([Vector2(0, 0), Vector2(0, -540)])
	return {
		"pts": gauntlet_pts,
		"closed": false,
		"bridges": [],
		"accent": UIStyle.RED,
		"bg": Color(0.16, 0.06, 0.08),
		"road_color": Color(0.88, 0.84, 0.84),
		"bridge_color": UIStyle.RED,
		"theme": "OBSTACLE SPRINT",
		"length_m": 540,
		"has_pit": false,
		"has_bridges": false,
		"tags": ["1 LAP", "OBSTACLES"],
	}

static func _polyline_length(pts: PackedVector2Array, closed: bool) -> int:
	if pts.size() < 2:
		return 0
	var total: float = 0.0
	for i in pts.size() - 1:
		total += pts[i].distance_to(pts[i + 1])
	if closed:
		total += pts[pts.size() - 1].distance_to(pts[0])
	return int(round(total))
