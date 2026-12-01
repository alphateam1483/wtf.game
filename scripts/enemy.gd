extends CharacterBody2D

signal defeated

var kind := "slime"        # slime, soldier, captain, boss
var speed := 30.0
var health := 1
var dmg := 1
var chase := 0.0           # 0 = never chases
var can_stomp := true
var faces_right := true
var flip_sprite := true
var dir := -1
var dead := false
var body_w := 12.0
var body_h := 10.0
var hurt_t := 0.0
var player: Node2D
var gravity: float = ProjectSettings.get_setting("physics/2d/default_gravity")

var sprite: Node2D
var floor_ray: RayCast2D
var hitbox: Area2D


func _ready() -> void:
	add_to_group("enemy")
	collision_layer = 4
	collision_mask = 1

	match kind:
		"slime":
			var sf := SpriteFrames.new()
			sf.remove_animation("default")
			sf.add_animation("move")
			sf.set_animation_speed("move", 4.0)
			for i in 2:
				sf.add_frame("move", load("res://assets/tiles/slime_green_%d.png" % i))
			var a := AnimatedSprite2D.new()
			a.sprite_frames = sf
			a.play("move")
			sprite = a
			body_w = 12.0
			body_h = 10.0
			sprite.position = Vector2(0, -8)
		"soldier":
			_setup_big("soldier", 0.4, 3, 45.0, 2, 130.0, false)
		"captain":
			_setup_big("captain", 0.4, 4, 55.0, 2, 150.0, false)
		"boss":
			_setup_big("boss", 0.5, 12, 35.0, 2, 260.0, false)
			can_stomp = false
			flip_sprite = false
	add_child(sprite)

	var cs := CollisionShape2D.new()
	var r := RectangleShape2D.new()
	r.size = Vector2(body_w, body_h)
	cs.shape = r
	cs.position = Vector2(0, -body_h / 2.0)
	add_child(cs)

	floor_ray = RayCast2D.new()
	floor_ray.target_position = Vector2(0, 14)
	floor_ray.collision_mask = 1
	floor_ray.position = Vector2(0, -2)
	add_child(floor_ray)

	hitbox = Area2D.new()
	hitbox.collision_layer = 0
	hitbox.collision_mask = 2
	var hs := CollisionShape2D.new()
	var hr := RectangleShape2D.new()
	hr.size = Vector2(body_w + 4.0, body_h + 2.0)
	hs.shape = hr
	hs.position = Vector2(0, -body_h / 2.0)
	hitbox.add_child(hs)
	add_child(hitbox)
	_face()


func _setup_big(file: String, s: float, hp: int, spd: float, damage: int, chase_range: float, right: bool) -> void:
	var tex: Texture2D = load("res://assets/enemies/%s.png" % file)
	var sp := Sprite2D.new()
	sp.texture = tex
	sp.scale = Vector2(s, s)
	var size := tex.get_size() * s
	sp.position = Vector2(0, -size.y / 2.0)
	sprite = sp
	body_w = maxf(size.x * 0.55, 10.0)
	body_h = size.y
	health = hp
	speed = spd
	dmg = damage
	chase = chase_range
	faces_right = right


func _physics_process(delta: float) -> void:
	if dead:
		return
	if global_position.y > 500.0:
		queue_free()
		return
	if not is_on_floor():
		velocity.y += gravity * delta
	hurt_t = maxf(hurt_t - delta, 0.0)

	var spd := speed
	var chasing := false
	if chase > 0.0:
		if player == null:
			player = get_tree().get_first_node_in_group("player")
		if player and not player.dead \
				and absf(player.global_position.x - global_position.x) < chase \
				and absf(player.global_position.y - global_position.y) < 60.0:
			dir = 1 if player.global_position.x > global_position.x else -1
			spd = speed * 1.5
			chasing = true

	floor_ray.position.x = dir * (body_w / 2.0 + 3.0)
	var blocked := is_on_wall() or (is_on_floor() and not floor_ray.is_colliding())
	if blocked:
		if chasing:
			spd = 0.0
		else:
			dir = -dir

	if hurt_t > 0.0:
		velocity.x = move_toward(velocity.x, 0.0, 400.0 * delta)
	else:
		velocity.x = dir * spd
	move_and_slide()
	_face()

	for b in hitbox.get_overlapping_bodies():
		if b.is_in_group("player") and not b.dead:
			_contact(b)


func _face() -> void:
	if flip_sprite:
		var s := dir if faces_right else -dir
		sprite.set("flip_h", s < 0)


func _contact(b: Node) -> void:
	var stomped: bool = can_stomp and b.velocity.y > 0.0 \
			and b.global_position.y < global_position.y - body_h * 0.5
	if stomped:
		take_damage(1, 0)
		b.velocity.y = -230.0
	else:
		b.take_damage(dmg, dir)


func take_damage(amount: int, from_dir: int = 0) -> void:
	if dead:
		return
	health -= amount
	Audio.play_sfx("enemy_hit")
	hurt_t = 0.2
	velocity.x = from_dir * 90.0
	sprite.modulate = Color(1.0, 0.4, 0.4)
	create_tween().tween_property(sprite, "modulate", Color.WHITE, 0.15)
	if health <= 0:
		die()


func die() -> void:
	dead = true
	remove_from_group("enemy")
	hitbox.set_deferred("monitoring", false)
	collision_layer = 0
	Audio.play_sfx("boom")
	defeated.emit()
	var tw := create_tween()
	tw.tween_property(sprite, "modulate:a", 0.0, 0.3)
	tw.tween_callback(queue_free)
