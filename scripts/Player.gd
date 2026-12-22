extends CharacterBody2D
## Dead Drive - Player (Toilet Tank)
## Fuel replaces stamina. Hull has 4 damage states (pristine/scratched/damaged/critical).
## Ramming costs hull HP. Shooting from the tank.
## 3D Toilet_Tank.glb rendered top-down via ToiletViewport3D.

# -- Hull ----------------------------------------------------------------------
var max_hull: float = 100.0
var hull: float = 100.0
var damage_state: int = 0  # 0=pristine 1=scratched 2=damaged 3=critical

# -- Fuel ----------------------------------------------------------------------
var max_fuel: float = 100.0
var fuel: float = 100.0
var fuel_drain_idle: float = 1.5
var fuel_drain_boost: float = 5.0
var fuel_drain_ram: float = 8.0

# -- Movement ------------------------------------------------------------------
var base_speed: float = 170.0
var boost_speed: float = 290.0
var ram_speed: float = 420.0
var is_boosting: bool = false
var is_ramming: bool = false
var ram_timer: float = 0.0
var ram_duration: float = 0.22
var ram_cooldown: float = 1.0
var ram_cooldown_timer: float = 0.0
var can_ram: bool = true

# -- Combat --------------------------------------------------------------------
var ammo: int = 12
var max_ammo: int = 12
var reserve_ammo: int = 48
var can_shoot: bool = true
var shoot_cooldown: float = 0.45
var shoot_timer: float = 0.0
var bullet_damage: float = 25.0
var ram_damage: float = 40.0
var is_reloading: bool = false
var reload_time: float = 2.0
var reload_timer: float = 0.0

# -- Noise ---------------------------------------------------------------------
var engine_noise: float = 0.3  # 0-1, drives enemy detection radius

# -- Timers --------------------------------------------------------------------
var hurt_flash_alpha: float = 0.0

# -- Touch ---------------------------------------------------------------------
var touch_aim_position: Vector2 = Vector2.ZERO
var _move_input: Vector2 = Vector2.ZERO
var _boost_held: bool = false

# -- Signals -------------------------------------------------------------------
signal hull_changed(current, maximum)
signal fuel_changed(current, maximum)
signal ammo_changed(current, reserve)
signal reload_state_changed(reloading)
signal damage_state_changed(state)
signal player_died
signal camera_shake(intensity)
signal noise_changed(level)

# -- Node refs -----------------------------------------------------------------
@onready var sprite: Sprite2D = $Sprite2D
@onready var melee_area: Area2D = $MeleeArea
@onready var hurt_flash: ColorRect = $HurtFlash
@onready var sfx_shoot: AudioStreamPlayer2D = $SFXShoot
@onready var sfx_engine: AudioStreamPlayer2D = $SFXFootstep

var bullet_scene: PackedScene
var _toilet_vp = null  # ToiletViewport3D instance (untyped to allow script methods)
var _headlight: PointLight2D = null
var _headlight_on: bool = true
var _sfx_reload: AudioStreamPlayer2D = null
var _sfx_empty: AudioStreamPlayer2D = null
var _sfx_hurt: AudioStreamPlayer2D = null
var _sfx_ram_whoosh: AudioStreamPlayer2D = null
var _sfx_ram_hit: AudioStreamPlayer2D = null
var _sfx_light_click: AudioStreamPlayer2D = null

func _ready() -> void:
	bullet_scene = load("res://scenes/Bullet.tscn")
	add_to_group("player")
	hurt_flash.modulate.a = 0.0
	touch_aim_position = global_position + Vector2(50, 0)
	_setup_audio()
	_setup_toilet_viewport()
	_setup_headlights()
	_emit_all_stats()

func _make_sfx(path: String, vol_db: float = 0.0) -> AudioStreamPlayer2D:
	var p := AudioStreamPlayer2D.new()
	var s := load(path) as AudioStream
	if s: p.stream = s
	p.volume_db = vol_db
	add_child(p)
	return p

