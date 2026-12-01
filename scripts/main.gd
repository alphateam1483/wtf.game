extends Node2D

const PlayerScript = preload("res://scripts/player.gd")
const EnemyScript = preload("res://scripts/enemy.gd")
const T := 16
const GROUND := 17          # tile row of the grass top
const LEVEL_TILES := 150

var world: Node2D
var player
var boss
var flag_locked := true
var finished := false
var coins := 0
var time := 0.0
var coin_frames: SpriteFrames
var msg_id := 0

var hearts_box: HBoxContainer
var coin_label: Label
var time_label: Label
var power_label: Label
var boss_label: Label
var msg: Label


func _ready() -> void:
	_setup_input()
	_make_background()
	world = Node2D.new()
	add_child(world)
	_make_level()
	_make_player()
	_make_hud()
	Audio.play_music()
	_show_msg("Move: A/D or arrows   Jump: Space   Attack: J   Run: Shift   Restart: R", 5.0)


func _process(delta: float) -> void:
	if Input.is_action_just_pressed("restart"):
		get_tree().reload_current_scene()
	if not finished and not player.dead:
		time += delta
	time_label.text = _fmt(time)
	coin_label.text = "Coins: %d" % coins
	power_label.text = player.power_text()
	if boss and is_instance_valid(boss) and not boss.dead:
		boss_label.text = "BOSS HP: %d" % boss.health
	else:
		boss_label.text = ""


# ---------------------------------------------------------------- setup

func _setup_input() -> void:
	var map := {
		"left": [KEY_A, KEY_LEFT],
		"right": [KEY_D, KEY_RIGHT],
		"jump": [KEY_SPACE, KEY_W, KEY_UP],
		"attack": [KEY_J, KEY_Z, KEY_X],
		"run": [KEY_SHIFT],
		"restart": [KEY_R],
	}
	for a in map:
		if InputMap.has_action(a):
			continue
		InputMap.add_action(a)
		for k in map[a]:
			var e := InputEventKey.new()
			e.physical_keycode = k
			InputMap.action_add_event(a, e)


func _make_background() -> void:
	var bg := ParallaxBackground.new()
	add_child(bg)
	var scales := [0.0, 0.1, 0.25, 0.45]
	for i in 4:
		var layer := ParallaxLayer.new()
		layer.motion_scale = Vector2(scales[i], 0.0)
		layer.motion_mirroring = Vector2(576, 0)
		var s := Sprite2D.new()
		s.texture = load("res://assets/bg/%d.png" % (i + 1))
		s.centered = false
		layer.add_child(s)
		bg.add_child(layer)


func _tex(n: String) -> Texture2D:
	return load("res://assets/tiles/%s.png" % n)


func _tile(n: String, tx: int, ty: int) -> void:
	var s := Sprite2D.new()
	s.texture = _tex(n)
	s.centered = false
	s.position = Vector2(tx * T, ty * T)
	world.add_child(s)


func _solid(tx: int, ty: int, w: int, h: int, one_way := false) -> void:
	var b := StaticBody2D.new()
	b.collision_layer = 1
	b.collision_mask = 0
	var cs := CollisionShape2D.new()
	var r := RectangleShape2D.new()
	r.size = Vector2(w * T, h * T)
	cs.shape = r
	cs.position = Vector2((tx + w / 2.0) * T, (ty + h / 2.0) * T)
	cs.one_way_collision = one_way
	b.add_child(cs)
	world.add_child(b)


# ---------------------------------------------------------------- level

