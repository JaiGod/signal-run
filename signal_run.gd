extends Node3D

const DECKS := [
	Vector4(0, 0, 0, 11), Vector4(-1, 0.6, -10, 5),
	Vector4(2.5, 1.3, -17, 5), Vector4(0, 1.8, -25, 8),
	Vector4(-4, 2.4, -33, 5), Vector4(0, 2.8, -40, 5),
	Vector4(4, 3.3, -47, 5), Vector4(2, 3.6, -55, 8),
	Vector4(-2, 4.1, -63, 5), Vector4(-5, 4.7, -70, 5),
	Vector4(-1, 5.3, -77, 5), Vector4(2, 5.8, -86, 9)
]
const STEEL := Color("#263e51")
const DECK := Color("#547b88")
const DARK := Color("#142733")
const AMBER := Color("#ffae52")
const CYAN := Color("#5cf6ff")
const GREEN := Color("#8dffac")
const PULSE := Color("#ff564d")

var runner := CharacterBody3D.new()
var pilot := Node3D.new()
var camera := Camera3D.new()
var hud := CanvasLayer.new()
var status := Label.new()
var instruction := Label.new()
var banner := Label.new()
var guide := Label.new()
var restart_button := Button.new()
var towers: Array[Dictionary] = []
var shots: Array[Dictionary] = []
var relays: Array[MeshInstance3D] = []
var limbs: Array[MeshInstance3D] = []
var stride := 0.0
var spawn := Vector3(0, 0.12, 2.8)
var checkpoint := 0
var shields := 3
var falls := 0
var elapsed := 0.0
var invincible := 0.0
var dash_left := 0.0
var dash_ready := true
var coyote := 0.0
var jump_buffer := 0.0
var heading := Vector3.FORWARD
var finished := false
var toast := 0.0
var touch_id := -1
var touch_origin := Vector2.ZERO
var touch_move := Vector2.ZERO
var jump_sound: AudioStreamWAV
var fire_sound: AudioStreamWAV
var relay_sound: AudioStreamWAV
var hit_sound: AudioStreamWAV

func _ready() -> void:
	bind("west", [KEY_A, KEY_LEFT])
	bind("east", [KEY_D, KEY_RIGHT])
	bind("north", [KEY_W, KEY_UP])
	bind("south", [KEY_S, KEY_DOWN])
	bind("jump", [KEY_SPACE], JOY_BUTTON_A)
	bind("dash", [KEY_SHIFT], JOY_BUTTON_X)
	bind("restart", [KEY_R], JOY_BUTTON_START)
	build_world()
	build_runner()
	build_hud()
	jump_sound = tone(255.0, 640.0, 0.16)
	fire_sound = tone(186.0, 64.0, 0.11)
	relay_sound = tone(420.0, 850.0, 0.33)
	hit_sound = tone(145.0, 47.0, 0.30)
	respawn()

func bind(action: StringName, keys: Array, button := -1) -> void:
	InputMap.add_action(action)
	for key in keys:
		var event := InputEventKey.new()
		event.physical_keycode = key
		InputMap.action_add_event(action, event)
	if button >= 0:
		var event := InputEventJoypadButton.new()
		event.button_index = button
		InputMap.action_add_event(action, event)

func material(color: Color, glow: float) -> StandardMaterial3D:
	var surface := StandardMaterial3D.new()
	surface.albedo_color = color
	surface.roughness = 0.82
	if glow > 0.0:
		surface.emission_enabled = true
		surface.emission = color
		surface.emission_energy_multiplier = glow
	return surface

func mesh_at(parent: Node3D, shape: Mesh, at: Vector3, color: Color, glow := 0.0) -> MeshInstance3D:
	var item := MeshInstance3D.new()
	item.mesh = shape
	item.material_override = material(color, glow)
	item.position = at
	parent.add_child(item)
	return item

func box(parent: Node3D, at: Vector3, size: Vector3, color: Color, glow := 0.0) -> MeshInstance3D:
	var shape := BoxMesh.new()
	shape.size = size
	return mesh_at(parent, shape, at, color, glow)

func solid(at: Vector3, size: Vector3, color: Color) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.position = at
	add_child(body)
	box(body, Vector3.ZERO, size, color)
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	collision.shape = shape
	body.add_child(collision)
	return body

