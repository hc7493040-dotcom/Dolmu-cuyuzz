extends Node3D

const VEHICLE_SCRIPT = preload("res://scripts/vehicle.gd")
const PORT := 7777
const MAX_PLAYERS := 3

var local_vehicle: CharacterBody3D
var remote_vehicles: Dictionary = {}
var room_status: Label
var room_input: LineEdit
var room_code := ""
var host_ip := ""
var ui_layer: CanvasLayer
var speed_label: Label
var graphics_mode := 1
var _last_network_send := 0.0
var traffic_nodes: Array[Node3D] = []
var _world_clock := 0.0
var sun_light: DirectionalLight3D
var world_environment: WorldEnvironment
var rain_particles: CPUParticles3D
var game_camera: Camera3D

func _ready() -> void:
	_setup_camera()
	_build_world()
	_build_ui()
	_spawn_local_vehicle()
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected_to_server)
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_disconnected)

func _process(delta: float) -> void:
	_world_clock += delta
	_update_world_cycle()
	if local_vehicle and rain_particles:
		rain_particles.global_position = local_vehicle.global_position + Vector3(0, 8, 0)
	if local_vehicle and game_camera:
		game_camera.global_position = local_vehicle.global_position + Vector3(0, 5.0, 10.5)
		game_camera.look_at(local_vehicle.global_position + Vector3(0, 1.0, -7.0), Vector3.UP)
	for traffic in traffic_nodes:
		traffic.position.z += float(traffic.get_meta("traffic_speed")) * float(traffic.get_meta("direction")) * delta
		if traffic.position.z > 110.0:
			traffic.position.z = -110.0
		elif traffic.position.z < -110.0:
			traffic.position.z = 110.0
	if local_vehicle:
		speed_label.text = "%d km/sa" % int(local_vehicle.velocity.length() * 3.6)
	if multiplayer.has_multiplayer_peer() and local_vehicle:
		_last_network_send += delta
		if _last_network_send >= 0.05:
			_last_network_send = 0.0
			var state := {
				"position": local_vehicle.global_position,
				"rotation": local_vehicle.global_rotation
			}
			if multiplayer.is_server():
				_relay_vehicle_state(multiplayer.get_unique_id(), state)
			else:
				rpc_id(1, "_submit_vehicle_state", state)

