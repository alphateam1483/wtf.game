extends Node

var sounds := {}
var music_player := AudioStreamPlayer.new()


func _ready() -> void:
	for n in ["jump", "coin", "slash", "enemy_hit", "hurt", "die", "boom", "win", "lose", "power", "block"]:
		sounds[n] = load("res://assets/sfx/%s.wav" % n)
	add_child(music_player)
	music_player.finished.connect(music_player.play)  # loop


func play_sfx(sound_name: String) -> void:
	if not sounds.has(sound_name):
		return
	var p := AudioStreamPlayer.new()
	p.stream = sounds[sound_name]
	add_child(p)
	p.finished.connect(p.queue_free)
	p.play()


func play_music() -> void:
	if music_player.playing:
		return
	music_player.stream = load("res://assets/music/level.wav")
	music_player.volume_db = -8.0
	music_player.play()
