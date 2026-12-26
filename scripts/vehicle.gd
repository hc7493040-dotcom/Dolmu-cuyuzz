extends CharacterBody3D

@export var max_speed := 18.0
@export var acceleration := 8.0
@export var braking := 14.0
@export var steering_speed := 1.45
var is_remote := false
var _visual: Node3D

func _ready() -> void:
	motion_mode = CharacterBody3D.MOTION_MODE_GROUNDED
	floor_snap_length = 0.3
	_build_vehicle()

func _physics_process(delta: float) -> void:
	if is_remote:
		return
	var throttle := Input.get_action_strength("move_forward") - Input.get_action_strength("move_reverse")
	var target_speed := throttle * max_speed
	if absf(throttle) > 0.01:
		velocity.z = move_toward(velocity.z, -target_speed, acceleration * delta)
	else:
		velocity.z = move_toward(velocity.z, 0.0, braking * 0.35 * delta)
	var steer := Input.get_action_strength("steer_right") - Input.get_action_strength("steer_left")
	if absf(velocity.z) > 0.3:
		rotation.y -= steer * steering_speed * delta * signf(velocity.z)
	velocity.x = sin(rotation.y) * -velocity.z
	move_and_slide()
	for index in get_slide_collision_count():
		var collision := get_slide_collision(index)
		if collision.get_collider() is CharacterBody3D:
			# Vehicles collide but intentionally receive no damage.
			pass

func _build_vehicle() -> void:
	_visual = Node3D.new()
	add_child(_visual)
	_add_box(Vector3(0, 0.85, 0), Vector3(1.8, 1.5, 3.6), Color(0.88, 0.78, 0.2))
	_add_box(Vector3(0, 1.75, 0.15), Vector3(1.65, 0.85, 1.9), Color(0.22, 0.48, 0.62))
	for x in [-0.94, 0.94]:
		for z in [-1.15, 1.15]:
			var wheel := MeshInstance3D.new()
			var mesh := CylinderMesh.new()
			mesh.top_radius = 0.34
			mesh.bottom_radius = 0.34
			mesh.height = 0.2
			wheel.mesh = mesh
			wheel.position = Vector3(x, 0.38, z)
			wheel.rotation_degrees.z = 90
			var material := StandardMaterial3D.new()
			material.albedo_color = Color(0.06, 0.06, 0.07)
			wheel.material_override = material
			_visual.add_child(wheel)
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1.8, 1.8, 3.6)
	shape.shape = box
	shape.position.y = 0.9
	add_child(shape)

func _add_box(at: Vector3, dimensions: Vector3, tint: Color) -> void:
	var mesh := BoxMesh.new()
	mesh.size = dimensions
	var visual := MeshInstance3D.new()
	visual.mesh = mesh
	visual.position = at
	var material := StandardMaterial3D.new()
	material.albedo_color = tint
	visual.material_override = material
	_visual.add_child(visual)
