extends CharacterBody2D

signal health_changed(current: int, maximum: int)
signal died

const WALK := 90.0
const RUN := 140.0
const JUMP := -330.0
const HERO_FACES_RIGHT := true   # if the hero walks backwards, set this to false

var max_health := 5
var health := 5
var facing := 1
var attack_time := 0.0
var hurt_time := 0.0
var invuln := 0.0
var dead := false
var vy_before := 0.0
var coyote := 0.0
var power_kind := ""
var power_time := 0.0
var hit_list: Array = []
var gravity: float = ProjectSettings.get_setting("physics/2d/default_gravity")

var sprite: AnimatedSprite2D
var attack_area: Area2D
var camera: Camera2D


func _ready() -> void:
	add_to_group("player")
	collision_layer = 2
	collision_mask = 1

	var cs := CollisionShape2D.new()
	var cap := CapsuleShape2D.new()
	cap.radius = 5.0
	cap.height = 20.0
	cs.shape = cap
	cs.position = Vector2(0, -10)
	add_child(cs)

	sprite = AnimatedSprite2D.new()
	sprite.sprite_frames = _make_frames()
	sprite.position = Vector2(0, -16)
	add_child(sprite)
	sprite.play("idle")

	attack_area = Area2D.new()
	attack_area.collision_layer = 0
	attack_area.collision_mask = 4
	var acs := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = Vector2(24, 20)
	acs.shape = rect
	acs.position = Vector2(0, -10)
	attack_area.add_child(acs)
	add_child(attack_area)

	camera = Camera2D.new()
	camera.position_smoothing_enabled = true
	camera.position_smoothing_speed = 8.0
	add_child(camera)

	health = max_health


func _make_frames() -> SpriteFrames:
	var sf := SpriteFrames.new()
	sf.remove_animation("default")
	var sheet: Texture2D = load("res://assets/hero.png")
	# name: [row, number of frames, fps, loop]
	var defs := {
		"idle": [0, 1, 1.0, true],
		"walk": [0, 4, 8.0, true],
		"run": [1, 4, 12.0, true],
		"jump": [2, 4, 8.0, false],
		"hit": [3, 3, 10.0, false],
		"slash": [4, 4, 14.0, false],
		"die": [5, 4, 6.0, false],
	}
	for n in defs:
		var d: Array = defs[n]
		sf.add_animation(n)
		sf.set_animation_speed(n, d[2])
		sf.set_animation_loop(n, d[3])
		for c in d[1]:
			var at := AtlasTexture.new()
			at.atlas = sheet
			at.region = Rect2(c * 32, d[0] * 32, 32, 32)
			sf.add_frame(n, at)
	return sf


func attack_damage() -> int:
	return 3 if power_kind == "shockwave" else 1


func _physics_process(delta: float) -> void:
	attack_time = maxf(attack_time - delta, 0.0)
	hurt_time = maxf(hurt_time - delta, 0.0)
	invuln = maxf(invuln - delta, 0.0)
	if power_time > 0.0:
		power_time -= delta
		if power_time <= 0.0:
			power_kind = ""

	if global_position.y > 400.0 and not dead:
		take_damage(99)

	if not is_on_floor():
		velocity.y += gravity * delta

	if dead:
		velocity.x = move_toward(velocity.x, 0.0, 500.0 * delta)
		move_and_slide()
		_update_look()
		return

	var dir := Input.get_axis("left", "right")
	var speed := (RUN if Input.is_action_pressed("run") else WALK)
	if power_kind == "speed":
		speed *= 1.5

	if hurt_time > 0.0:
		velocity.x = move_toward(velocity.x, 0.0, 300.0 * delta)
	else:
		velocity.x = dir * speed
		if dir != 0.0:
			facing = 1 if dir > 0.0 else -1

	if is_on_floor():
		coyote = 0.1
	else:
		coyote -= delta

	if Input.is_action_just_pressed("jump") and coyote > 0.0 and hurt_time <= 0.0:
		velocity.y = JUMP
		coyote = 0.0
		Audio.play_sfx("jump")
	if Input.is_action_just_released("jump") and velocity.y < -100.0:
		velocity.y *= 0.5

	if Input.is_action_just_pressed("attack") and attack_time <= 0.0 and hurt_time <= 0.0:
		attack_time = 0.3
		hit_list.clear()
		attack_area.position.x = 14.0 * facing
		sprite.stop()
		sprite.play("slash")
		Audio.play_sfx("slash")

	vy_before = velocity.y
	move_and_slide()

	if attack_time > 0.0:
		for b in attack_area.get_overlapping_bodies():
			if b.has_method("take_damage") and not hit_list.has(b):
				hit_list.append(b)
				b.take_damage(attack_damage(), facing)

	_update_animation(dir, Input.is_action_pressed("run"))
	_update_look()


func _update_animation(dir: float, running: bool) -> void:
	if hurt_time > 0.0:
		sprite.play("hit")
	elif attack_time > 0.0:
		pass  # slash is already playing
	elif not is_on_floor():
		sprite.play("jump")
	elif dir != 0.0:
		sprite.play("run" if running else "walk")
	else:
		sprite.play("idle")


func _update_look() -> void:
	sprite.flip_h = (facing < 0) if HERO_FACES_RIGHT else (facing > 0)
	var tint := Color.WHITE
	match power_kind:
		"speed":
			tint = Color(0.6, 1.0, 0.6)
		"shield":
			tint = Color(1.0, 0.9, 0.4)
		"shockwave":
			tint = Color(1.0, 0.6, 0.6)
	if invuln > 0.0 and not dead and int(invuln * 20.0) % 2 == 0:
		tint.a = 0.35
	sprite.modulate = tint


func take_damage(amount: int, _from_dir: int = 0) -> void:
	if dead:
		return
	if amount < 99 and (invuln > 0.0 or power_kind == "shield"):
		return
	health = maxi(health - amount, 0)
	health_changed.emit(health, max_health)
	if health == 0:
		die()
		return
	Audio.play_sfx("hurt")
	hurt_time = 0.35
	invuln = 1.0
	attack_time = 0.0
	velocity = Vector2(-facing * 110.0, -170.0)


func die() -> void:
	if dead:
		return
	dead = true
	health = 0
	health_changed.emit(health, max_health)
	sprite.play("die")
	Audio.play_sfx("die")
	velocity = Vector2(0, -150)
	died.emit()


func activate(kind: String) -> void:
	power_kind = kind
	power_time = 8.0
	if kind == "shockwave":
		for e in get_tree().get_nodes_in_group("enemy"):
			if global_position.distance_to(e.global_position) < 200.0:
				e.take_damage(3, facing)


func power_text() -> String:
	if power_kind == "":
		return ""
	var names := {"shockwave": "SHOCKWAVE (3x damage)", "shield": "SHIELD (no damage)", "speed": "SPEED BOOST"}
	return "%s  %d s" % [names[power_kind], ceili(power_time)]