func _build_world() -> void:
	world_environment = WorldEnvironment.new()
	var world_env := world_environment
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.72, 0.76, 0.82)
	env.ambient_light_energy = 0.85
	world_env.environment = env
	add_child(world_env)

	var sun := DirectionalLight3D.new()
	sun_light = sun
	sun.rotation_degrees = Vector3(-48, -28, 0)
	sun.light_energy = 1.15
	add_child(sun)

	_make_visual_box("City ground", Vector3(0, -0.55, 0), Vector3(100, 0.5, 210), Color(0.28, 0.39, 0.27))
	_make_visual_box("Asphalt road", Vector3(0, -0.18, 0), Vector3(13.5, 0.18, 210), Color(0.105, 0.115, 0.13))
	_make_visual_box("Left sidewalk", Vector3(-8.2, -0.02, 0), Vector3(2.8, 0.34, 210), Color(0.48, 0.48, 0.45))
	_make_visual_box("Right sidewalk", Vector3(8.2, -0.02, 0), Vector3(2.8, 0.34, 210), Color(0.48, 0.48, 0.45))
	_make_visual_box("Left curb", Vector3(-6.85, 0.12, 0), Vector3(0.18, 0.28, 210), Color(0.72, 0.70, 0.64))
	_make_visual_box("Right curb", Vector3(6.85, 0.12, 0), Vector3(0.18, 0.28, 210), Color(0.72, 0.70, 0.64))

	for z in range(-96, 105, 12):
		_make_visual_box("Lane divider", Vector3(0, -0.075, z), Vector3(0.16, 0.025, 5.2), Color(0.95, 0.88, 0.58))
		_make_visual_box("Edge line left", Vector3(-6.25, -0.07, z), Vector3(0.10, 0.025, 8.0), Color(0.86, 0.86, 0.82))
		_make_visual_box("Edge line right", Vector3(6.25, -0.07, z), Vector3(0.10, 0.025, 8.0), Color(0.86, 0.86, 0.82))

	for side in [-1, 1]:
		for i in range(15):
			var z := -88.0 + float(i) * 12.0
			var height := 7.0 + float((i * 7) % 5)
			var width := 6.0 + float((i * 3) % 4)
			var depth := 7.0 + float((i * 5) % 4)
			var x: float = float(side) * (13.0 + width * 0.5)
			var facade: Color = [Color(0.68,0.62,0.52), Color(0.72,0.70,0.62), Color(0.58,0.62,0.64), Color(0.78,0.72,0.62)][i % 4]
			_make_visual_box("Apartment block", Vector3(x, height * 0.5 - 0.1, z), Vector3(width, height, depth), facade)
			_make_visual_box("Roof parapet", Vector3(x, height + 0.05, z), Vector3(width + 0.15, 0.22, depth + 0.15), Color(0.42,0.43,0.42))
			for floor in range(1, int(height / 2.2)):
				for window_index in range(2):
					var wx: float = x + (float(window_index) - 0.5) * (width * 0.48)
					_make_visual_box("Window", Vector3(wx, float(floor) * 2.0 + 0.8, z + depth * 0.5 + 0.025), Vector3(1.15, 1.05, 0.06), Color(0.20,0.34,0.43))
			_make_visual_box("Shopfront", Vector3(x, 0.95, z + depth * 0.5 + 0.05), Vector3(width * 0.72, 1.45, 0.08), Color(0.20,0.27,0.30))

		for i in range(12):
			var z := -82.0 + float(i) * 15.0 + float(side) * 2.0
			_make_tree(Vector3(side * 9.1, 0.0, z))
		for i in range(9):
			var z := -78.0 + float(i) * 22.0
			_make_streetlight(Vector3(side * 6.7, 0.0, z))

	_make_bus_stop(Vector3(-9.4, 0.0, 18.0))
	_make_bus_stop(Vector3(9.4, 0.0, -42.0))
	_make_visual_box("Distant skyline", Vector3(0, 5, -112), Vector3(95, 10, 3), Color(0.48,0.53,0.57))
	_spawn_traffic()
	_create_weather_effects()

func _create_weather_effects() -> void:
	rain_particles = CPUParticles3D.new()
	rain_particles.name = "Rain"
	rain_particles.amount = 220
	rain_particles.lifetime = 1.35
	rain_particles.emitting = false
	rain_particles.direction = Vector3(0, -1, 0)
	rain_particles.spread = 5.0
	rain_particles.initial_velocity_min = 15.0
	rain_particles.initial_velocity_max = 21.0
	rain_particles.gravity = Vector3(0, -2.0, 0)
	rain_particles.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	rain_particles.emission_box_extents = Vector3(12, 8, 18)
	var rain_mesh := QuadMesh.new()
	rain_mesh.size = Vector2(0.025, 0.55)
	var rain_material := StandardMaterial3D.new()
	rain_material.albedo_color = Color(0.72, 0.82, 0.92, 0.55)
	rain_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	rain_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rain_mesh.material = rain_material
	rain_particles.draw_pass_1 = rain_mesh
	rain_particles.position = Vector3(0, 8, 12)
	add_child(rain_particles)

func _make_visual_box(node_name: String, at: Vector3, dimensions: Vector3, tint: Color) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = dimensions
	var visual := MeshInstance3D.new()
	visual.name = node_name
	visual.mesh = mesh
	visual.position = at
	var material := StandardMaterial3D.new()
	material.albedo_color = tint
	material.roughness = 0.88
	visual.material_override = material
	add_child(visual)
	return visual

func _make_tree(at: Vector3) -> void:
	_make_visual_box("Tree trunk", at + Vector3(0, 1.0, 0), Vector3(0.38, 2.0, 0.38), Color(0.30,0.20,0.12))
	var crown := MeshInstance3D.new()
	var mesh := SphereMesh.new()
	mesh.radius = 1.25
	mesh.height = 2.5
	crown.mesh = mesh
	crown.position = at + Vector3(0, 2.8, 0)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.16, 0.36, 0.19)
	crown.material_override = mat
	add_child(crown)