func ring(at: Vector3, radius: float, color: Color) -> MeshInstance3D:
	var shape := TorusMesh.new()
	shape.inner_radius = radius - 0.09
	shape.outer_radius = radius + 0.09
	shape.rings = 32
	shape.ring_segments = 12
	return mesh_at(self, shape, at, color, 0.75)

func build_world() -> void:
	var world := WorldEnvironment.new()
	var atmosphere := Environment.new()
	var sky := Sky.new()
	var sky_color := ProceduralSkyMaterial.new()
	sky_color.sky_top_color = Color("#345f8a")
	sky_color.sky_horizon_color = Color("#d2e6df")
	sky_color.ground_horizon_color = Color("#a8c7cb")
	sky_color.ground_bottom_color = Color("#38627b")
	sky.sky_material = sky_color
	atmosphere.sky = sky
	atmosphere.background_mode = Environment.BG_SKY
	atmosphere.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	atmosphere.ambient_light_color = Color("#d5e8ff")
	atmosphere.ambient_light_energy = 0.68
	atmosphere.fog_enabled = true
	atmosphere.fog_light_color = Color("#a6c3c9")
	atmosphere.fog_density = 0.0045
	world.environment = atmosphere
	add_child(world)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-42, -34, 0)
	sun.light_color = Color("#ffe2bf")
	sun.light_energy = 1.25
	sun.shadow_enabled = true
	add_child(sun)
	var water := PlaneMesh.new()
	water.size = Vector2(420, 420)
	var ocean := mesh_at(self, water, Vector3(0, -8, -55), Color("#1d5d77"))
	var shader := Shader.new()
	shader.code = "shader_type spatial;
		void fragment() {
			vec2 p = UV * 420.0;
			float ripples = sin(p.y*2.3 + sin(p.x*.56 + TIME*.5)*2.0 - TIME*1.9);
			ripples += sin(p.y*5.8 + p.x*.36 + TIME*.74)*.32;
			ALBEDO = mix(vec3(.035,.19,.27), vec3(.14,.39,.47), smoothstep(-.7,1.25,ripples));
			ROUGHNESS = .42;
		}"
	var ocean_surface := ShaderMaterial.new()
	ocean_surface.shader = shader
	ocean.material_override = ocean_surface
	var random := RandomNumberGenerator.new()
	random.seed = 732
	for i in range(37):
		var side := -1.0 if i % 2 == 0 else 1.0
		var at := Vector3(side * random.randf_range(22, 74), -7, random.randf_range(-155, 12))
		var cliff := CylinderMesh.new()
		cliff.radial_segments = 5
		cliff.rings = 0
		cliff.height = random.randf_range(5, 30)
		cliff.top_radius = random.randf_range(2, 9)
		cliff.bottom_radius = cliff.top_radius * 1.4
		var rock := mesh_at(self, cliff, at, STEEL.lerp(DECK, random.randf_range(0.05, 0.55)))
		rock.rotation.y = random.randf_range(0, TAU)
	for i in range(DECKS.size()):
		var data: Vector4 = DECKS[i]
		var at := Vector3(data.x, data.y, data.z)
		var width := data.w
		solid(at - Vector3(0, 0.50, 0), Vector3(width, 1, width), STEEL)
		box(self, at - Vector3(0, 0.105, 0), Vector3(width - 0.19, 0.18, width - 0.19), DECK)
		box(self, at - Vector3(0, 1.1, 0), Vector3(width - 0.65, 0.4, width - 0.65), DARK)
		for side in [-1.0, 1.0]:
			box(self, at + Vector3(side * (width * 0.5 - 0.28), -2.7, 0), Vector3(0.32, 3.2, width - 1.2), STEEL)
			for mark in range(4):
				box(self, at + Vector3(side * (width * 0.5 - 0.2), 0.015, (mark - 1.5) * 0.65), Vector3(0.14, 0.025, 0.44), AMBER, 0.22)
		for seam in [-1.0, 1.0]:
			box(self, at + Vector3(0, 0.005, seam * width * 0.26), Vector3(width - 0.7, 0.014, 0.035), STEEL)
		if i in [3, 7]:
			relays.append(ring(at + Vector3.UP * 0.06, 1.45, CYAN))
			sign_at(at + Vector3(0, 1.95, -1.8), "RELAY %02d" % relays.size(), CYAN, 41)
	sign_at(Vector3(-3.5, 2.7, -2.2), "SIGNAL RUN", CYAN, 66)
	sign_at(Vector3(-3.5, 2, -2.2), "OFFSHORE RELAY", Color("#c5e3ed"), 36)
	solid(Vector3(-2.85, 2.4, -25), Vector3(0.6, 1.2, 2.5), DARK)
	solid(Vector3(4.75, 4.3, -56), Vector3(0.6, 1.4, 2.8), DARK)
	make_tower(Vector3(7.5, 1.0, -12), 1.85, 0.9)
	make_tower(Vector3(-9, 2.0, -29), 1.56, 0.35)
	make_tower(Vector3(10, 3.4, -43), 1.37, 0.53)
	make_tower(Vector3(-10, 4.2, -59), 1.24, 0.82)
	make_tower(Vector3(7.5, 5.2, -73), 1.13, 0.50)
	var goal_ring := ring(Vector3(2, 7.6, -87), 1.7, GREEN)
	goal_ring.rotation.x = PI / 2
	for side in [-1.0, 1.0]:
		box(self, Vector3(2 + side * 2.0, 7.1, -87), Vector3(0.26, 2.6, 0.38), STEEL)
		box(self, Vector3(2 + side * 2.0, 8.46, -87), Vector3(0.29, 0.2, 0.4), GREEN, 0.8)
	sign_at(Vector3(2, 9.8, -87), "EXTRACTION", GREEN, 48)

