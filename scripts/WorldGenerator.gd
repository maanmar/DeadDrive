extends Node2D
## Dead Drive - WorldGenerator
## Spawns humanoid shamblers + stalker cars as enemies.
## Fuel cans replace some pickups. Road debris adds navigation tension.

var world_size: int = 2000
var tree_count: int = 60
var enemy_count_day: int = 5
var enemy_count_night_bonus: int = 5
var car_enemy_count_day: int = 2
var car_enemy_count_night_bonus: int = 2
var goose_count_day: int = 2
var goose_count_night_bonus: int = 2
var safe_radius: float = 380.0

var enemy_scene: PackedScene
var car_enemy_scene: PackedScene
var goose_scene: PackedScene
var pickup_scene: PackedScene

var tex_tree: Texture2D
var tex_tree2: Texture2D
var tex_bush: Texture2D
var tex_rock1: Texture2D
var tex_rock2: Texture2D
var tex_crate: Texture2D
var tex_barrel: Texture2D
var tex_debris: Texture2D
var tex_stain: Texture2D

func _ready() -> void:
	enemy_scene     = _make_enemy_scene()
	car_enemy_scene = _make_car_enemy_scene()
	goose_scene     = _make_goose_scene()
	pickup_scene    = load("res://scenes/Pickup.tscn")
	_load_asset_textures()
	_generate_ground()
	_generate_parallax()
	_generate_fog_patches()
	_generate_trees()
	_generate_props()
	_generate_road_debris()
	_generate_enemies(enemy_count_day)
	_generate_car_enemies(car_enemy_count_day)
	_generate_geese(goose_count_day)
	_place_campfire()
	_scatter_pickups()

func _load_asset_textures() -> void:
	var t := "res://assets/textures/tiles/"
	var p := "res://assets/textures/props/"
	tex_tree   = load(t + "tree_green.png")  as Texture2D
	tex_tree2  = load(t + "tree_green2.png") as Texture2D
	tex_bush   = load(t + "bush_orange.png") as Texture2D
	tex_rock1  = load(p + "rock1.png")       as Texture2D
	tex_rock2  = load(p + "rock2.png")       as Texture2D
	tex_crate  = load(p + "crate.png")       as Texture2D
	tex_barrel = load(p + "barrel.png")      as Texture2D
	tex_debris = load(p + "debris1.png")     as Texture2D
	tex_stain  = load(p + "stain_dark.png")  as Texture2D

# -- Enemy scene builders -------------------------------------------------------
func _make_enemy_scene() -> PackedScene:
	# Inline-build humanoid enemy scene
	var scene := PackedScene.new()
	var root := CharacterBody2D.new()
	root.name = "Enemy"
	root.set_script(load("res://scripts/Enemy.gd"))
	root.collision_layer = 4
	root.collision_mask = 1

	var spr := Sprite2D.new()
	spr.name = "Sprite2D"
	root.add_child(spr)
	spr.owner = root

	var col := CollisionShape2D.new()
	col.name = "CollisionShape2D"
	var shape := CircleShape2D.new()
	shape.radius = 12.0
	col.shape = shape
	root.add_child(col)
	col.owner = root

	var det_area := Area2D.new()
	det_area.name = "DetectionArea"
	det_area.monitoring = true
	det_area.collision_layer = 0
	det_area.collision_mask = 1
	var det_col := CollisionShape2D.new()
	det_col.name = "DetectionShape"
	var det_shape := CircleShape2D.new()
	det_shape.radius = 200.0
	det_col.shape = det_shape
	det_area.add_child(det_col)
	det_col.owner = root
	root.add_child(det_area)
	det_area.owner = root

	var hp := ProgressBar.new()
	hp.name = "HealthBar"
	hp.offset_left = -18.0; hp.offset_top = -28.0
	hp.offset_right = 18.0; hp.offset_bottom = -21.0
	hp.show_percentage = false
	hp.max_value = 45.0; hp.value = 45.0
	root.add_child(hp)
	hp.owner = root

	var sfx := AudioStreamPlayer2D.new()
	sfx.name = "SFXDeath"
	var stream := load("res://assets/audio/sfx_deathscream_alien5.wav")
	if stream: sfx.stream = stream
	sfx.volume_db = 2.0
	sfx.max_distance = 600.0
	root.add_child(sfx)
	sfx.owner = root

	scene.pack(root)
	return scene