func _setup_audio() -> void:
	_sfx_reload      = _make_sfx("res://assets/audio/sfx_reload.wav", 1.0)
	_sfx_empty       = _make_sfx("res://assets/audio/sfx_empty_click.wav", 0.0)
	_sfx_hurt        = _make_sfx("res://assets/audio/sfx_player_hurt.ogg", 2.0)
	_sfx_ram_whoosh  = _make_sfx("res://assets/audio/sfx_whoosh_ram.ogg", 1.0)
	_sfx_ram_hit     = _make_sfx("res://assets/audio/sfx_ram_impact.ogg", 3.0)
	_sfx_light_click = _make_sfx("res://assets/audio/sfx_headlight_click.ogg", -2.0)

	if sfx_engine:
		var eng_stream := load("res://assets/audio/sfx_engine_loop.wav") as AudioStream
		if eng_stream:
			if eng_stream is AudioStreamWAV:
				(eng_stream as AudioStreamWAV).loop_mode = AudioStreamWAV.LOOP_FORWARD
				(eng_stream as AudioStreamWAV).loop_end = int((eng_stream as AudioStreamWAV).mix_rate * eng_stream.get_length())
			sfx_engine.stream = eng_stream
			sfx_engine.volume_db = -14.0
			sfx_engine.play()

func _setup_toilet_viewport() -> void:
	var vp_script := load("res://scripts/ToiletViewport3D.gd") as GDScript
	if not vp_script:
		push_warning("Player: ToiletViewport3D.gd not found")
		return
	_toilet_vp = SubViewport.new()
	_toilet_vp.set_script(vp_script)
	add_child(_toilet_vp)
	_toilet_vp.setup()
	sprite.texture = _toilet_vp.get_texture()
	sprite.scale = Vector2(0.55, 0.55)
	sprite.offset = Vector2.ZERO

func _setup_headlights() -> void:
	_headlight = PointLight2D.new()
	_headlight.name = "Headlight"
	var fl_tex: ImageTexture = TextureGen.make_flashlight_texture(512, 256)
	_headlight.texture = fl_tex
	_headlight.offset = Vector2(256, 0)
	_headlight.energy = 1.3
	_headlight.color = Color(0.95, 0.92, 0.75, 1.0)
	_headlight.shadow_enabled = true
	_headlight.shadow_color = Color(0.0, 0.0, 0.0, 0.95)
	_headlight.shadow_filter = PointLight2D.SHADOW_FILTER_PCF5
	_headlight.shadow_filter_smooth = 2.0
	add_child(_headlight)

	var glow := PointLight2D.new()
	glow.name = "EngineGlow"
	if GameManager.light_tex:
		glow.texture = GameManager.light_tex
	glow.energy = 0.25
	glow.scale = Vector2(1.8, 1.8)
	glow.color = Color(0.6, 0.85, 1.0, 1.0)
	glow.shadow_enabled = false
	add_child(glow)

	var tw := create_tween().set_loops()
	tw.tween_property(glow, "energy", 0.32, 0.9).set_trans(Tween.TRANS_SINE)
	tw.tween_property(glow, "energy", 0.18, 1.1).set_trans(Tween.TRANS_SINE)

func _physics_process(delta: float) -> void:
	_handle_fuel(delta)
	_handle_movement(delta)
	_handle_facing()
	_handle_timers(delta)
	_update_noise()
	_update_headlight_flicker(delta)
	hurt_flash_alpha = max(0.0, hurt_flash_alpha - delta * 3.0)
	hurt_flash.modulate.a = hurt_flash_alpha

func _handle_fuel(delta: float) -> void:
	if fuel <= 0.0: return
	var drain := fuel_drain_idle
	if is_boosting: drain += fuel_drain_boost
	fuel = max(0.0, fuel - drain * delta)
	fuel_changed.emit(fuel, max_fuel)

