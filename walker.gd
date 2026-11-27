extends CharacterBody3D
var anim: AnimationPlayer
var goal := Vector3.ZERO
var wait := 0.0
var step_t := 0.0
var rng := RandomNumberGenerator.new()
@onready var model: Node3D = $Model
func _ready():
	rng.randomize()
	anim = model.find_children("*", "AnimationPlayer", true, false)[0]
	anim.get_animation(anim.get_animation_list()[0]).loop_mode = Animation.LOOP_LINEAR
	_pick()
func _pick():
	var a := rng.randf() * TAU; var r := rng.randf_range(3, 25)
	goal = Vector3(cos(a) * r, 0, sin(a) * r)
func _physics_process(d):
	if not is_on_floor(): velocity.y -= 20 * d
	else: velocity.y = 0
	var to := goal - global_position; to.y = 0
	if wait > 0:
		wait -= d; velocity.x = 0; velocity.z = 0; anim.pause()
		if wait <= 0: _pick()
	elif to.length() < 0.5:
		wait = rng.randf_range(1, 3)
	else:
		var dir := to.normalized()
		velocity.x = dir.x * 1.6; velocity.z = dir.z * 1.6
		model.rotation.y = lerp_angle(model.rotation.y, atan2(dir.x, dir.z), 5 * d)
		if not anim.is_playing(): anim.play(anim.get_animation_list()[0])
		step_t -= d
		if step_t <= 0: step_t = 0.45; get_parent().sfx("step", global_position, -10)
	move_and_slide()
	if get_slide_collision_count() > 0 and is_on_wall(): _pick()