func _make_car_enemy_scene() -> PackedScene:
	var scene := PackedScene.new()
	var root := CharacterBody2D.new()
	root.name = "StalkerCar"
	root.set_script(load("res://scripts/StalkerCar.gd"))
	root.collision_layer = 4
	root.collision_mask = 1

	var spr := Sprite2D.new()
	spr.name = "Sprite2D"
	root.add_child(spr)
	spr.owner = root

	var col := CollisionShape2D.new()
	col.name = "CollisionShape2D"
	var shape := RectangleShape2D.new()
	shape.size = Vector2(40, 22)
	col.shape = shape
	root.add_child(col)
	col.owner = root

	var det_area := Area2D.new()
	det_area.name = "DetectionArea"
	det_area.monitoring = true
	det_area.collision_layer = 0
	det_area.collision_mask = 1
	var det_col := CollisionShape2D.new()
	var det_shape := CircleShape2D.new()
	det_shape.radius = 200.0
	det_col.shape = det_shape
	det_area.add_child(det_col)
	det_col.owner = root
	root.add_child(det_area)
	det_area.owner = root

	var hp := ProgressBar.new()
	hp.name = "HealthBar"
	hp.offset_left = -22.0; hp.offset_top = -32.0
	hp.offset_right = 22.0; hp.offset_bottom = -24.0
	hp.show_percentage = false
	hp.max_value = 80.0; hp.value = 80.0
	root.add_child(hp)
	hp.owner = root

	var sfx := AudioStreamPlayer2D.new()
	sfx.name = "SFXDeath"
	var stream := load("res://assets/audio/sfx_deathscream_alien5.wav")
	if stream: sfx.stream = stream
	sfx.volume_db = 4.0
	sfx.max_distance = 800.0
	root.add_child(sfx)
	sfx.owner = root

	scene.pack(root)
	return scene

# -- Spawn functions -----------------------------------------------------------
func _generate_enemies(count: int) -> void:
	var enemies_node: Node2D = $Enemies
	var rng := RandomNumberGenerator.new()
	rng.seed = 42
	var half := world_size / 2
	for i in range(count):
		var pos := _rand_pos(rng, half)
		var e: Node = enemy_scene.instantiate()
		# 30% chance runner
		if rng.randf() < 0.3 and "is_runner" in e:
			e.is_runner = true
			if "speed" in e: e.speed = 130.0
			if "chase_speed" in e: e.chase_speed = 240.0
			if "max_health" in e: e.max_health = 30.0
		e.position = pos
		enemies_node.add_child(e)

func _generate_car_enemies(count: int) -> void:
	var enemies_node: Node2D = $Enemies
	var rng := RandomNumberGenerator.new()
	rng.seed = 99
	var half := world_size / 2
	for i in range(count):
		var pos := _rand_pos(rng, half)
		var e: Node = car_enemy_scene.instantiate()
		e.position = pos
		enemies_node.add_child(e)

func spawn_night_enemies() -> void:
	_generate_enemies(enemy_count_night_bonus)
	_generate_car_enemies(car_enemy_count_night_bonus)
	_generate_geese(goose_count_night_bonus)

# -- Doublegoose scene builder --------------------------------------------------
func _make_goose_scene() -> PackedScene:
	var scene := PackedScene.new()
	var root := CharacterBody2D.new()
	root.name = "Doublegoose"
	root.set_script(load("res://scripts/Doublegoose.gd"))
	root.collision_layer = 4
	root.collision_mask = 1

	var spr := Sprite2D.new()
	spr.name = "Sprite2D"
	root.add_child(spr)
	spr.owner = root

	var col := CollisionShape2D.new()
	col.name = "CollisionShape2D"
	var shape := CircleShape2D.new()
	shape.radius = 14.0
	col.shape = shape
	root.add_child(col)
	col.owner = root

	var det_area := Area2D.new()
	det_area.name = "DetectionArea"
	det_area.monitoring = true
	det_area.collision_layer = 0
	det_area.collision_mask = 1
	var det_col := CollisionShape2D.new()
	var det_shape := CircleShape2D.new()
	det_shape.radius = 380.0
	det_col.shape = det_shape
	det_area.add_child(det_col)
	det_col.owner = root
	root.add_child(det_area)
	det_area.owner = root

	var hp := ProgressBar.new()
	hp.name = "HealthBar"
	hp.offset_left = -20.0; hp.offset_top = -30.0
	hp.offset_right = 20.0; hp.offset_bottom = -22.0
	hp.show_percentage = false
	hp.max_value = 60.0; hp.value = 60.0
	root.add_child(hp)
	hp.owner = root

	var sfx_death := AudioStreamPlayer2D.new()
	sfx_death.name = "SFXDeath"
	var stream_d := load("res://assets/audio/sfx_deathscream_alien5.wav")
	if stream_d: sfx_death.stream = stream_d
	sfx_death.volume_db = 2.0
	sfx_death.max_distance = 700.0
	root.add_child(sfx_death)
	sfx_death.owner = root

	var sfx_shoot := AudioStreamPlayer2D.new()
	sfx_shoot.name = "SFXShoot"
	var stream_s := load("res://assets/audio/sfx_weapon_shotgun2.wav")
	if stream_s: sfx_shoot.stream = stream_s
	sfx_shoot.volume_db = -4.0
	sfx_shoot.max_distance = 600.0
	root.add_child(sfx_shoot)
	sfx_shoot.owner = root

	scene.pack(root)
	return scene

