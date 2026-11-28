extends CanvasLayer
# Game Over: the drone is lost. A sad jingle plays, then a faint loop; after ~3 s a button offers
# to reload the last save. The screen fades to black, the world reloads, and fades back in.
static var back := false  # set while reloading, so the new world fades in from black
@onready var w = get_parent()
var dim: ColorRect; var black: ColorRect; var title: Label; var btn: Button
var returned := false  # this world was loaded from the Game Over button
var jingle: AudioStreamPlayer; var loop: AudioStreamPlayer

func _ready():
	layer = 50
	dim = ColorRect.new(); dim.color = Color(0.08, 0.02, 0.02, 0.0); dim.set_anchors_preset(Control.PRESET_FULL_RECT); dim.mouse_filter = Control.MOUSE_FILTER_IGNORE; add_child(dim)
	var v := VBoxContainer.new(); v.set_anchors_preset(Control.PRESET_FULL_RECT); v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 48); v.mouse_filter = Control.MOUSE_FILTER_IGNORE; add_child(v)
	title = Label.new(); title.text = "GAME OVER"; title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 72); title.add_theme_color_override("font_color", Color(0.95, 0.4, 0.3))
	title.add_theme_color_override("font_outline_color", Color.BLACK); title.add_theme_constant_override("outline_size", 12); v.add_child(title)
	btn = w.menu._button("Play Again From Last Save", v, Vector2(480, 84)); btn.add_theme_font_size_override("font_size", 28)
	btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER; btn.pressed.connect(_again)
	title.modulate.a = 0.0; btn.modulate.a = 0.0; btn.hide()
	black = ColorRect.new(); black.color = Color.BLACK; black.set_anchors_preset(Control.PRESET_FULL_RECT); black.mouse_filter = Control.MOUSE_FILTER_IGNORE; add_child(black)
	black.modulate.a = 0.0
	if back:  # just reloaded: fade in from black
		back = false; returned = true; black.modulate.a = 1.0; create_tween().tween_property(black, "modulate:a", 0.0, 1.5)

func start():
	w.state = "over"; Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var p = w.get_node("Player"); p.hull = 0.0; p.hide(); p.hum.stop(); w.banner.hide(); p.beam.hide(); p.velocity = Vector3.ZERO
	p.set_physics_process(false); p.set_process_unhandled_input(false)
	var tw := create_tween().set_parallel()
	for m in w.mus: tw.tween_property(m, "volume_db", -60.0, 1.5)  # the world music fades away
	tw.tween_property(dim, "color:a", 0.7, 1.5); tw.tween_property(title, "modulate:a", 1.0, 1.5).set_delay(0.5)
	tw.chain().tween_callback(func(): for m in w.mus: m.stop())
	jingle = _player("gameover", -4.0, false); jingle.play()
	jingle.finished.connect(func():  # then the faint loop drifts in
		loop.play(); create_tween().tween_property(loop, "volume_db", -14.0, 4.0))
	loop = _player("sad", -40.0, true)
	get_tree().create_timer(3.0).timeout.connect(func():
		btn.show(); create_tween().tween_property(btn, "modulate:a", 1.0, 1.0))

func _player(k: String, db: float, looping: bool) -> AudioStreamPlayer:
	var a := AudioStreamPlayer.new(); var s: AudioStreamOggVorbis = load("res://sfx/%s.ogg" % k); s.loop = looping
	a.stream = s; a.volume_db = db; a.bus = "Music"; add_child(a); return a

func _again():
	btn.disabled = true
	var tw := create_tween().set_parallel(); tw.tween_property(black, "modulate:a", 1.0, 1.5)
	for a in [jingle, loop]: tw.tween_property(a, "volume_db", -60.0, 1.5)
	tw.chain().tween_callback(func(): back = true; get_tree().reload_current_scene())
