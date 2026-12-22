extends CanvasLayer

## Virtual touch controls for Android.
## LEFT half: floating joystick (appears where finger touches).
## RIGHT side: SHOOT, MELEE, RELOAD, LIGHT buttons + SPRINT toggle.

@onready var joystick_base: Control = $JoystickBase
@onready var joystick_knob: Control = $JoystickBase/Knob
@onready var btn_shoot:  Button = $BtnShoot
@onready var btn_melee:  Button = $BtnMelee
@onready var btn_reload: Button = $BtnReload
var btn_sprint:     Button = null
var btn_pause:      Button = null
var btn_flashlight: Button = null

const JOYSTICK_RADIUS: float = 80.0

var joystick_touch_index: int = -1
var joystick_origin: Vector2 = Vector2.ZERO
var joystick_value: Vector2 = Vector2.ZERO
var _sprint_active: bool = false

var player: Node = null

func _ready() -> void:
	btn_sprint = get_node_or_null("BtnSprint")
	btn_pause  = get_node_or_null("BtnPause")
	btn_shoot.pressed.connect(_on_shoot_pressed)
	btn_melee.pressed.connect(_on_melee_pressed)
	btn_reload.pressed.connect(_on_reload_pressed)
	if btn_sprint:
		btn_sprint.button_down.connect(_on_sprint_down)
		btn_sprint.button_up.connect(_on_sprint_up)
	if btn_pause:
		btn_pause.pressed.connect(_on_pause_pressed)
	btn_flashlight = get_node_or_null("BtnFlashlight")
	if btn_flashlight:
		btn_flashlight.pressed.connect(_on_flashlight_pressed)
	joystick_knob.position = Vector2.ZERO

func _get_player() -> Node:
	if is_instance_valid(player):
		return player
	var players: Array = get_tree().get_nodes_in_group("player")
	if players.size() > 0:
		player = players[0]
	return player

func _process(_delta: float) -> void:
	var p: Node = _get_player()
	if p == null:
		return
	p.set_move_input(joystick_value)
	p.set_sprint_input(_sprint_active)
	if joystick_value.length() > 0.1:
		p.set_aim_position(p.global_position + joystick_value * 200.0)

func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		_handle_touch(event)
	elif event is InputEventScreenDrag:
		_handle_drag(event)

func _handle_touch(event: InputEventScreenTouch) -> void:
	var touch_pos: Vector2 = event.position
	if event.pressed:
		if touch_pos.x < get_viewport().get_visible_rect().size.x * 0.45:
			if joystick_touch_index == -1:
				joystick_touch_index = event.index
				joystick_origin = touch_pos
				joystick_base.position = touch_pos - joystick_base.pivot_offset
				joystick_base.visible = true
				joystick_knob.position = Vector2.ZERO
	else:
		if event.index == joystick_touch_index:
			joystick_touch_index = -1
			joystick_value = Vector2.ZERO
			joystick_knob.position = Vector2.ZERO
			joystick_base.visible = false

func _handle_drag(event: InputEventScreenDrag) -> void:
	if event.index == joystick_touch_index:
		var delta: Vector2 = event.position - joystick_origin
		var clamped: Vector2 = delta.limit_length(JOYSTICK_RADIUS)
		joystick_knob.position = clamped
		joystick_value = clamped / JOYSTICK_RADIUS

func _on_shoot_pressed() -> void:
	var p: Node = _get_player()
	if p: p.shoot()

func _on_melee_pressed() -> void:
	var p: Node = _get_player()
	if p: p.do_ram()

func _on_reload_pressed() -> void:
	var p: Node = _get_player()
	if p: p.start_reload()

func _on_sprint_down() -> void:
	_sprint_active = true

func _on_sprint_up() -> void:
	_sprint_active = false

func _on_pause_pressed() -> void:
	# Bubble up to Main via group call
	var mains: Array = get_tree().get_nodes_in_group("main")
	for m in mains:
		if m.has_method("_on_pause_btn_pressed"):
			m._on_pause_btn_pressed()

func _on_flashlight_pressed() -> void:
	var p: Node = _get_player()
	if p and p.has_method("toggle_headlights"): p.toggle_headlights()