func _handle_movement(delta: float) -> void:
	if fuel <= 0.0:
		velocity = velocity.lerp(Vector2.ZERO, 0.1)
		move_and_slide()
		return

	if is_ramming:
		ram_timer -= delta
		if ram_timer <= 0.0: is_ramming = false
		velocity = Vector2(ram_speed, 0).rotated(rotation)
		move_and_slide()
		_check_ram_collision()
		return

	var kb := Vector2(
		Input.get_axis("move_left", "move_right"),
		Input.get_axis("move_up", "move_down")
	)
	var dir: Vector2 = kb + _move_input
	if dir.length() > 1.0: dir = dir.normalized()
	is_boosting = (_boost_held or Input.is_action_pressed("sprint")) and dir.length() > 0.1
	var spd := boost_speed if is_boosting else base_speed
	spd *= (1.0 - damage_state * 0.18)
	velocity = dir * spd
	move_and_slide()

func _handle_facing() -> void:
	var aim: Vector2 = touch_aim_position if DisplayServer.is_touchscreen_available() else get_global_mouse_position()
	rotation = (aim - global_position).angle()
	if _toilet_vp:
		_toilet_vp.set_facing_angle(rotation)

func _handle_timers(delta: float) -> void:
	if shoot_timer > 0.0:
		shoot_timer -= delta
		if shoot_timer <= 0.0: can_shoot = true
	if ram_cooldown_timer > 0.0:
		ram_cooldown_timer -= delta
		if ram_cooldown_timer <= 0.0: can_ram = true
	if is_reloading:
		reload_timer -= delta
		if reload_timer <= 0.0: _finish_reload()

func _update_noise() -> void:
	var target_noise: float
	if fuel <= 0.0: target_noise = 0.0
	elif is_ramming: target_noise = 1.0
	elif is_boosting: target_noise = 0.85
	elif velocity.length() > 20.0: target_noise = 0.5
	else: target_noise = 0.2
	engine_noise = lerp(engine_noise, target_noise, 0.15)
	noise_changed.emit(engine_noise)
	if sfx_engine and sfx_engine.stream:
		if fuel <= 0.0:
			if sfx_engine.playing: sfx_engine.stop()
		else:
			if not sfx_engine.playing: sfx_engine.play()
			sfx_engine.pitch_scale = lerp(0.85, 1.45, engine_noise)
			sfx_engine.volume_db = lerp(-18.0, -9.0, engine_noise)

func _update_headlight_flicker(delta: float) -> void:
	if not _headlight: return
	if damage_state >= 3:
		_headlight.energy = lerp(_headlight.energy, randf_range(0.2, 1.4), delta * 12.0)
	elif damage_state >= 2:
		if randf() < 0.01: _headlight.energy = randf_range(0.8, 1.3)
	else:
		_headlight.energy = lerp(_headlight.energy, 1.3, delta * 4.0)

func _check_ram_collision() -> void:
	for i in get_slide_collision_count():
		var col := get_slide_collision(i)
		var collider := col.get_collider()
		if collider and collider.has_method("take_damage"):
			if _sfx_ram_hit and _sfx_ram_hit.stream:
				_sfx_ram_hit.pitch_scale = randf_range(0.85, 1.08)
				_sfx_ram_hit.play()
			collider.take_damage(ram_damage)
			_take_hull_damage(8.0)
			camera_shake.emit(10.0)

func _input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_LEFT: shoot()
		elif event.button_index == MOUSE_BUTTON_RIGHT: do_ram()
	if event is InputEventKey and event.pressed:
		match event.keycode:
			KEY_R: start_reload()
			KEY_H: toggle_headlights()

func set_move_input(dir: Vector2) -> void: _move_input = dir
func set_sprint_input(val: bool) -> void: _boost_held = val
func set_aim_position(pos: Vector2) -> void: touch_aim_position = pos

