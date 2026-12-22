extends CharacterBody2D
## StalkerCar - hostile vehicle enemy.
## Patrols roads, detects noise from player engine, rams the player.
## Uses a procedural colored rectangle as its "car" sprite (no GLB needed).

enum State { PATROL, ALERT, CHASE, RAM, DEAD }

var state: int = State.PATROL
var max_hull: float = 80.0
var hull: float = 80.0
var patrol_speed: float = 100.0
var chase_speed: float = 220.0
var ram_speed: float = 380.0
var ram_damage: float = 30.0
var ram_cooldown: float = 2.0
var ram_cooldown_timer: float = 0.0
var can_ram: bool = true
var detect_noise_range: float = 300.0   # picks up player engine noise
var detect_sight_range: float = 180.0
var ram_range: float = 220.0
var noise_level: float = 0.0            # current player noise (set by Main)

var target: Node = null
var patrol_points: Array = []
var patrol_index: int = 0
var patrol_wait: float = 1.5
var patrol_timer: float = 0.0
var alert_timer: float = 0.0

var night_aggro_multiplier: float = 1.0

signal enemy_died(pos)

@onready var sprite: Sprite2D = $Sprite2D
@onready var detection_area: Area2D = $DetectionArea
@onready var health_bar: ProgressBar = $HealthBar
@onready var sfx_death: AudioStreamPlayer2D = $SFXDeath

var _sfx_hit: AudioStreamPlayer2D = null
var _sfx_ram: AudioStreamPlayer2D = null

func _ready() -> void:
	add_to_group("enemy")
	add_to_group("enemy_car")
	health_bar.max_value = max_hull
	health_bar.value = max_hull
	health_bar.visible = false
	_setup_audio()
	_build_car_sprite()
	_setup_headlights()
	_generate_patrol_points()
	detection_area.body_entered.connect(_on_body_entered)

func _setup_audio() -> void:
	_sfx_hit = AudioStreamPlayer2D.new()
	var hit_stream := load("res://assets/audio/sfx_enemy_hit.ogg") as AudioStream
	if hit_stream: _sfx_hit.stream = hit_stream
	_sfx_hit.volume_db = -1.0
	add_child(_sfx_hit)

	_sfx_ram = AudioStreamPlayer2D.new()
	var ram_stream := load("res://assets/audio/sfx_ram_impact.ogg") as AudioStream
	if ram_stream: _sfx_ram.stream = ram_stream
	_sfx_ram.volume_db = 2.0
	add_child(_sfx_ram)

	var boom_stream := load("res://assets/audio/sfx_car_explode.ogg") as AudioStream
	if sfx_death and boom_stream:
		sfx_death.stream = boom_stream

func _build_car_sprite() -> void:
	var tex := load("res://assets/textures/enemy/stalker_car.png") as Texture2D
	if tex:
		sprite.texture = tex
		sprite.scale = Vector2(0.32, 0.32)
	else:
		var img := Image.create(40, 24, false, Image.FORMAT_RGBA8)
		img.fill(Color(0.6, 0.08, 0.08, 1.0))
		sprite.texture = ImageTexture.create_from_image(img)
		sprite.scale = Vector2(1.5, 1.5)

func _setup_headlights() -> void:
	var beam := PointLight2D.new()
	beam.name = "StalkerHeadlight"
	beam.texture = TextureGen.make_flashlight_texture(320, 160)
	beam.offset = Vector2(160, 0)
	beam.position = Vector2(30, 0)
	beam.energy = 0.95
	beam.color = Color(1.0, 0.28, 0.16, 1.0)
	beam.shadow_enabled = false
	add_child(beam)

func _generate_patrol_points() -> void:
	for i in range(4):
		var angle := (PI * 2.0 / 4.0) * float(i)
		patrol_points.append(global_position + Vector2(cos(angle), sin(angle)) * 120.0)

func _physics_process(delta: float) -> void:
	_handle_timers(delta)
	match state:
		State.PATROL: _patrol(delta)
		State.ALERT:  _alert(delta)
		State.CHASE:  _chase()
		State.RAM:    _ram(delta)

func _handle_timers(delta: float) -> void:
	if ram_cooldown_timer > 0.0:
		ram_cooldown_timer -= delta
		if ram_cooldown_timer <= 0.0: can_ram = true

