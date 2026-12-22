extends CharacterBody2D
## Dead Drive - Humanoid Enemy (Shambler / Runner)
## Detects the player via sound (engine noise radius) and sight.
## Can be run over by the ramming toilet tank.

enum State { IDLE, PATROL, CHASE, ATTACK, HURT, DEAD }

var state: int = State.PATROL
var max_health: float = 45.0
var health: float = 45.0
var speed: float = 90.0
var chase_speed: float = 170.0
var is_runner: bool = false    # runners are faster, detect from further
var attack_damage: float = 12.0
var attack_range: float = 38.0
var sight_range: float = 180.0
var noise_detect_range: float = 240.0
var attack_cooldown: float = 1.4
var can_attack: bool = true
var target: Node = null
var patrol_points: Array = []
var patrol_index: int = 0
var patrol_wait: float = 2.0
var patrol_timer: float = 0.0
var hurt_timer: float = 0.0
var hurt_duration: float = 0.25
var attack_timer_val: float = 0.0
var night_aggro_multiplier: float = 1.0
var noise_level: float = 0.0   # set from Main each frame

signal enemy_died(pos)

@onready var sprite: Sprite2D = $Sprite2D
@onready var detection_area: Area2D = $DetectionArea
@onready var health_bar: ProgressBar = $HealthBar
@onready var sfx_death: AudioStreamPlayer2D = $SFXDeath

var _sfx_hit: AudioStreamPlayer2D = null

func _ready() -> void:
	add_to_group("enemy")
	health = max_health   # sync in case is_runner changed max_health before _ready
	health_bar.max_value = max_health
	health_bar.value = max_health
	health_bar.visible = false
	_sfx_hit = AudioStreamPlayer2D.new()
	var hit_stream := load("res://assets/audio/sfx_enemy_hit.ogg") as AudioStream
	if hit_stream: _sfx_hit.stream = hit_stream
	_sfx_hit.volume_db = -2.0
	_sfx_hit.max_distance = 600.0
	add_child(_sfx_hit)
	_build_sprite()
	_generate_patrol_points()
	detection_area.body_entered.connect(_on_body_entered)

func _build_sprite() -> void:
	var path := "res://assets/textures/enemy/zombie_runner.png" if is_runner else "res://assets/textures/enemy/zombie_shambler.png"
	var tex := load(path) as Texture2D
	if tex:
		sprite.texture = tex
		sprite.scale = Vector2(0.22, 0.22) if is_runner else Vector2(0.24, 0.24)
	else:
		var img := Image.create(20, 28, false, Image.FORMAT_RGBA8)
		img.fill(Color(0.55, 0.55, 0.5, 1.0) if not is_runner else Color(0.7, 0.3, 0.25, 1.0))
		sprite.texture = ImageTexture.create_from_image(img)
		sprite.scale = Vector2(1.2, 1.2)

func _generate_patrol_points() -> void:
	for i in range(4):
		var angle := (PI * 2.0 / 4.0) * float(i)
		patrol_points.append(global_position + Vector2(cos(angle), sin(angle)) * 70.0)

func _physics_process(delta: float) -> void:
	_handle_timers(delta)
	match state:
		State.IDLE:   _idle_state(delta)
		State.PATROL: _patrol_state()
		State.CHASE:  _chase_state()
		State.ATTACK: _attack_state()
		State.HURT:   _hurt_state()

func _handle_timers(delta: float) -> void:
	if attack_timer_val > 0.0:
		attack_timer_val -= delta
		if attack_timer_val <= 0.0: can_attack = true
	if hurt_timer > 0.0:
		hurt_timer -= delta

func _idle_state(delta: float) -> void:
	patrol_timer += delta
	if patrol_timer >= patrol_wait:
		patrol_timer = 0.0
		state = State.PATROL
	_check_noise_detection()

func _patrol_state() -> void:
	if patrol_points.is_empty(): state = State.IDLE; return
	var dest: Vector2 = patrol_points[patrol_index]
	if global_position.distance_to(dest) < 12.0:
		patrol_index = (patrol_index + 1) % patrol_points.size()
		state = State.IDLE
		return
	var dir := (dest - global_position).normalized()
	velocity = dir * speed
	rotation = velocity.angle()
	move_and_slide()
	_check_noise_detection()
	_check_sight_detection()