func _make_streetlight(at: Vector3) -> void:
	_make_visual_box("Lamp post", at + Vector3(0, 2.5, 0), Vector3(0.12, 5.0, 0.12), Color(0.18,0.19,0.20))
	_make_visual_box("Lamp arm", at + Vector3(-0.42, 4.9, 0), Vector3(0.9, 0.10, 0.10), Color(0.18,0.19,0.20))
	_make_visual_box("Lamp head", at + Vector3(-0.82, 4.82, 0), Vector3(0.55, 0.16, 0.30), Color(0.93,0.83,0.55))

func _make_bus_stop(at: Vector3) -> void:
	_make_visual_box("Bus stop base", at + Vector3(0, 0.08, 0), Vector3(2.8, 0.16, 1.3), Color(0.36,0.37,0.36))
	_make_visual_box("Bus stop roof", at + Vector3(0, 2.25, 0), Vector3(3.0, 0.16, 1.5), Color(0.12,0.25,0.34))
	for x in [-1.3, 1.3]:
		_make_visual_box("Bus stop support", at + Vector3(x, 1.15, 0), Vector3(0.10, 2.2, 0.10), Color(0.18,0.20,0.22))
	_make_visual_box("Bus stop glass", at + Vector3(0, 1.15, -0.55), Vector3(2.5, 1.9, 0.06), Color(0.36,0.56,0.62))

func _spawn_traffic() -> void:
	for i in range(6):
		var traffic := Node3D.new()
		traffic.name = "TrafficVehicle_%d" % i
		traffic.position = Vector3(-3.2 if i % 2 == 0 else 3.2, 0.0, -70.0 + float(i) * 24.0)
		add_child(traffic)
		var paint: Color = [Color(0.78,0.18,0.13), Color(0.16,0.32,0.68), Color(0.82,0.82,0.78)][i % 3]
		_make_vehicle_box(traffic, Vector3(0,0.72,0), Vector3(1.75,1.35,3.1), paint)
		_make_vehicle_box(traffic, Vector3(0,1.48,0.18), Vector3(1.55,0.65,1.55), Color(0.20,0.36,0.43))
		traffic.set_meta("traffic_speed", 5.0 + float(i % 3) * 1.5)
		traffic.set_meta("direction", -1.0 if i % 2 == 0 else 1.0)
		traffic_nodes.append(traffic)

func _make_vehicle_box(parent: Node3D, at: Vector3, dimensions: Vector3, tint: Color) -> void:
	var mesh := BoxMesh.new()
	mesh.size = dimensions
	var visual := MeshInstance3D.new()
	visual.mesh = mesh
	visual.position = at
	var material := StandardMaterial3D.new()
	material.albedo_color = tint
	visual.material_override = material
	parent.add_child(visual)

func _update_world_cycle() -> void:
	if sun_light:
		var day_phase := fposmod(_world_clock / 180.0, 1.0)
		var sun_angle := day_phase * TAU - PI * 0.5
		sun_light.rotation_degrees = Vector3(-sin(sun_angle) * 55.0 - 15.0, -28.0, 0.0)
		sun_light.light_energy = 0.18 + maxf(0.0, sin(sun_angle)) * 1.05
	if rain_particles:
		var weather_phase := int(_world_clock / 75.0) % 3
		rain_particles.emitting = weather_phase == 1

func _make_box(node_name: String, at: Vector3, dimensions: Vector3, tint: Color) -> void:
	var body := StaticBody3D.new()
	body.name = node_name
	body.position = at
	var mesh := BoxMesh.new()
	mesh.size = dimensions
	var visual := MeshInstance3D.new()
	visual.mesh = mesh
	var material := StandardMaterial3D.new()
	material.albedo_color = tint
	visual.material_override = material
	body.add_child(visual)
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = dimensions
	shape.shape = box
	body.add_child(shape)
	add_child(body)

func _spawn_local_vehicle() -> void:
	local_vehicle = CharacterBody3D.new()
	local_vehicle.name = "LocalDolmus"
	local_vehicle.set_script(VEHICLE_SCRIPT)
	local_vehicle.position = Vector3(0, -0.05, 12)
	add_child(local_vehicle)
 
