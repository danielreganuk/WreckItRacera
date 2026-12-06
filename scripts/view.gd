extends Node3D

@export_group("Properties")
@export var target: Vehicle

@onready var camera: Camera3D = $Camera

const BOOST_FOV_EXTRA: float = 10.0

var base_fov: float
# Camera shake, in world units; explosions add to it and it settles on its own
var shake: float = 0.0
var _occludable_labels: Array[Label3D] = []
var _labels_scanned: bool = false

# Functions

func _ready() -> void:
	base_fov = camera.fov

func add_shake(amount: float) -> void:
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

	# Ease position towards target vehicle position
	self.position = self.position.lerp(target.get_vehicle_position(), delta * 4)

	# Zoom camera based on the speed of the vehicle
	var speed_factor: float = clampf(absf(target.linear_speed), 0.0, 1.0)
	var target_z: float = remap(speed_factor, 0.0, 1.0, 10.0, 20.0)
	camera.position.z = lerpf(camera.position.z, target_z, delta * 0.5)

	# Widen the view while boosting or on nitro, for a sense of speed
	var fov_target: float = base_fov + (BOOST_FOV_EXTRA if target.is_boosting() else 0.0)
	camera.fov = lerpf(camera.fov, fov_target, delta * 3.0)

	# Shake
	shake = move_toward(shake, 0.0, delta * 1.2)
	camera.h_offset = randf_range(-1.0, 1.0) * shake
	camera.v_offset = randf_range(-1.0, 1.0) * shake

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