func _make_level() -> void:
	# ground pieces: [start tile, end tile)  -> gaps between them are pits
	var segs := [[0, 24], [27, 46], [49, 72], [75, 100], [103, 150]]
	for s in segs:
		_ground(s[0], s[1])
	_solid(-1, 0, 1, 20)                 # left wall
	_solid(LEVEL_TILES, 0, 1, 20)        # right wall

	# floating platforms: [x, y, length]
	var plats := [[12, 14, 4], [34, 14, 3], [39, 11, 4], [54, 14, 3], [60, 14, 3],
			[78, 14, 4], [84, 11, 3], [90, 14, 3], [107, 14, 4]]
	for p in plats:
		_platform(p[0], p[1], p[2])

	# question blocks: [x, y, content]  content = coin / shockwave / shield / speed
	var blocks := [[8, 13, "coin"], [10, 13, "shockwave"], [31, 13, "coin"],
			[56, 13, "shield"], [80, 13, "coin"], [88, 13, "speed"], [109, 13, "coin"]]
	for b in blocks:
		_block(b[0], b[1], b[2])

	# coins: [x tile, y tile, how many in a row]
	for c in [[4, 16, 4], [13, 13, 3], [28, 16, 3], [35, 13, 2], [40, 10, 3], [55, 13, 2],
			[61, 13, 2], [66, 16, 3], [79, 13, 3], [85, 10, 2], [91, 13, 2], [95, 16, 3],
			[108, 13, 3], [118, 16, 4], [140, 16, 3]]:
		for i in c[2]:
			_coin(Vector2((c[0] + i) * T + 8, c[1] * T + 8))

	# spikes
	for x in [20, 21, 66, 94]:
		_spikes(x)

	# enemies: [kind, x tile]
	for e in [["slime", 15], ["slime", 38], ["soldier", 42], ["slime", 58], ["slime", 68],
			["soldier", 84], ["slime", 92], ["captain", 112], ["boss", 134]]:
		_enemy(e[0], e[1])

	_spawn_power(Vector2(106 * T + 8, 16 * T + 8), "shield")
	_flag(146)


func _ground(a: int, b: int) -> void:
	_solid(a, GROUND, b - a, 3)
	for x in range(a, b):
		var col := "m"
		if x == a:
			col = "l"
		elif x == b - 1:
			col = "r"
		var top := "grass_t"
		var mid := "grass_m"
		var low := "grass_b"
		if col == "l":
			top = "grass_tl"
			mid = "grass_l"
			low = "grass_bl"
		elif col == "r":
			top = "grass_tr"
			mid = "grass_r"
			low = "grass_br"
		_tile(top, x, GROUND)
		_tile(mid, x, GROUND + 1)
		_tile(low, x, GROUND + 2)


func _platform(x: int, y: int, length: int) -> void:
	_solid(x, y, length, 1, true)
	for i in length:
		var n := "grass_strip_m"
		if i == 0:
			n = "grass_strip_l"
		elif i == length - 1:
			n = "grass_strip_r"
		_tile(n, x + i, y)


func _block(x: int, y: int, content: String) -> void:
	var b := StaticBody2D.new()
	b.collision_layer = 1
	b.collision_mask = 0
	b.position = Vector2(x * T + 8, y * T + 8)
	var s := Sprite2D.new()
	s.name = "Sprite"
	s.texture = _tex("question_block")
	b.add_child(s)
	var cs := CollisionShape2D.new()
	var r := RectangleShape2D.new()
	r.size = Vector2(16, 16)
	cs.shape = r
	b.add_child(cs)
	var area := Area2D.new()
	area.collision_layer = 0
	area.collision_mask = 2
	var acs := CollisionShape2D.new()
	var ar := RectangleShape2D.new()
	ar.size = Vector2(12, 8)
	acs.shape = ar
	acs.position = Vector2(0, 12)
	area.add_child(acs)
	b.add_child(area)
	area.body_entered.connect(_on_block_hit.bind(b, content))
	world.add_child(b)


func _on_block_hit(body: Node, blk: StaticBody2D, content: String) -> void:
	if not body.is_in_group("player") or blk.has_meta("used"):
		return
	if body.vy_before > -20.0:
		return   # only when hitting it from below while jumping
	blk.set_meta("used", true)
	var s: Sprite2D = blk.get_node("Sprite")
	s.texture = _tex("question_block_used")
	var tw := create_tween()
	tw.tween_property(s, "position:y", -4.0, 0.07)
	tw.tween_property(s, "position:y", 0.0, 0.07)
	Audio.play_sfx("block")
	if content == "coin":
		_add_coin()
	else:
		call_deferred("_spawn_power", blk.position + Vector2(0, -18), content)