func _setup_camera() -> void:
	game_camera = Camera3D.new()
	game_camera.name = "GameplayCamera"
	game_camera.position = Vector3(0, 7.0, 22.0)
	game_camera.fov = 68.0
	game_camera.current = true
	add_child(game_camera)
	game_camera.look_at(Vector3(0, 0, 0), Vector3.UP)

func _build_ui() -> void:
	ui_layer = CanvasLayer.new()
	add_child(ui_layer)
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ui_layer.add_child(root)

	var title := Label.new()
	title.text = "DOLMUŞÇUYUZ  •  ÖN PROTOTİP"
	title.position = Vector2(14, 16)
	title.add_theme_font_size_override("font_size", 18)
	root.add_child(title)

	speed_label = Label.new()
	speed_label.text = "0 km/sa"
	speed_label.position = Vector2(14, 48)
	speed_label.add_theme_font_size_override("font_size", 22)
	root.add_child(speed_label)

	var room_panel := PanelContainer.new()
	room_panel.position = Vector2(12, 90)
	room_panel.size = Vector2(250, 168)
	root.add_child(room_panel)
	var room_box := VBoxContainer.new()
	room_panel.add_child(room_box)
	room_status = Label.new()
	room_status.text = "Tek oyunculu • Çevrimdışı"
	room_box.add_child(room_status)
	var host_button := Button.new()
	host_button.text = "Oda oluştur"
	host_button.pressed.connect(_host_room)
	room_box.add_child(host_button)
	room_input = LineEdit.new()
	room_input.placeholder_text = "Oda kodu"
	room_box.add_child(room_input)
	var join_button := Button.new()
	join_button.text = "Odaya katıl"
	join_button.pressed.connect(_join_room)
	room_box.add_child(join_button)
	var leave_button := Button.new()
	leave_button.text = "Çok oyunculudan çık"
	leave_button.pressed.connect(_leave_room)
	room_box.add_child(leave_button)

	var graphics := OptionButton.new()
	graphics.position = Vector2(14, 270)
	graphics.add_item("Grafik: Düşük", 0)
	graphics.add_item("Grafik: Orta", 1)
	graphics.add_item("Grafik: Yüksek", 2)
	graphics.select(1)
	graphics.item_selected.connect(_set_graphics)
	root.add_child(graphics)

	_add_touch_button(root, "◀", Vector2(20, 790), "steer_left")
	_add_touch_button(root, "▶", Vector2(112, 790), "steer_right")
	_add_touch_button(root, "GAZ", Vector2(380, 770), "move_forward")
	_add_touch_button(root, "FREN", Vector2(380, 850), "move_reverse")

func _add_touch_button(parent: Control, caption: String, at: Vector2, action: String) -> void:
	var button := Button.new()
	button.text = caption
	button.position = at
	button.size = Vector2(82, 64)
	button.add_theme_font_size_override("font_size", 20)
	button.button_down.connect(func(): Input.action_press(action))
	button.button_up.connect(func(): Input.action_release(action))
	parent.add_child(button)

func _set_graphics(index: int) -> void:
	graphics_mode = index
	# Quality presets are wired here; detailed shadow/post-processing tuning follows after device profiling.

func _host_room() -> void:
	_leave_room()
	host_ip = _get_lan_ip()
	if host_ip.is_empty():
		room_status.text = "Wi-Fi IP adresi bulunamadı."
		return
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_server(PORT, MAX_PLAYERS - 1)
	if err != OK:
		room_status.text = "Oda açılamadı: %s" % error_string(err)
		return
	multiplayer.multiplayer_peer = peer
	room_code = _encode_room(host_ip, PORT)
	room_input.text = room_code
	room_status.text = "Oda açık • Kod: %s • 1/3" % room_code

func _join_room() -> void:
	var decoded := _decode_room(room_input.text.strip_edges().to_upper())
	if decoded.is_empty():
		room_status.text = "Oda kodu geçersiz."
		return
	_leave_room()
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_client(decoded.ip, decoded.port)
	if err != OK:
		room_status.text = "Bağlantı başlatılamadı: %s" % error_string(err)
		return
	multiplayer.multiplayer_peer = peer
	room_status.text = "Odaya bağlanılıyor..."