func sign_at(at: Vector3, caption: String, color: Color, font_size: int) -> void:
	var label := Label3D.new()
	label.position = at
	label.text = caption
	label.font_size = font_size
	label.pixel_size = 0.014
	label.modulate = color
	label.outline_size = 9
	add_child(label)

func make_tower(at: Vector3, interval: float, phase: float) -> void:
	solid(at - Vector3.UP * 4.0, Vector3(2.3, 8, 2.3), STEEL)
	solid(at - Vector3.UP * 0.3, Vector3(3.0, 0.6, 3.0), DARK)
	for y in range(4):
		box(self, at - Vector3.UP * (0.9 + y * 1.15), Vector3(2.52, 0.12, 2.52), AMBER, 0.22)
	var head := Node3D.new()
	head.position = at + Vector3.UP * 0.95
	add_child(head)
	box(head, Vector3.ZERO, Vector3(1.48, 1.26, 1.58), STEEL)
	box(head, Vector3(0, 0.13, -0.69), Vector3(1.18, 0.24, 0.12), PULSE, 0.35)
	box(head, Vector3(0, -0.12, -0.97), Vector3(0.40, 0.38, 0.81), DARK)
	var lamp := box(head, Vector3(0, -0.12, -1.40), Vector3(0.29, 0.28, 0.09), PULSE, 0.35)
	towers.append({"head": head, "lamp": lamp.material_override, "wait": phase, "interval": interval, "phase": phase})

func build_runner() -> void:
	runner.collision_layer = 2
	runner.collision_mask = 1
	add_child(runner)
	var collision := CollisionShape3D.new()
	var shape := CapsuleShape3D.new()
	shape.radius = 0.34
	shape.height = 1.44
	collision.shape = shape
	collision.position.y = 0.72
	runner.add_child(collision)
	runner.add_child(pilot)
	box(pilot, Vector3(0, 0.77, 0), Vector3(0.6, 0.61, 0.42), Color("#e3eee9"))
	box(pilot, Vector3(0, 0.78, 0.25), Vector3(0.42, 0.45, 0.18), DARK)
	box(pilot, Vector3(0, 0.79, 0.354), Vector3(0.27, 0.14, 0.05), CYAN, 0.9)
	box(pilot, Vector3(0, 1.22, -0.015), Vector3(0.48, 0.36, 0.44), AMBER)
	box(pilot, Vector3(0, 1.23, -0.243), Vector3(0.36, 0.12, 0.05), DARK)
	for side in [-1.0, 1.0]:
		limbs.append(box(pilot, Vector3(side * 0.18, 0.24, 0.013), Vector3(0.21, 0.43, 0.27), DARK))
		limbs.append(box(pilot, Vector3(side * 0.39, 0.73, 0.013), Vector3(0.15, 0.43, 0.23), AMBER))
	camera.fov = 56
	camera.current = true
	add_child(camera)

