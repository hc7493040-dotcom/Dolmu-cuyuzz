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

	# Original minibus bodywork: lower body, raised passenger cabin and front windscreen.
	_add_box(Vector3(0, 0.88, 0), Vector3(1.92, 1.45, 3.85), Color(0.88, 0.76, 0.16))
	_add_box(Vector3(0, 1.78, 0.22), Vector3(1.78, 0.82, 2.25), Color(0.18, 0.34, 0.40))
	_add_box(Vector3(0, 1.82, -0.92), Vector3(1.72, 0.72, 0.08), Color(0.12, 0.24, 0.30))
	_add_box(Vector3(0, 1.82, 1.35), Vector3(1.72, 0.72, 0.08), Color(0.12, 0.24, 0.30))

	# Side windows and sliding passenger door.
	for side in [-1.0, 1.0]:
		for z in [-0.42, 0.38, 1.02]:
			_add_box(Vector3(side * 0.91, 1.82, z), Vector3(0.045, 0.58, 0.62), Color(0.20, 0.43, 0.52))
		_add_box(Vector3(side * 0.975, 0.92, 0.88), Vector3(0.035, 1.25, 0.82), Color(0.72, 0.61, 0.12))
		_add_box(Vector3(side * 0.99, 1.02, 0.88), Vector3(0.045, 0.12, 0.42), Color(0.18, 0.20, 0.20))

	# Front bumper, grille, headlights and rear lamps.
	_add_box(Vector3(0, 0.48, -1.96), Vector3(1.86, 0.22, 0.12), Color(0.16, 0.17, 0.18))
	_add_box(Vector3(0, 0.91, -1.98), Vector3(0.72, 0.28, 0.055), Color(0.10, 0.12, 0.13))
	for x in [-0.68, 0.68]:
		_add_box(Vector3(x, 1.02, -1.99), Vector3(0.34, 0.24, 0.07), Color(0.96, 0.91, 0.70))
		_add_box(Vector3(x, 0.68, 1.96), Vector3(0.25, 0.32, 0.07), Color(0.72, 0.08, 0.06))
	_add_box(Vector3(0, 1.45, -1.91), Vector3(0.78, 0.25, 0.07), Color(0.92, 0.91, 0.84))

	# Wheels and dark wheel arches.
	for x in [-0.98, 0.98]:
		for z in [-1.22, 1.22]:
			var wheel := MeshInstance3D.new()
			var mesh := CylinderMesh.new()
			mesh.top_radius = 0.36
			mesh.bottom_radius = 0.36
			mesh.height = 0.24
			wheel.mesh = mesh
			wheel.position = Vector3(x, 0.38, z)
			wheel.rotation_degrees.z = 90
			var material := StandardMaterial3D.new()
			material.albedo_color = Color(0.045, 0.05, 0.055)
			wheel.material_override = material
			_visual.add_child(wheel)

	# Front route board.
	_add_box(Vector3(0, 2.20, -1.18), Vector3(0.85, 0.20, 0.08), Color(0.96, 0.82, 0.18))

	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1.92, 1.9, 3.85)
	shape.shape = box
	shape.position.y = 0.95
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