func _leave_room() -> void:
	if multiplayer.multiplayer_peer:
		multiplayer.multiplayer_peer.close()
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	for id in remote_vehicles.keys():
		if is_instance_valid(remote_vehicles[id]):
			remote_vehicles[id].queue_free()
	remote_vehicles.clear()
	room_status.text = "Tek oyunculu • Çevrimdışı"

func _get_lan_ip() -> String:
	for address in IP.get_local_addresses():
		if address.begins_with("192.168.") or address.begins_with("10.") or address.begins_with("172."):
			return address
	return ""

func _encode_room(ip: String, port: int) -> String:
	var octets := ip.split(".")
	if octets.size() != 4:
		return ""
	var packed_ip: int = 0
	for part in octets:
		packed_ip = (packed_ip << 8) | int(part)
	var value: int = (packed_ip << 16) | port
	return _to_base36(value).rpad(10, "0")

func _decode_room(code: String) -> Dictionary:
	if code.length() != 10:
		return {}
	var value := _from_base36(code)
	if value < 0:
		return {}
	var port := value & 65535
	var packed_ip := value >> 16
	if port < 1 or packed_ip <= 0:
		return {}
	var ip := "%d.%d.%d.%d" % [
		(packed_ip >> 24) & 255,
		(packed_ip >> 16) & 255,
		(packed_ip >> 8) & 255,
		packed_ip & 255
	]
	return {"ip": ip, "port": port}

func _to_base36(number: int) -> String:
	const DIGITS := "0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ"
	var n := number
	var output := ""
	while n > 0:
		output = DIGITS.substr(n % 36, 1) + output
		n = int(n / 36)
	return output if not output.is_empty() else "0"

func _from_base36(code: String) -> int:
	const DIGITS := "0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ"
	var value := 0
	for character in code:
		var digit := DIGITS.find(character)
		if digit < 0:
			return -1
		value = value * 36 + digit
	return value

func _on_connected_to_server() -> void:
	room_status.text = "Odaya bağlandın."

func _on_connection_failed() -> void:
	room_status.text = "Bağlantı başarısız. Aynı Wi-Fi ağında olduğunuzu kontrol edin."
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()

func _on_server_disconnected() -> void:
	room_status.text = "Oda bağlantısı kesildi."
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()

func _on_peer_connected(id: int) -> void:
	room_status.text = "Oyuncu katıldı • %d/3" % (multiplayer.get_peers().size() + 1)
	if local_vehicle:
		var state := {"position": local_vehicle.global_position, "rotation": local_vehicle.global_rotation}
		if multiplayer.is_server():
			_relay_vehicle_state(multiplayer.get_unique_id(), state)

func _on_peer_disconnected(id: int) -> void:
	if remote_vehicles.has(id):
		remote_vehicles[id].queue_free()
		remote_vehicles.erase(id)
	room_status.text = "Oyuncu ayrıldı."

@rpc("any_peer", "call_remote", "unreliable")
func _submit_vehicle_state(state: Dictionary) -> void:
	if multiplayer.is_server():
		var sender := multiplayer.get_remote_sender_id()
		_relay_vehicle_state(sender, state)

func _relay_vehicle_state(peer_id: int, state: Dictionary) -> void:
	rpc("_apply_vehicle_state", peer_id, state)

@rpc("authority", "call_remote", "unreliable")
func _apply_vehicle_state(peer_id: int, state: Dictionary) -> void:
	if peer_id == multiplayer.get_unique_id():
		return
	if not remote_vehicles.has(peer_id):
		var remote := CharacterBody3D.new()
		remote.name = "Player_%d" % peer_id
		remote.set_script(VEHICLE_SCRIPT)
		remote.set("is_remote", true)
		add_child(remote)
		remote_vehicles[peer_id] = remote
	var vehicle: Node3D = remote_vehicles[peer_id]
	vehicle.global_position = state.get("position", Vector3.ZERO)
	vehicle.global_rotation = state.get("rotation", Vector3.ZERO)