func _patrol(delta: float) -> void:
	if patrol_points.is_empty():
		return
	var dest: Vector2 = patrol_points[patrol_index]
	if global_position.distance_to(dest) < 20.0:
		patrol_index = (patrol_index + 1) % patrol_points.size()
		patrol_timer = 0.0

	patrol_timer += delta
	if patrol_timer < patrol_wait * 0.4:
		velocity = Vector2.ZERO
	else:
		var dir := (dest - global_position).normalized()
		velocity = dir * patrol_speed
		rotation = velocity.angle()

	move_and_slide()
	_check_noise_detection()
	_check_sight_detection()

func _alert(delta: float) -> void:
	velocity = velocity.lerp(Vector2.ZERO, 0.2)
	move_and_slide()
	alert_timer += delta
	if alert_timer > 2.0:
		alert_timer = 0.0
		if is_instance_valid(target):
			state = State.CHASE
		else:
			state = State.PATROL

func _chase() -> void:
	if not is_instance_valid(target):
		state = State.PATROL
		return
	var dist := global_position.distance_to(target.global_position)
	if dist > detect_noise_range * 2.0 and noise_level < 0.15:
		target = null
		state = State.PATROL
		return
	if dist < ram_range and can_ram:
		state = State.RAM
		return
	var dir := (target.global_position - global_position).normalized()
	velocity = dir * chase_speed * night_aggro_multiplier
	rotation = velocity.angle()
	move_and_slide()

func _ram(_delta: float) -> void:
	if not is_instance_valid(target):
		state = State.PATROL
		return
	# Lunge at target
	var dir := (target.global_position - global_position).normalized()
	velocity = dir * ram_speed
	rotation = velocity.angle()
	move_and_slide()
	# Check hit
	for i in get_slide_collision_count():
		var col := get_slide_collision(i)
		var collider := col.get_collider()
		if collider and collider.is_in_group("player"):
			if _sfx_ram and _sfx_ram.stream:
				_sfx_ram.pitch_scale = randf_range(0.85, 1.05)
				_sfx_ram.play()
			collider.take_damage(ram_damage * night_aggro_multiplier)
			can_ram = false
			ram_cooldown_timer = ram_cooldown
			state = State.CHASE
			return
	# Give up ram if too far
	if global_position.distance_to(target.global_position) > ram_range * 1.8:
		state = State.CHASE

func _check_noise_detection() -> void:
	if not is_instance_valid(target):
		var players := get_tree().get_nodes_in_group("player")
		for p in players:
			var dist := global_position.distance_to(p.global_position)
			var noise_range := detect_noise_range * noise_level
			if dist < noise_range:
				target = p
				state = State.ALERT
				alert_timer = 0.0
				return

func _check_sight_detection() -> void:
	var bodies: Array = detection_area.get_overlapping_bodies()
	for body in bodies:
		if body.is_in_group("player"):
			target = body
			state = State.CHASE
			return

func take_damage(amount: float) -> void:
	if state == State.DEAD: return
	hull = max(0.0, hull - amount)
	health_bar.value = hull
	health_bar.visible = true
	if _sfx_hit and _sfx_hit.stream:
		_sfx_hit.pitch_scale = randf_range(0.75, 0.95)
		_sfx_hit.play()
	if hull <= 0.0:
		die()
		return
	sprite.modulate = Color(1.5, 0.3, 0.3, 1.0)
	if not is_instance_valid(target):
		var players := get_tree().get_nodes_in_group("player")
		if players.size() > 0: target = players[0]
	state = State.CHASE
	await get_tree().create_timer(0.12).timeout
	if is_instance_valid(self) and state != State.DEAD:
		sprite.modulate = Color.WHITE

func die() -> void:
	GameManager.register_kill()
	state = State.DEAD
	sprite.modulate = Color(0.25, 0.0, 0.0, 0.4)
	if sfx_death:
		sfx_death.pitch_scale = randf_range(0.7, 0.9)
		var sfx_copy: AudioStreamPlayer2D = sfx_death.duplicate()
		get_parent().add_child(sfx_copy)
		sfx_copy.global_position = global_position
		sfx_copy.play()
		var sfx_len: float = sfx_copy.stream.get_length() if sfx_copy.stream else 1.0
		await get_tree().create_timer(sfx_len + 0.1).timeout
		if is_instance_valid(sfx_copy): sfx_copy.queue_free()
	enemy_died.emit(global_position)
	set_physics_process(false)
	await get_tree().create_timer(1.2).timeout
	if is_instance_valid(self): queue_free()

func _on_body_entered(body: Node) -> void:
	if body.is_in_group("player"):
		target = body
		if state == State.PATROL or state == State.ALERT:
			state = State.CHASE