func _generate_geese(count: int) -> void:
	if not goose_scene: return
	var enemies_node: Node2D = $Enemies
	var rng := RandomNumberGenerator.new()
	rng.seed = 179 + int(Time.get_ticks_msec()) % 1000
	var half := world_size / 2
	for i in range(count):
		var pos := _rand_pos(rng, half)
		var e: Node = goose_scene.instantiate()
		e.position = pos
		enemies_node.add_child(e)


# -- Road debris (navigation obstacle) -----------------------------------------
func _generate_road_debris() -> void:
	var props_node: Node2D = $Props
	var rng := RandomNumberGenerator.new()
	rng.seed = 55
	var half := world_size / 2
	for i in range(25):
		var spr := Sprite2D.new()
		if tex_debris:
			spr.texture = tex_debris
			var s := rng.randf_range(0.24, 0.36)
			spr.scale = Vector2(s, s)
			spr.modulate = Color(0.85, 0.82, 0.76, 1.0)
		else:
			var img := Image.create(32, 16, false, Image.FORMAT_RGBA8)
			img.fill(Color(0.3, 0.28, 0.22, 1.0))
			spr.texture = ImageTexture.create_from_image(img)
			spr.modulate = Color(0.5, 0.5, 0.45, 1.0)
		spr.position = _rand_pos(rng, half)
		spr.rotation = rng.randf_range(0, PI * 2)
		spr.z_index = 1
		props_node.add_child(spr)

# -- Pickups - include fuel cans -----------------------------------------------
func _scatter_pickups() -> void:
	if not pickup_scene: return
	var rng := RandomNumberGenerator.new()
	rng.seed = 123
	var half := world_size / 2
	for i in range(24):
		var p: Node = pickup_scene.instantiate()
		p.position = _rand_pos(rng, half)
		# Set pickup_type BEFORE add_child so _ready() builds the correct sprite
		var roll := rng.randf()
		if "pickup_type" in p:
			if roll < 0.4: p.pickup_type = "fuel"
			elif roll < 0.75: p.pickup_type = "ammo"
			else: p.pickup_type = "repair"
		add_child(p)

# -- Ground --------------------------------------------------------------------
func _generate_ground() -> void:
	var ground_node: Node2D = $Ground
	var tile_size := 128
	var half := world_size / 2
	var count := ceili(float(world_size) / tile_size) + 1
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	var variants: Array = GameManager.dark_ground_tex
	if variants.is_empty(): return
	for tx in range(count):
		for ty in range(count):
			var tex: Texture2D = variants[rng.randi_range(0, variants.size() - 1)]
			if tex == null: continue
			var spr := Sprite2D.new()
			spr.texture = tex
			# Per-tile scaling prevents stretching across different texture dimensions
			spr.scale = Vector2(
				float(tile_size) / max(1.0, float(tex.get_width())),
				float(tile_size) / max(1.0, float(tex.get_height()))
			)
			spr.position = Vector2(
				-half + tx * tile_size + tile_size / 2.0,
				-half + ty * tile_size + tile_size / 2.0
			)
			spr.rotation = rng.randi_range(0, 3) * (PI / 2.0)
			ground_node.add_child(spr)

func _generate_parallax() -> void:
	var pb := ParallaxBackground.new()
	pb.name = "ParallaxBG"
	add_child(pb)
	move_child(pb, 0)
	var scroll_scales := [Vector2(0.0,0.0), Vector2(0.04,0.02), Vector2(0.10,0.05), Vector2(0.20,0.10)]
	var modulates := [Color(0.01,0.01,0.01,1), Color(0.02,0.03,0.02,1), Color(0.04,0.055,0.03,1), Color(0.07,0.09,0.05,1)]
	var scales := [Vector2(6,6), Vector2(3,3), Vector2(2.5,2.5), Vector2(2,2)]
	var textures: Array = [GameManager.vignette_tex] + GameManager.parallax_tree_tex
	for i in range(min(4, textures.size())):
		if not textures[i]: continue
		var pl := ParallaxLayer.new()
		pl.motion_scale = scroll_scales[i]
		pl.motion_mirroring = Vector2(512, 512)
		var spr := Sprite2D.new()
		spr.texture = textures[i]
		spr.scale = scales[i]
		spr.modulate = modulates[i]
		pl.add_child(spr)
		pb.add_child(pl)

