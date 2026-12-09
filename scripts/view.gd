extends Node3D

@export_group("Properties")
@export var target: Vehicle

@onready var camera: Camera3D = $Camera

const SPEED_FOV_EXTRA: float = 4.5
const BOOST_FOV_EXTRA: float = 10.5
const LOOK_AHEAD_MAX: float = 2.6

var base_fov: float
# Camera shake, in world units; explosions and heavy impacts add to it and it settles on its own
var shake: float = 0.0
var _look_ahead: Vector3 = Vector3.ZERO
var _occludable_labels: Array[Label3D] = []
var _labels_scanned: bool = false

func _ready() -> void:
	base_fov = camera.fov

func add_shake(amount: float) -> void:
	if not GraphicsSettings.camera_shake:
		return
	shake = maxf(shake, amount)

func _scan_labels() -> void:
	_labels_scanned = true
	_occludable_labels.clear()
	var root_node := get_parent()
	if root_node == null:
		return
	var track_node := root_node.get_node_or_null("Track")
	if track_node != null:
		_collect_labels(track_node)

func _collect_labels(node: Node) -> void:
	if node is Label3D:
		_occludable_labels.append(node as Label3D)
	for child in node.get_children():
		_collect_labels(child)

func _physics_process(delta: float) -> void:
	if target == null:
		return

	# Subtle velocity look-ahead opens up corners smoothly without fighting the isometric angle
	var vel := Vector3(target.sphere.linear_velocity.x, 0.0, target.sphere.linear_velocity.z)
	var desired_ahead: Vector3 = vel * 0.19
	if desired_ahead.length() > LOOK_AHEAD_MAX:
		desired_ahead = desired_ahead.normalized() * LOOK_AHEAD_MAX
	_look_ahead = _look_ahead.lerp(desired_ahead, 1.0 - exp(-delta * 4.5))

	# Framerate-independent damped chase follow
	var desired_pos: Vector3 = target.get_vehicle_position() + _look_ahead
	self.position = self.position.lerp(desired_pos, 1.0 - exp(-delta * 6.5))

	# Zoom camera based on real ground speed
	var speed_norm: float = clampf(vel.length() / 13.5, 0.0, 1.35)
	var target_z: float = lerpf(11.2, 19.6, clampf(speed_norm, 0.0, 1.0))
	if target.is_boosting():
		target_z += 1.4
	camera.position.z = lerpf(camera.position.z, target_z, 1.0 - exp(-delta * 2.2))

	# Dynamic speed FOV + energetic boost kick
	var fov_target: float = base_fov + clampf(speed_norm, 0.0, 1.0) * SPEED_FOV_EXTRA
	if target.is_boosting():
		fov_target += BOOST_FOV_EXTRA
	camera.fov = lerpf(camera.fov, fov_target, 1.0 - exp(-delta * 5.0))

	# Smooth trauma shake decay
	if GraphicsSettings.camera_shake and shake > 0.001:
		shake = move_toward(shake, 0.0, delta * 1.65)
		camera.h_offset = randf_range(-1.0, 1.0) * shake
		camera.v_offset = randf_range(-1.0, 1.0) * shake
	else:
		shake = 0.0
		camera.h_offset = 0.0
		camera.v_offset = 0.0

	# Keep camera-to-car see-through occlusion updated for bridges, buildings & scenery
	if camera.current and get_viewport() == get_tree().root:
		var cam_p: Vector3 = camera.global_position
		var car_p: Vector3 = target.get_vehicle_position()
		TrackMaterials.update_occlusion(cam_p, car_p, true)
		_update_label_occlusion(cam_p, car_p, delta)

func _update_label_occlusion(cam_p: Vector3, car_p: Vector3, delta: float) -> void:
	if not _labels_scanned:
		_scan_labels()
	if _occludable_labels.is_empty():
		return
	var aim: Vector3 = car_p + Vector3(0.0, 0.72, 0.0)
	var seg: Vector3 = aim - cam_p
	var seg_len: float = seg.length()
	if seg_len < 1.5:
		return
	var dir: Vector3 = seg / seg_len
	for lbl in _occludable_labels:
		if not is_instance_valid(lbl):
			continue
		var rel: Vector3 = lbl.global_position - cam_p
		var proj: float = rel.dot(dir)
		var blocked: bool = false
		if proj > 0.5 and proj < seg_len - 0.8:
			var perp: float = (rel - dir * proj).length()
			blocked = perp < 5.5
		var target_a: float = 0.14 if blocked else 1.0
		var next_a: float = lerpf(lbl.modulate.a, target_a, minf(delta * 10.0, 1.0))
		lbl.modulate.a = next_a
		lbl.outline_modulate.a = next_a
