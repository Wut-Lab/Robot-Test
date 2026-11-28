class_name DayNight
extends Node
## The day and night cycle. t runs 0..1 over one DAY_LENGTH (0 = midnight, 0.5 = noon) while playing,
## and is saved. The sun (by night the moon, a faint blue light from the other side) swings across the
## sky; the sky, fog, ambient light and clouds shift colour, stars fade in, and the drone's headlight
## and the Charging Port's lamp switch on. Nights bring more enemies (EnemySpawner reads `night`).

const DAY_LENGTH := 600.0   # seconds for a full day: about 7 minutes of daylight, 3 of night
const START := 0.3          # a new world starts in the morning
const TILT := 0.45          # how far the sun's path leans south (radians)
const DAY_TOP := Color(0.3, 0.55, 0.9)
const DAY_HORIZON := Color(0.72, 0.84, 0.95)
const NIGHT_TOP := Color(0.015, 0.025, 0.07)
const NIGHT_HORIZON := Color(0.06, 0.08, 0.16)
const DUSK := Color(1.0, 0.5, 0.28)
const SUN_COLOR := Color(1, 0.95, 0.86)
const MOON_COLOR := Color(0.6, 0.7, 1.0)

var t := START
var night := false
var dark := 0.0             # 0 in daylight .. 1 at full night (lights and stars follow it)
var sun: DirectionalLight3D
var env: Environment
var sky: ProceduralSkyMaterial
var stars: MultiMeshInstance3D
var star_mat: StandardMaterial3D

@onready var w: World = get_parent()


func _ready() -> void:
	sun = w.get_node("Sun"); env = (w.get_node("Env") as WorldEnvironment).environment
	sky = env.sky.sky_material
	_make_stars()
	update(0.0)


## The stars: one multimesh of small quads on a far dome that follows the camera (one draw call).
func _make_stars() -> void:
	var rng := RandomNumberGenerator.new(); rng.seed = 7
	var q := QuadMesh.new(); q.size = Vector2(0.8, 0.8)
	var mm := MultiMesh.new(); mm.transform_format = MultiMesh.TRANSFORM_3D; mm.mesh = q; mm.instance_count = 420
	for i in mm.instance_count:
		var dir := Vector3(rng.randf_range(-1, 1), rng.randf_range(0.08, 1), rng.randf_range(-1, 1)).normalized()
		var pos := dir * 380.0
		var b := Basis.looking_at(-dir, Vector3.UP if absf(dir.y) < 0.99 else Vector3.FORWARD).scaled(Vector3.ONE * rng.randf_range(0.5, 1.3))
		mm.set_instance_transform(i, Transform3D(b, pos))
	star_mat = StandardMaterial3D.new(); star_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	star_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; star_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	star_mat.disable_fog = true; star_mat.albedo_color = Color(1, 1, 1, 0)
	stars = MultiMeshInstance3D.new(); stars.multimesh = mm; stars.material_override = star_mat
	stars.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; stars.top_level = true; add_child(stars)


func _process(d: float) -> void:
	update(d / DAY_LENGTH if w.state == "playing" else 0.0)
	var cam := get_viewport().get_camera_3d()
	if cam: stars.global_position = cam.global_position


## Advances the clock by dt (a fraction of a day) and sets the light, sky and lamps to match.
func update(dt: float) -> void:
	t = fmod(t + dt, 1.0)
	var a := TAU * t
	var e := -cos(a)                                     # sun height: -1 midnight .. 1 noon
	var sdir := Vector3(sin(a), e, 0).rotated(Vector3.RIGHT, TILT).normalized()  # towards the sun
	var day := smoothstep(-0.25, 0.3, e)                 # sky brightness
	dark = 1.0 - smoothstep(-0.3, 0.05, e)
	var warm := exp(-pow(e / 0.2, 2.0))                  # orange near sunrise and sunset
	var was := night; night = e < -0.12
	if night != was and dt > 0.0:
		w.hud.toast("Night falls: more machines are about" if night else "Dawn breaks", 4.0)
		w.fx.sfx("dusk" if night else "dawn", null, -6)
	# one light: the sun by day, the moon (opposite side) by night; it fades out at the horizon, so the swap is hidden
	var up := e >= 0.0
	var ldir := sdir if up else -sdir
	sun.global_transform = Transform3D(Basis.looking_at(-ldir, Vector3.UP if absf(ldir.y) < 0.99 else Vector3.FORWARD), Vector3(0, 10, 0))
	sun.light_energy = smoothstep(0.0, 0.25, e) * 1.0 if up else smoothstep(0.0, -0.3, e) * 0.28
	sun.light_color = SUN_COLOR.lerp(DUSK, warm * 0.7) if up else MOON_COLOR
	var top := NIGHT_TOP.lerp(DAY_TOP, day)
	var hor := NIGHT_HORIZON.lerp(DAY_HORIZON, day).lerp(DUSK, warm * 0.55)
	sky.sky_top_color = top; sky.sky_horizon_color = hor; sky.ground_horizon_color = hor
	sky.ground_bottom_color = Color(0.35, 0.42, 0.35).lerp(Color(0.03, 0.04, 0.06), 1.0 - day)
	env.fog_light_color = hor
	# the sky's ambient light isn't refreshed every frame on the web renderer, so by night it hands over to a flat colour
	env.ambient_light_sky_contribution = 0.75 * day
	env.ambient_light_energy = lerpf(0.5, 0.85, day)
	env.ambient_light_color = Color(0.7, 0.75, 0.8).lerp(Color(0.2, 0.25, 0.4), 1.0 - day)
	star_mat.albedo_color.a = dark * 0.9
	stars.visible = dark > 0.01
	var cm: StandardMaterial3D = w.clouds.material_override
	cm.albedo_color = Color.WHITE.lerp(Color(0.12, 0.14, 0.22), 1.0 - day).lerp(Color(1, 0.7, 0.55), warm * 0.5 * day)
	w.player.set_lamp(dark)
	w.base.set_lamp(dark)


## Hours and minutes for the HUD, e.g. "18:40".
func clock() -> String:
	var m := int(t * 1440.0)
	return "%02d:%02d" % [m / 60, m % 60]