func _generate_fog_patches() -> void:
	if not GameManager.fog_patch_tex: return
	var rng := RandomNumberGenerator.new()
	rng.seed = 88
	var half := world_size / 2
	for i in range(30):
		var spr := Sprite2D.new()
		spr.texture = GameManager.fog_patch_tex
		spr.position = _rand_pos(rng, half)
		spr.scale = Vector2(rng.randf_range(1.5, 3.5), rng.randf_range(1.5, 3.5))
		spr.modulate = Color(0.06, 0.07, 0.05, rng.randf_range(0.3, 0.6))
		spr.z_index = 5
		add_child(spr)

func _generate_trees() -> void:
	var trees_node: Node2D = $Trees
	var rng := RandomNumberGenerator.new()
	rng.seed = 33
	var half := world_size / 2
	var textures: Array = [tex_tree, tex_tree2, tex_bush]
	textures = textures.filter(func(t): return t != null)
	if textures.is_empty(): return
	for i in range(tree_count):
		var tex: Texture2D = textures[rng.randi_range(0, textures.size()-1)]
		var spr := Sprite2D.new()
		spr.texture = tex
		spr.position = _rand_pos(rng, half)
		var target_px: float = rng.randf_range(58.0, 96.0) if tex != tex_bush else rng.randf_range(44.0, 68.0)
		var s: float = target_px / max(1.0, float(tex.get_width()))
		spr.scale = Vector2(s, s)
		spr.rotation = rng.randf_range(0, TAU)
		spr.modulate = Color(0.75, 0.80, 0.72, 1.0)
		trees_node.add_child(spr)

func _generate_props() -> void:
	var props_node: Node2D = $Props
	var rng := RandomNumberGenerator.new()
	rng.seed = 66
	var half := world_size / 2
	var textures: Array = [tex_rock1, tex_rock2, tex_crate, tex_barrel, tex_stain]
	textures = textures.filter(func(t): return t != null)
	if textures.is_empty(): return
	for i in range(44):
		var tex: Texture2D = textures[rng.randi_range(0, textures.size()-1)]
		var spr := Sprite2D.new()
		spr.texture = tex
		spr.position = _rand_pos(rng, half)
		spr.rotation = rng.randf_range(0, PI * 2)
		var target_px: float = rng.randf_range(34.0, 56.0)
		var s: float = target_px / max(1.0, float(tex.get_width()))
		spr.scale = Vector2(s, s)
		spr.modulate = Color(0.88, 0.85, 0.80, 1.0)
		props_node.add_child(spr)

var _refuel_pos: Vector2 = Vector2(120, 0)
const REFUEL_RADIUS: float = 95.0

func _place_campfire() -> void:
	var station := Node2D.new()
	station.name = "RefuelStation"
	station.position = _refuel_pos
	add_child(station)

	var light := PointLight2D.new()
	if GameManager.light_tex: light.texture = GameManager.light_tex
	light.energy = 0.9
	light.color = Color(0.35, 0.85, 1.0, 1.0)  # blue-white refuel beacon
	light.scale = Vector2(3.2, 3.2)
	station.add_child(light)
	var tw := create_tween().set_loops()
	tw.tween_property(light, "energy", 1.15, 0.8).set_trans(Tween.TRANS_SINE)
	tw.tween_property(light, "energy", 0.55, 1.0).set_trans(Tween.TRANS_SINE)

	if tex_barrel:
		var b := Sprite2D.new()
		b.texture = tex_barrel
		b.scale = Vector2(0.26, 0.26)
		b.position = Vector2(22, -14)
		station.add_child(b)
	if tex_crate:
		var c := Sprite2D.new()
		c.texture = tex_crate
		c.scale = Vector2(0.24, 0.24)
		c.position = Vector2(-24, 16)
		c.rotation = 0.3
		station.add_child(c)

	var lbl := Label.new()
	lbl.text = "REFUEL / REPAIR"
	lbl.position = Vector2(-46, -42)
	lbl.add_theme_font_size_override("font_size", 10)
	lbl.modulate = Color(0.55, 0.92, 1.0, 0.9)
	station.add_child(lbl)

func _process(delta: float) -> void:
	# Active refuel & slow hull repair inside the beacon radius
	var players := get_tree().get_nodes_in_group("player")
	if players.is_empty(): return
	var p := players[0]
	if is_instance_valid(p) and p.global_position.distance_to(_refuel_pos) <= REFUEL_RADIUS:
		if p.has_method("give_fuel") and "fuel" in p and "max_fuel" in p and p.fuel < p.max_fuel:
			p.give_fuel(16.0 * delta)
		if p.has_method("heal") and "hull" in p and "max_hull" in p and p.hull < p.max_hull:
			p.heal(4.5 * delta)

func _rand_pos(rng: RandomNumberGenerator, half: int) -> Vector2:
	var pos := Vector2.ZERO
	var attempts := 0
	while pos.length() < safe_radius and attempts < 30:
		pos = Vector2(rng.randf_range(-half, half), rng.randf_range(-half, half))
		attempts += 1
	return pos