func build_hud() -> void:
	add_child(hud)
	var display := Control.new()
	hud.add_child(display)
	display.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	display.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var panel := PanelContainer.new()
	display.add_child(panel)
	panel.position = Vector2(24, 23)
	var panel_style := StyleBoxFlat.new()
	panel_style.bg_color = Color("#102632ee")
	panel_style.set_border_width_all(1)
	panel_style.border_color = Color("#497386")
	panel_style.set_corner_radius_all(10)
	panel_style.content_margin_left = 19
	panel_style.content_margin_right = 19
	panel_style.content_margin_top = 12
	panel_style.content_margin_bottom = 12
	panel.add_theme_stylebox_override("panel", panel_style)
	var stack := VBoxContainer.new()
	panel.add_child(stack)
	var title := Label.new()
	title.text = "S I G N A L   R U N"
	title.modulate = CYAN
	title.add_theme_font_size_override("font_size", 15)
	stack.add_child(title)
	status.add_theme_font_size_override("font_size", 21)
	stack.add_child(status)
	instruction.text = "Reach the extraction ring"
	instruction.modulate = Color("#bcd8e3")
	stack.add_child(instruction)
	display.add_child(restart_button)
	restart_button.text = "Restart"
	restart_button.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	restart_button.offset_left = -124
	restart_button.offset_right = -24
	restart_button.offset_top = 25
	restart_button.offset_bottom = 65
	restart_button.focus_mode = Control.FOCUS_NONE
	restart_button.pressed.connect(reset_run)
	display.add_child(banner)
	banner.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	banner.offset_left = -310
	banner.offset_right = 310
	banner.offset_top = 132
	banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	banner.add_theme_font_size_override("font_size", 34)
	banner.add_theme_color_override("font_shadow_color", DARK)
	banner.add_theme_constant_override("shadow_offset_y", 3)
	banner.hide()
	display.add_child(guide)
	guide.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	guide.offset_left = -390
	guide.offset_right = 390
	guide.offset_top = -55
	guide.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	guide.text = "WASD / ARROWS  Move     SPACE  Jump     SHIFT  Dash     R  Restart"
	guide.add_theme_color_override("font_shadow_color", DARK)
	guide.add_theme_constant_override("shadow_offset_y", 2)
	if DisplayServer.is_touchscreen_available():
		guide.text = "Drag on the left to move"
		touch_button(display, "JUMP", "jump", Vector2(-127, -137))
		touch_button(display, "DASH", "dash", Vector2(-252, -108))

func touch_button(parent: Control, caption: String, action: StringName, offset: Vector2) -> void:
	var button := TouchScreenButton.new()
	var tile := Image.create(106, 76, false, Image.FORMAT_RGBA8)
	tile.fill(Color("#143749db"))
	button.texture_normal = ImageTexture.create_from_image(tile)
	var shape := RectangleShape2D.new()
	shape.size = Vector2(106, 76)
	button.shape = shape
	button.action = action
	parent.add_child(button)
	button.position = parent.size + offset
	parent.resized.connect(func() -> void: button.position = parent.size + offset)
	var label := Label.new()
	label.text = caption
	label.size = Vector2(106, 76)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	button.add_child(label)

func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if event.pressed and touch_id < 0 and event.position.x < get_viewport().get_visible_rect().size.x * 0.5:
			touch_id = event.index
			touch_origin = event.position
		elif not event.pressed and event.index == touch_id:
			touch_id = -1
			touch_move = Vector2.ZERO
	elif event is InputEventScreenDrag and event.index == touch_id:
		touch_move = ((event.position - touch_origin) / 66.0).limit_length()

