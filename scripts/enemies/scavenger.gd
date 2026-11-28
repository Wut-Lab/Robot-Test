class_name Scavenger
extends Enemy
## Scavenger: a rusty flying drone. It wanders, then circles the nearest of the player or a defense
## at about 9 m and fires slow red bolts. Weak: 2 hits. Drops 1-2 scrap.

const ENGAGE_RANGE := 32.0
const FIRE_RANGE := 26.0
const BOLT_DAMAGE := 6.0

var cd := 2.5          # time until the next shot
var goal := Vector3.ZERO


func _init() -> void:
	kind = "scav"; label = "SCAVENGER"; hp = 2.0
	loot_id = "scrap"; loot_min = 1; loot_max = 2; glow_color = Color(1, 0.15, 0.08)


func _setup() -> void:
	goal = wander_goal(20)
	w.fx.loop("thruster", self, -17.0, 30.0).pitch_scale = randf_range(0.9, 1.1)  # each one hums a little differently


func _think(d: float) -> void:
	var tg := pick_target(self, w); var p: Node3D = tg[0]; var aim_at: Vector3 = tg[1]
	var to_p := p.global_position - global_position
	var dest: Vector3; var face := to_p
	if to_p.length() < ENGAGE_RANGE:
		# circle the target at about 9 m, weaving side to side, and shoot now and then
		var flat := Vector3(to_p.x, 0, to_p.z).normalized()
		dest = p.global_position - flat * 9.0 + flat.cross(Vector3.UP) * sin(t * 0.7) * 5.0 + Vector3.UP * 2.5
		cd -= d
		if cd <= 0 and to_p.length() < FIRE_RANGE:
			cd = randf_range(2.2, 3.2)
			var eye: Vector3 = model.global_position + model.global_basis.z * 0.7
			w.combat.bolt(eye, aim_at - eye, 20.0, BOLT_DAMAGE, true, get_rid(), Color(1, 0.15, 0.1))
			w.fx.sfx("shoot", global_position, -12)
	else:
		if Vector2(goal.x - global_position.x, goal.z - global_position.z).length() < 2.0: goal = wander_goal(20)
		dest = goal; dest.y = w.terrain.height(goal.x, goal.z) + 6.0; face = velocity
	dest.y = maxf(dest.y, w.terrain.height(global_position.x, global_position.z) + 2.5)
	velocity = (dest - global_position).limit_length(1.0) * 3.5
	move_and_slide()
	if Vector2(face.x, face.z).length() > 0.1: model.rotation.y = lerp_angle(model.rotation.y, atan2(face.x, face.z), 4.0 * d)
	model.position.y = sin(t * 3.0) * 0.15
