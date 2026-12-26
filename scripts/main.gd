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

func _ready() -> void:
	_build_world()
	_build_ui()
	_spawn_local_vehicle()
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected_to_server)
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_disconnected)

func _process(delta: float) -> void:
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
	var world_env := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.72, 0.76, 0.82)
	env.ambient_light_energy = 0.8
	world_env.environment = env
	add_child(world_env)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-52, -28, 0)
	sun.light_energy = 1.1
	add_child(sun)

	_make_box("Ground", Vector3(0, -0.35, 0), Vector3(90, 0.5, 90), Color(0.24, 0.42, 0.25))
	_make_box("Main road", Vector3(0, -0.08, 0), Vector3(12, 0.12, 90), Color(0.16, 0.17, 0.19))
	for z in range(-40, 45, 8):
		_make_box("Road marking", Vector3(0, 0.0, z), Vector3(0.22, 0.025, 3.2), Color(0.92, 0.88, 0.66))
	for side in [-1, 1]:
		_make_box("Sidewalk", Vector3(side * 7.2, -0.02, 0), Vector3(2.2, 0.22, 90), Color(0.48, 0.48, 0.46))
		for i in range(8):
			var z := -34.0 + float(i) * 10.0
			var h := 5.0 + float((i * 7) % 5)
			var w := 5.0 + float((i * 3) % 4)
			_make_box("City building", Vector3(side * (13.0 + w * 0.5), h * 0.5 - 0.1, z), Vector3(w, h, 6.0), Color(0.53 + 0.03 * float(i % 3), 0.52, 0.48))
	_make_box("Distant block", Vector3(0, 2, -48), Vector3(70, 5, 2), Color(0.45, 0.49, 0.52))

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
	local_vehicle.position = Vector3(0, 0.7, 12)
	add_child(local_vehicle)
	_add_camera(local_vehicle)

func _add_camera(target: Node3D) -> void:
	var pivot := Node3D.new()
	pivot.position = Vector3(0, 2.2, 0)
	target.add_child(pivot)
	var camera := Camera3D.new()
	camera.position = Vector3(0, 4.0, 9.5)
	camera.rotation_degrees = Vector3(-16, 180, 0)
	camera.current = true
	camera.fov = 68
	pivot.add_child(camera)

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