func _coin_frames() -> SpriteFrames:
	if coin_frames == null:
		coin_frames = SpriteFrames.new()
		coin_frames.remove_animation("default")
		coin_frames.add_animation("spin")
		coin_frames.set_animation_speed("spin", 10.0)
		var sheet: Texture2D = load("res://assets/items/coin.png")
		for i in 6:
			var at := AtlasTexture.new()
			at.atlas = sheet
			at.region = Rect2(i * 32, 0, 32, 32)
			coin_frames.add_frame("spin", at)
	return coin_frames


func _coin(pos: Vector2) -> void:
	var a := Area2D.new()
	a.collision_layer = 0
	a.collision_mask = 2
	a.position = pos
	var sp := AnimatedSprite2D.new()
	sp.sprite_frames = _coin_frames()
	sp.scale = Vector2(0.5, 0.5)
	sp.play("spin")
	sp.frame = randi() % 6
	a.add_child(sp)
	var cs := CollisionShape2D.new()
	var c := CircleShape2D.new()
	c.radius = 6.0
	cs.shape = c
	a.add_child(cs)
	a.body_entered.connect(_on_coin.bind(a))
	world.add_child(a)


func _on_coin(body: Node, coin: Area2D) -> void:
	if body.is_in_group("player"):
		_add_coin()
		coin.queue_free()


func _add_coin() -> void:
	coins += 1
	Audio.play_sfx("coin")


func _spikes(x: int) -> void:
	var a := Area2D.new()
	a.collision_layer = 0
	a.collision_mask = 2
	a.position = Vector2(x * T + 8, (GROUND - 1) * T + 8)
	var s := Sprite2D.new()
	s.texture = _tex("spikes")
	a.add_child(s)
	var cs := CollisionShape2D.new()
	var r := RectangleShape2D.new()
	r.size = Vector2(12, 8)
	cs.shape = r
	cs.position = Vector2(0, 4)
	a.add_child(cs)
	a.body_entered.connect(_on_hazard)
	world.add_child(a)


func _on_hazard(body: Node) -> void:
	if body.is_in_group("player"):
		body.take_damage(1)
		body.velocity.y = -200.0


func _enemy(kind: String, x: int) -> void:
	var e := EnemyScript.new()
	e.kind = kind
	e.position = Vector2(x * T + 8, GROUND * T)
	world.add_child(e)
	if kind == "boss":
		boss = e
		e.defeated.connect(_on_boss_defeated)


func _on_boss_defeated() -> void:
	flag_locked = false
	_show_msg("Boss defeated! Run to the flag!", 3.0)


func _spawn_power(pos: Vector2, kind: String) -> void:
	var tex_name := {"shockwave": "star", "shield": "gem_green", "speed": "gem_red"}
	var a := Area2D.new()
	a.collision_layer = 0
	a.collision_mask = 2
	a.position = pos
	var s := Sprite2D.new()
	s.texture = _tex(tex_name[kind])
	a.add_child(s)
	var cs := CollisionShape2D.new()
	var c := CircleShape2D.new()
	c.radius = 8.0
	cs.shape = c
	a.add_child(cs)
	var tw := s.create_tween().set_loops()
	tw.tween_property(s, "position:y", -3.0, 0.5)
	tw.tween_property(s, "position:y", 3.0, 0.5)
	a.body_entered.connect(_on_power.bind(a, kind))
	world.add_child(a)


func _on_power(body: Node, a: Area2D, kind: String) -> void:
	if not body.is_in_group("player"):
		return
	body.activate(kind)
	Audio.play_sfx("power")
	var names := {"shockwave": "SHOCKWAVE!", "shield": "SHIELD!", "speed": "SPEED BOOST!"}
	_show_msg(names[kind], 1.5)
	a.queue_free()


