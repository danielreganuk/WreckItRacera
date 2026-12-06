extends Node3D

@export_group("Properties")
@export var target: Vehicle

@onready var camera = $Camera

const BOOST_FOV_EXTRA: float = 10.0

var base_fov: float
# Camera shake, in world units; explosions add to it and it settles on its own
var shake: float = 0.0

# Functions

func _ready() -> void:
	base_fov = camera.fov

func add_shake(amount: float) -> void:
	shake = maxf(shake, amount)

func _physics_process(delta):

	# Ease position towards target vehicle position

	self.position = self.position.lerp(target.get_vehicle_position(), delta * 4)

	# Zoom camera based on the speed of the vehicle

	var speed_factor = clamp(abs(target.linear_speed), 0.0, 1.0)
	var target_z = remap(speed_factor, 0.0, 1.0, 10, 20)

	camera.position.z = lerp(camera.position.z, target_z, delta * 0.5)

	# Widen the view while boosting or on nitro, for a sense of speed
	var fov_target: float = base_fov + (BOOST_FOV_EXTRA if target.is_boosting() else 0.0)
	camera.fov = lerpf(camera.fov, fov_target, delta * 3.0)

	# Shake
	shake = move_toward(shake, 0.0, delta * 1.2)
	camera.h_offset = randf_range(-1.0, 1.0) * shake
	camera.v_offset = randf_range(-1.0, 1.0) * shake
