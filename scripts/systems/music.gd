class_name Music
extends Node
## Background music. A peaceful 3-minute loop plays everywhere (title, menus, play); a windy theme
## crossfades in as the drone climbs. Both keep running so each picks up where it was.

const HIGH := [26.0, 38.0]  # the high-altitude theme fades in between these heights
const FADE_TIME := 4.0

var players := []  # [main theme, high-altitude theme]
var high := 0.0    # 0 = main theme, 1 = high theme

@onready var w: World = get_parent()


func _ready() -> void:
	for k in ["music", "wind"]:
		var mp := AudioStreamPlayer.new(); var ms: AudioStreamOggVorbis = load("res://assets/audio/%s.ogg" % k); ms.loop = true
		mp.stream = ms; mp.bus = "Music"; add_child(mp); mp.play(); players.append(mp)


func _process(d: float) -> void:
	if w.state != "over": update(d)


## Crossfades by the drone's height. snap jumps straight to the right mix.
func update(d: float, snap := false) -> void:
	var target := smoothstep(HIGH[0], HIGH[1], w.player.global_position.y)
	high = target if snap else move_toward(high, target, d / FADE_TIME)
	players[0].volume_db = linear_to_db(maxf(0.001, cos(high * PI / 2))) - 9.0
	players[1].volume_db = linear_to_db(maxf(0.001, sin(high * PI / 2))) - 6.0


func _stop_all() -> void:
	for m in players: m.stop()


## Fades both themes out (Game Over).
func fade_out(secs: float) -> void:
	var tw := create_tween().set_parallel()
	for m in players: tw.tween_property(m, "volume_db", -60.0, secs)
	tw.chain().tween_callback(_stop_all)


## Starts both themes again after a respawn.
func restart() -> void:
	for m in players: m.play()
	update(0.0, true)