func _flag(x: int) -> void:
	var a := Area2D.new()
	a.collision_layer = 0
	a.collision_mask = 2
	a.position = Vector2(x * T + 8, GROUND * T)
	var sf := SpriteFrames.new()
	sf.remove_animation("default")
	sf.add_animation("wave")
	sf.set_animation_speed("wave", 8.0)
	var sheet: Texture2D = load("res://assets/items/flag.png")
	for i in 7:
		var at := AtlasTexture.new()
		at.atlas = sheet
		at.region = Rect2(i * 64, 0, 64, 64)
		sf.add_frame("wave", at)
	var sp := AnimatedSprite2D.new()
	sp.sprite_frames = sf
	sp.scale = Vector2(0.5, 0.5)
	sp.position = Vector2(0, -16)
	sp.play("wave")
	a.add_child(sp)
	var cs := CollisionShape2D.new()
	var r := RectangleShape2D.new()
	r.size = Vector2(20, 32)
	cs.shape = r
	cs.position = Vector2(0, -16)
	a.add_child(cs)
	a.body_entered.connect(_on_flag)
	world.add_child(a)


func _on_flag(body: Node) -> void:
	if finished or not body.is_in_group("player"):
		return
	if flag_locked:
		_show_msg("Defeat the boss first!", 1.5)
		return
	finished = true
	Audio.play_sfx("win")
	var cfg := ConfigFile.new()
	cfg.load("user://save.cfg")
	var best: float = cfg.get_value("level1", "best", 999999.0)
	var line := ""
	if time < best:
		cfg.set_value("level1", "best", time)
		cfg.save("user://save.cfg")
		line = "NEW BEST TIME!"
	else:
		line = "Best: " + _fmt(best)
	_show_msg("LEVEL COMPLETE!\nTime %s   Coins %d\n%s\nPress R to play again" % [_fmt(time), coins, line])


# ---------------------------------------------------------------- player + HUD

func _make_player() -> void:
	player = PlayerScript.new()
	player.position = Vector2(3 * T, GROUND * T - 1)
	world.add_child(player)
	player.camera.limit_left = 0
	player.camera.limit_right = LEVEL_TILES * T
	player.camera.limit_top = 0
	player.camera.limit_bottom = 324
	player.died.connect(_on_player_died)


func _on_player_died() -> void:
	Audio.play_sfx("lose")
	_show_msg("Bounce Back!")
	await get_tree().create_timer(1.8).timeout
	get_tree().reload_current_scene()


func _make_hud() -> void:
	var hud := CanvasLayer.new()
	hud.layer = 10
	add_child(hud)

	hearts_box = HBoxContainer.new()
	hearts_box.position = Vector2(6, 4)
	hud.add_child(hearts_box)
	player.health_changed.connect(_set_hearts)
	_set_hearts(player.health, player.max_health)

	coin_label = _label(hud, Vector2(6, 24), 12)
	power_label = _label(hud, Vector2(6, 40), 12)
	time_label = _label(hud, Vector2(500, 4), 12)
	boss_label = _label(hud, Vector2(230, 4), 12)

	msg = Label.new()
	msg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	msg.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	msg.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	msg.add_theme_font_size_override("font_size", 20)
	msg.add_theme_color_override("font_outline_color", Color.BLACK)
	msg.add_theme_constant_override("outline_size", 6)
	msg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	msg.hide()
	hud.add_child(msg)


func _label(parent: Node, pos: Vector2, size: int) -> Label:
	var l := Label.new()
	l.position = pos
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_outline_color", Color.BLACK)
	l.add_theme_constant_override("outline_size", 4)
	parent.add_child(l)
	return l


func _set_hearts(current: int, maximum: int) -> void:
	for c in hearts_box.get_children():
		c.queue_free()
	for i in maximum:
		var h := TextureRect.new()
		h.texture = _tex("heart" if i < current else "heart_empty")
		h.custom_minimum_size = Vector2(16, 16)
		hearts_box.add_child(h)


func _show_msg(text: String, secs := 0.0) -> void:
	msg_id += 1
	var my := msg_id
	msg.text = text
	msg.show()
	if secs > 0.0:
		await get_tree().create_timer(secs).timeout
		if my == msg_id:
			msg.hide()


func _fmt(t: float) -> String:
	return "%d:%05.2f" % [int(t / 60.0), fmod(t, 60.0)]