func _chase_state() -> void:
	if not is_instance_valid(target): state = State.PATROL; return
	var dist := global_position.distance_to(target.global_position)
	if dist <= attack_range: state = State.ATTACK; return
	if dist > noise_detect_range * 2.5 and noise_level < 0.1:
		target = null; state = State.PATROL; return
	var dir := (target.global_position - global_position).normalized()
	var spd := (chase_speed if is_runner else chase_speed * 0.75) * night_aggro_multiplier
	velocity = dir * spd
	rotation = velocity.angle()
	move_and_slide()

func _attack_state() -> void:
	if not is_instance_valid(target): state = State.PATROL; return
	var dist := global_position.distance_to(target.global_position)
	if dist > attack_range * 1.5: state = State.CHASE; return
	velocity = Vector2.ZERO
	rotation = (target.global_position - global_position).angle()
	if can_attack: _do_attack()

func _hurt_state() -> void:
	velocity = velocity.lerp(Vector2.ZERO, 0.15)
	move_and_slide()
	if hurt_timer <= 0.0:
		state = State.CHASE if is_instance_valid(target) else State.PATROL

func _check_noise_detection() -> void:
	if is_instance_valid(target): return
	var players := get_tree().get_nodes_in_group("player")
	for p in players:
		var dist := global_position.distance_to(p.global_position)
		var noise_radius := noise_detect_range * noise_level
		if dist < noise_radius:
			target = p
			state = State.CHASE
			return

func _check_sight_detection() -> void:
	var bodies: Array = detection_area.get_overlapping_bodies()
	for body in bodies:
		if body.is_in_group("player"):
			target = body
			state = State.CHASE
			return

func _do_attack() -> void:
	can_attack = false
	attack_timer_val = attack_cooldown
	if is_instance_valid(target) and target.has_method("take_damage"):
		if global_position.distance_to(target.global_position) <= attack_range:
			target.take_damage(attack_damage * night_aggro_multiplier)
	if is_instance_valid(target):
		velocity = (target.global_position - global_position).normalized() * 350.0

func take_damage(amount: float) -> void:
	if state == State.DEAD: return
	health = max(0.0, health - amount)
	health_bar.value = health
	health_bar.visible = true
	if _sfx_hit and _sfx_hit.stream:
		_sfx_hit.pitch_scale = randf_range(0.9, 1.15)
		_sfx_hit.play()
	if health <= 0.0:
		die()
		return
	state = State.HURT
	hurt_timer = hurt_duration
	sprite.modulate = Color(1.0, 0.15, 0.15, 1.0)
	if is_instance_valid(target):
		velocity = (global_position - target.global_position).normalized() * 200.0
	await get_tree().create_timer(0.15).timeout
	if is_instance_valid(self) and state != State.DEAD:
		sprite.modulate = Color.WHITE
		state = State.CHASE

func die() -> void:
	GameManager.register_kill()
	state = State.DEAD
	sprite.modulate = Color(0.3, 0.0, 0.0, 0.45)
	if sfx_death:
		sfx_death.pitch_scale = randf_range(0.85, 1.15)
		var sfx_copy: AudioStreamPlayer2D = sfx_death.duplicate()
		get_parent().add_child(sfx_copy)
		sfx_copy.global_position = global_position
		sfx_copy.play()
		var sfx_len: float = sfx_copy.stream.get_length() if sfx_copy.stream else 1.0
		await get_tree().create_timer(sfx_len + 0.1).timeout
		if is_instance_valid(sfx_copy): sfx_copy.queue_free()
	enemy_died.emit(global_position)
	set_physics_process(false)
	await get_tree().create_timer(1.5).timeout
	if is_instance_valid(self): queue_free()

func _on_body_entered(body: Node) -> void:
	if body.is_in_group("player"):
		target = body
		if state in [State.PATROL, State.IDLE]: state = State.CHASE