func _physics_process(delta: float) -> void:
	if Input.is_action_just_pressed("restart"):
		reset_run()
	if finished:
		return
	elapsed += delta
	invincible = maxf(invincible - delta, 0)
	pilot.visible = invincible <= 0.0 or int(invincible * 14.0) % 2 == 0
	guide.visible = elapsed < 13.0 or touch_id >= 0
	if toast > 0.0:
		toast -= delta
		if toast <= 0.0:
			banner.hide()
	var move := Input.get_vector("west", "east", "north", "south") + touch_move
	var controllers := Input.get_connected_joypads()
	if not controllers.is_empty():
		var device := controllers[0]
		var stick := Vector2(Input.get_joy_axis(device, JOY_AXIS_LEFT_X), Input.get_joy_axis(device, JOY_AXIS_LEFT_Y))
		if stick.length() > 0.20:
			move += stick
	move = move.limit_length()
	var desired := Vector3(move.x, 0, move.y)
	if desired.length() > 0.1 and dash_left <= 0:
		heading = desired.normalized()
	pilot.rotation.y = lerp_angle(pilot.rotation.y, atan2(-heading.x, -heading.z), 1.0 - exp(-17.0 * delta))
	if runner.is_on_floor():
		coyote = 0.105
		if dash_left <= 0:
			dash_ready = true
	else:
		coyote = maxf(coyote - delta, 0)
	jump_buffer = 0.13 if Input.is_action_just_pressed("jump") else maxf(jump_buffer - delta, 0)
	if jump_buffer > 0.0 and coyote > 0.0:
		runner.velocity.y = 10.0
		coyote = 0.0
		jump_buffer = 0.0
		play(jump_sound, -14.0)
	else:
		runner.velocity.y -= 23.0 * delta
	if dash_ready and Input.is_action_just_pressed("dash"):
		dash_ready = false
		dash_left = 0.19
		runner.velocity.y = maxf(1.1, runner.velocity.y * 0.42)
		play(jump_sound, -19.0, 0.6)
	dash_left = maxf(dash_left - delta, 0.0)
	if dash_left > 0:
		runner.velocity.x = heading.x * 18.0
		runner.velocity.z = heading.z * 18.0
	else:
		var speed := 8.7
		var acceleration := 43.0 if runner.is_on_floor() else 28.0
		runner.velocity.x = move_toward(runner.velocity.x, desired.x * speed, acceleration * delta)
		runner.velocity.z = move_toward(runner.velocity.z, desired.z * speed, acceleration * delta)
	runner.move_and_slide()
	var pace := Vector2(runner.velocity.x, runner.velocity.z).length()
	stride += delta * pace * 1.85
	var swing := sin(stride) * minf(pace / 8.7, 1.0) if runner.is_on_floor() else 0.34
	for i in range(limbs.size()):
		var sign_of_swing := 1.0 if i in [0, 3] else -1.0
		limbs[i].rotation.x = lerpf(limbs[i].rotation.x, swing * sign_of_swing * 0.85, 0.29)
	if runner.position.y < -7.0:
		falls += 1
		respawn()
		announce("BACK TO THE RELAY" if checkpoint else "TRY THE JUMP AGAIN", 1.2)
	update_towers(delta)
	update_shots(delta)
	check_progress()
	update_camera(delta)
	update_hud()

func update_towers(delta: float) -> void:
	var target := runner.position + Vector3.UP * 0.76
	for tower in towers:
		var head: Node3D = tower.head
		var lamp: StandardMaterial3D = tower.lamp
		if head.position.distance_to(target) > 25.0 or runner.position.y < -3.0:
			tower.wait = minf(tower.interval, maxf(tower.wait, 0.42))
			lamp.emission_energy_multiplier = 0.35
			continue
		head.look_at(target)
		tower.wait -= delta
		var charge := clampf(1.0 - tower.wait / 0.40, 0.0, 1.0)
		lamp.emission_energy_multiplier = 0.35 + charge * 2.7
		if tower.wait <= 0.0:
			tower.wait = tower.interval
			var muzzle := head.position - head.basis.z * 1.54
			var aim := target + Vector3(runner.velocity.x, 0, runner.velocity.z) * 0.14
			var direction := muzzle.direction_to(aim)
			var bolt := box(self, muzzle, Vector3(0.28, 0.28, 0.94), PULSE, 1.8)
			bolt.look_at(muzzle + direction)
			shots.append({"node": bolt, "direction": direction, "life": 2.4})
			play(fire_sound, -22.0)

