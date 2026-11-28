class_name GameOver
extends CanvasLayer
## Game Over: the drone is lost. A sad jingle plays, then a faint loop; after ~3 s a button offers
## a respawn. The screen fades to black, the drone is rebuilt at the Charging Port with half of each
## carried material dropped in a lost-cargo crate where it crashed (Loot.drop_cargo, gone after 5 min).
## Everything stored, crafted and placed is kept. Then the screen fades back in.

const KEEP := 0.5         # share of each carried material kept on respawn (rounded up)
const SHIELD := 3.0       # seconds the respawned drone can't be hurt

var dim: ColorRect
var black: ColorRect
var title: Label
var btn: Button
var jingle: AudioStreamPlayer
var loop: AudioStreamPlayer

@onready var w: World = get_parent()

func _ready():
	layer = 50
	dim = ColorRect.new(); dim.color = Color(0.08, 0.02, 0.02, 0.0); dim.set_anchors_preset(Control.PRESET_FULL_RECT); dim.mouse_filter = Control.MOUSE_FILTER_IGNORE; add_child(dim)
	var v := VBoxContainer.new(); v.set_anchors_preset(Control.PRESET_FULL_RECT); v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 48); v.mouse_filter = Control.MOUSE_FILTER_IGNORE; add_child(v)
	title = Label.new(); title.text = "GAME OVER"; title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 72); title.add_theme_color_override("font_color", Color(0.95, 0.4, 0.3))
	title.add_theme_color_override("font_outline_color", Color.BLACK); title.add_theme_constant_override("outline_size", 12); v.add_child(title)
	btn = w.ui.button("Respawn at Charging Port", v, Vector2(480, 84)); btn.add_theme_font_size_override("font_size", 28)
	btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER; btn.pressed.connect(_again)
	title.modulate.a = 0.0; btn.modulate.a = 0.0; btn.hide()
	black = ColorRect.new(); black.color = Color.BLACK; black.set_anchors_preset(Control.PRESET_FULL_RECT); black.mouse_filter = Control.MOUSE_FILTER_IGNORE; add_child(black)
	black.modulate.a = 0.0

func start():
	w.state = "over"; Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var p: Player = w.player; p.hull = 0.0; p.hide(); p.hum.stop(); p.touch_layer.hide(); w.hud.banner.hide(); p.beam.hide(); p.velocity = Vector3.ZERO
	p.set_physics_process(false); p.set_process_unhandled_input(false)
	w.music.fade_out(1.5)  # the world music fades away
	var tw := create_tween().set_parallel()
	tw.tween_property(dim, "color:a", 0.7, 1.5); tw.tween_property(title, "modulate:a", 1.0, 1.5).set_delay(0.5)
	jingle = _player("gameover", -4.0, false); jingle.play()
	jingle.finished.connect(func():  # then the faint loop drifts in
		loop.play(); create_tween().tween_property(loop, "volume_db", -14.0, 4.0))
	loop = _player("sad", -40.0, true)
	get_tree().create_timer(3.0).timeout.connect(func():
		btn.show(); create_tween().tween_property(btn, "modulate:a", 1.0, 1.0))

func _player(k: String, db: float, looping: bool) -> AudioStreamPlayer:
	var a := AudioStreamPlayer.new(); var s: AudioStreamOggVorbis = load("res://assets/audio/%s.ogg" % k); s.loop = looping
	a.stream = s; a.volume_db = db; a.bus = "Music"; add_child(a); return a

func _again():
	btn.disabled = true
	var tw := create_tween().set_parallel(); tw.tween_property(black, "modulate:a", 1.0, 1.5)
	for a in [jingle, loop]: tw.tween_property(a, "volume_db", -60.0, 1.5)
	tw.chain().tween_callback(respawn)


## Rebuilds the drone at the Charging Port and takes half of each carried material.
func respawn() -> void:
	var inv: Inventory = w.inventory; var lost := []; var crate := {}
	var p: Player = w.player
	for k in inv.carried:
		var n: int = inv.carried[k] - ceili(inv.carried[k] * KEEP)
		if n > 0: inv.carried[k] -= n; crate[k] = n; lost.append("%d %s" % [n, inv.label(k)])
	if crate: w.loot.drop_cargo(p.global_position, crate)
	p.global_position = w.pad_pos + Vector3.UP * 1.2; p.velocity = Vector3.ZERO; p.push = Vector3.ZERO
	p.hull = p.max_hull; p.battery = p.max_battery; p.shield = SHIELD; p.cooldown = 0.3; p.firing = false; p.collecting = false
	p.show(); p.hum.play(); p.set_physics_process(true); p.set_process_unhandled_input(true)
	var d: ScrapDragon = w.enemies.dragon
	if is_instance_valid(d) and d.mode == "fight": d.mode = "leave"; d.leave_t = 0.0; d.dive = 0.0
	for a in [jingle, loop]: a.stop()
	dim.color.a = 0.0; title.modulate.a = 0.0; btn.modulate.a = 0.0; btn.hide(); btn.disabled = false
	w.music.restart(); w.save.write()
	var msg := "Rebuilt at the Charging Port" + ("\nDropped: " + ", ".join(lost) + "\nFind the crate where you crashed within 5 minutes" if lost else "")
	if w.touch:
		w.title.play(); w.hud.toast(msg, 4.0)
	else:  # the browser only locks the mouse after a click, so ask for one
		w.state = "start"; w.hud.banner.text = msg + "\n\nClick to continue"; w.hud.banner.show()
	create_tween().tween_property(black, "modulate:a", 0.0, 1.2)
