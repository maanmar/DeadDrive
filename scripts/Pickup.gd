extends Area2D
## Dead Drive Pickup - fuel can, ammo box, or repair kit.

var pickup_type: String = "ammo"  # "fuel" | "ammo" | "repair"
var collected: bool = false

@onready var sprite: Sprite2D = $Sprite2D
@onready var light: PointLight2D = $Glow
@onready var label: Label = get_node_or_null("Label")

var _bob_phase: float = 0.0
var _sfx_pickup: AudioStreamPlayer2D = null

func _ready() -> void:
	_bob_phase = randf_range(0.0, TAU)
	body_entered.connect(_on_body_entered)
	_sfx_pickup = AudioStreamPlayer2D.new()
	var s := load("res://assets/audio/sfx_pickup_chime.ogg") as AudioStream
	if s: _sfx_pickup.stream = s
	_sfx_pickup.volume_db = 1.0
	add_child(_sfx_pickup)
	_build_sprite()
	_pulse_light()

func _process(delta: float) -> void:
	_bob_phase += delta * 2.8
	if sprite:
		sprite.position.y = sin(_bob_phase) * 3.0

func _build_sprite() -> void:
	var path := ""
	var title := ""
	match pickup_type:
		"fuel":
			path = "res://assets/textures/props/pickup_fuel.png"
			title = "FUEL"
		"ammo":
			path = "res://assets/textures/props/pickup_ammo.png"
			title = "AMMO"
		"repair":
			path = "res://assets/textures/props/pickup_repair.png"
			title = "REPAIR"
		_:
			path = "res://assets/textures/props/pickup_ammo.png"
			title = "LOOT"
	if label:
		label.text = title
	var tex := load(path) as Texture2D
	if sprite and tex:
		sprite.texture = tex
		sprite.scale = Vector2(0.24, 0.24)
	elif sprite:
		var img := Image.create(18, 18, false, Image.FORMAT_RGBA8)
		img.fill(Color(0.8, 0.7, 0.3, 1.0))
		sprite.texture = ImageTexture.create_from_image(img)

func _pulse_light() -> void:
	if not light: return
	if GameManager.light_tex:
		light.texture = GameManager.light_tex
	light.scale = Vector2(0.95, 0.95)
	match pickup_type:
		"fuel":   light.color = Color(1.0, 0.55, 0.15, 1.0)
		"ammo":   light.color = Color(1.0, 0.95, 0.35, 1.0)
		"repair": light.color = Color(0.25, 1.0, 0.45, 1.0)
	light.energy = 0.55
	var tw := create_tween().set_loops()
	tw.tween_property(light, "energy", 0.85, 0.7).set_trans(Tween.TRANS_SINE)
	tw.tween_property(light, "energy", 0.35, 0.9).set_trans(Tween.TRANS_SINE)

func _on_body_entered(body: Node) -> void:
	if collected or not body.is_in_group("player"): return
	collected = true
	if _sfx_pickup and _sfx_pickup.stream:
		var copy := _sfx_pickup.duplicate() as AudioStreamPlayer2D
		get_parent().add_child(copy)
		copy.global_position = global_position
		copy.pitch_scale = randf_range(0.94, 1.08)
		copy.play()
		copy.finished.connect(copy.queue_free)
	match pickup_type:
		"fuel":
			if body.has_method("give_fuel"):
				body.give_fuel(40.0)
				_show_popup("FUEL +40%", Color(1.0, 0.7, 0.2, 1.0))
		"ammo":
			if body.has_method("give_ammo"):
				body.give_ammo(12)
				_show_popup("AMMO +12", Color(1.0, 1.0, 0.4, 1.0))
		"repair":
			if body.has_method("heal"):
				body.heal(30.0)
				_show_popup("REPAIR +30%", Color(0.3, 1.0, 0.4, 1.0))
	queue_free()

func _show_popup(msg: String, col: Color) -> void:
	var hud_nodes := get_tree().get_nodes_in_group("hud")
	for h in hud_nodes:
		if h.has_method("show_pickup_message"):
			h.show_pickup_message(msg, col)