func update_shots(delta: float) -> void:
	for i in range(shots.size() - 1, -1, -1):
		var shot: Dictionary = shots[i]
		var bolt: MeshInstance3D = shot.node
		var start: Vector3 = bolt.position
		var endpoint: Vector3 = start + shot.direction * 19.0 * delta
		var query := PhysicsRayQueryParameters3D.create(start, endpoint, 3)
		var hit := get_world_3d().direct_space_state.intersect_ray(query)
		if not hit.is_empty() and hit.collider == runner and invincible <= 0.0 and dash_left <= 0.0:
			shields -= 1
			invincible = 1.2
			play(hit_sound, -11.0)
			if shields == 0:
				falls += 1
				respawn()
				announce("SHIELDS DOWN", 1.25)
				return
			announce("SHIELD HIT", 0.75)
		shot.life -= delta
		if not hit.is_empty() or shot.life <= 0:
			bolt.queue_free()
			shots.remove_at(i)
		else:
			bolt.position = endpoint

func check_progress() -> void:
	if not runner.is_on_floor():
		return
	for i in range(checkpoint, relays.size()):
		var at := relays[i].position
		if runner.position.distance_to(at) < 1.6:
			checkpoint = i + 1
			spawn = at + Vector3.UP * 0.12
			shields = 3
			relays[i].material_override = material(GREEN, 0.8)
			play(relay_sound, -11.0)
			announce("RELAY %02d ONLINE" % checkpoint, 1.55)
	if runner.position.distance_to(Vector3(2, 5.8, -87)) < 1.65:
		finished = true
		clear_shots()
		play(relay_sound, -9.0, 1.3)
		announce("EXTRACTION COMPLETE\n%05.1f s  /  %d respawns" % [elapsed, falls], 99.0)
		instruction.text = "Run complete"
		pilot.show()

func announce(message: String, duration: float) -> void:
	banner.text = message
	banner.show()
	toast = duration

func clear_shots() -> void:
	for shot in shots:
		shot.node.queue_free()
	shots.clear()

func respawn() -> void:
	clear_shots()
	runner.position = spawn
	runner.velocity = Vector3.ZERO
	heading = Vector3.FORWARD
	pilot.rotation.y = 0.0
	shields = 3
	invincible = 1.25
	dash_ready = true
	dash_left = 0.0
	jump_buffer = 0.0
	coyote = 0.0
	for tower in towers:
		tower.wait = tower.phase
	update_camera(1.0)

func reset_run() -> void:
	finished = false
	elapsed = 0.0
	falls = 0
	checkpoint = 0
	spawn = Vector3(0, 0.12, 2.8)
	instruction.text = "Reach the extraction ring"
	banner.hide()
	toast = 0.0
	for relay in relays:
		relay.material_override = material(CYAN, 0.75)
	respawn()

func update_camera(delta: float) -> void:
	var focus := runner.position
	camera.position = camera.position.lerp(focus + Vector3(0, 6.9, 10.1), 1.0 - exp(-8.0 * delta))
	camera.look_at(camera.position + Vector3(0, -0.38, -1.0))

func update_hud() -> void:
	status.text = "%s%s    %d/2 relays    %05.1f s" % ["●".repeat(shields), "○".repeat(3 - shields), checkpoint, elapsed]
	if not finished:
		instruction.text = "Dash ready  ·  Reach extraction" if dash_ready else "Land to recharge dash"

func tone(low: float, high: float, duration: float) -> AudioStreamWAV:
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = 22050
	var bytes := PackedByteArray()
	var count := int(duration * stream.mix_rate)
	bytes.resize(count * 2)
	var phase := 0.0
	for i in range(count):
		var t := float(i) / count
		phase += TAU * lerpf(low, high, t) / stream.mix_rate
		var envelope := minf(t * 30, 1.0) * pow(1.0 - t, 2)
		bytes.encode_s16(i * 2, int((sin(phase) + 0.19 * sin(phase * 2)) * envelope * 16000))
	stream.data = bytes
	return stream

func play(sound: AudioStreamWAV, volume: float, pitch := 1.0) -> void:
	var audio := AudioStreamPlayer.new()
	audio.stream = sound
	audio.volume_db = volume
	audio.pitch_scale = pitch
	add_child(audio)
	audio.finished.connect(audio.queue_free)
	audio.play()
