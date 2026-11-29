class_name Music
extends Node
## Background music. A peaceful 3-minute loop plays everywhere (title, menus, play); a windy theme
## crossfades in as the drone climbs. Each has a night version (2-minute loops in B minor) that fades
## in as night falls (DayNight.dark). All four keep running so each picks up where it was.

const HIGH := [26.0, 38.0]  # the high-altitude theme fades in between these heights
const FADE_TIME := 4.0
const NIGHT_FADE := 8.0    # seconds for the night themes to follow the sky
const BASE_DB := [-9.0, -6.0, -6.5, -4.0]  # main, high, night, night high

var players := []  # [main theme, high-altitude theme, night theme, night high theme]
var high := 0.0    # 0 = main theme, 1 = high theme
var night := 0.0   # 0 = day themes, 1 = night themes
var ambience: AudioStreamPlayer  # birdsong and a breeze by day, near the ground (Effects bus)

@onready var w: World = get_parent()


func _ready() -> void:
	for k in ["music", "wind", "night", "night_high"]:
		var mp := AudioStreamPlayer.new(); var ms: AudioStreamOggVorbis = load("res://assets/audio/%s.ogg" % k); ms.loop = true
		mp.stream = ms; mp.bus = "Music"; add_child(mp); mp.play(); players.append(mp)
	ambience = AudioStreamPlayer.new(); var am: AudioStreamOggVorbis = load("res://assets/audio/ambient_day.ogg"); am.loop = true
	ambience.stream = am; ambience.bus = "Effects"; ambience.volume_db = -60.0; add_child(ambience); ambience.play()


## Browsers keep audio locked until the first tap or key. On the web, start the music again on that
## first press so tracks queued before the unlock are not lost.
func _input(e: InputEvent) -> void:
	if not (e is InputEventScreenTouch or e is InputEventMouseButton or e is InputEventKey) or not e.pressed: return
	set_process_input(false)
	if OS.has_feature("web") and w.state != "over": _kick.call_deferred()


func _process(d: float) -> void:
	if w.state != "over": update(d)


## Crossfades by the drone's height and the time of day. snap jumps straight to the right mix.
func update(d: float, snap := false) -> void:
	var target := smoothstep(HIGH[0], HIGH[1], w.player.global_position.y)
	high = target if snap else move_toward(high, target, d / FADE_TIME)
	var nt: float = w.daynight.dark if w.daynight else 0.0
	night = nt if snap else move_toward(night, nt, d / NIGHT_FADE)
	var hi := [cos(high * PI / 2), sin(high * PI / 2)]; var nf := [cos(night * PI / 2), sin(night * PI / 2)]
	for i in 4: players[i].volume_db = linear_to_db(maxf(0.001, hi[i % 2] * nf[i / 2])) + BASE_DB[i]
	ambience.volume_db = linear_to_db(maxf(0.001, (1.0 - night) * (1.0 - high))) - 14.0


func _stop_all() -> void:
	for m in players: m.stop()
	ambience.stop()


## Fades both themes out (Game Over).
func fade_out(secs: float) -> void:
	var tw := create_tween().set_parallel()
	for m in players + [ambience]: tw.tween_property(m, "volume_db", -60.0, secs)
	tw.chain().tween_callback(_stop_all)


## Starts both themes again after a respawn.
func restart() -> void:
	for m in players + [ambience]: m.play()
	update(0.0, true)


func _kick() -> void:
	if is_inside_tree(): restart()