func shoot() -> void:
	if not can_shoot or is_reloading or fuel <= 0.0: return
	if ammo <= 0:
		if _sfx_empty and _sfx_empty.stream: _sfx_empty.play()
		if reserve_ammo > 0: start_reload()
		return
	ammo -= 1
	ammo_changed.emit(ammo, reserve_ammo)
	can_shoot = false
	shoot_timer = shoot_cooldown
	if sfx_shoot:
		sfx_shoot.pitch_scale = randf_range(0.9, 1.1)
		sfx_shoot.play()
	var bullet: Node = bullet_scene.instantiate()
	get_parent().add_child(bullet)
	bullet.global_position = global_position + Vector2(34, 0).rotated(rotation)
	bullet.rotation = rotation
	bullet.damage = bullet_damage
	var mf := ColorRect.new()
	mf.size = Vector2(12, 12)
	mf.position = Vector2(28, -6)
	mf.color = Color(1.0, 0.9, 0.3, 0.9)
	add_child(mf)
	await get_tree().create_timer(0.06).timeout
	if is_instance_valid(mf): mf.queue_free()

func do_ram() -> void:
	if not can_ram or fuel <= 0.0 or is_ramming: return
	is_ramming = true
	can_ram = false
	ram_timer = ram_duration
	ram_cooldown_timer = ram_cooldown
	fuel = max(0.0, fuel - fuel_drain_ram)
	if _sfx_ram_whoosh and _sfx_ram_whoosh.stream:
		_sfx_ram_whoosh.pitch_scale = randf_range(0.9, 1.1)
		_sfx_ram_whoosh.play()
	camera_shake.emit(5.0)

func start_reload() -> void:
	if is_reloading or ammo == max_ammo or reserve_ammo <= 0: return
	is_reloading = true
	reload_timer = reload_time
	if _sfx_reload and _sfx_reload.stream: _sfx_reload.play()
	reload_state_changed.emit(true)

func _finish_reload() -> void:
	var needed: int = max_ammo - ammo
	var loaded: int = mini(needed, reserve_ammo)
	ammo += loaded
	reserve_ammo -= loaded
	is_reloading = false
	reload_state_changed.emit(false)
	ammo_changed.emit(ammo, reserve_ammo)

func toggle_headlights() -> void:
	_headlight_on = not _headlight_on
	if _headlight: _headlight.enabled = _headlight_on
	if _sfx_light_click and _sfx_light_click.stream: _sfx_light_click.play()

func take_damage(amount: float) -> void:
	_take_hull_damage(amount)

func _take_hull_damage(amount: float) -> void:
	hull = max(0.0, hull - amount)
	hull_changed.emit(hull, max_hull)
	hurt_flash_alpha = 0.5
	if _sfx_hurt and _sfx_hurt.stream:
		_sfx_hurt.pitch_scale = randf_range(0.9, 1.12)
		_sfx_hurt.play()
	camera_shake.emit(7.0)
	_update_damage_state()
	if hull <= 0.0: die()

func _update_damage_state() -> void:
	var pct := hull / max_hull
	var new_state: int = 0
	if pct <= 0.25: new_state = 3
	elif pct <= 0.5: new_state = 2
	elif pct <= 0.75: new_state = 1
	if new_state != damage_state:
		damage_state = new_state
		damage_state_changed.emit(damage_state)
		if _toilet_vp: _toilet_vp.set_damage_state(damage_state)

func heal(amount: float) -> void:
	hull = min(max_hull, hull + amount)
	hull_changed.emit(hull, max_hull)
	_update_damage_state()

func give_ammo(amount: int) -> void:
	reserve_ammo = min(reserve_ammo + amount, 120)
	ammo_changed.emit(ammo, reserve_ammo)

func give_fuel(amount: float) -> void:
	fuel = min(max_fuel, fuel + amount)
	fuel_changed.emit(fuel, max_fuel)

func die() -> void:
	player_died.emit()
	set_physics_process(false)
	set_process_input(false)
	modulate = Color(0.5, 0.0, 0.0, 0.6)
	if _toilet_vp: _toilet_vp.set_damage_state(3)

func _emit_all_stats() -> void:
	hull_changed.emit(hull, max_hull)
	fuel_changed.emit(fuel, max_fuel)
	ammo_changed.emit(ammo, reserve_ammo)
