class_name SaveSystem
extends Node
## Five save slots in user:// (IndexedDB on the web). A save keeps the world's seeds, not the terrain,
## so the same world regrows on load; then it lists what changed: resources taken, pieces built, etc.
const SLOTS := 5
const NEAR := 80.0  # enemies within this many metres of the drone are saved
static var slot := -1  # slot being played; -1 on the title screen
var t := 0.0
@onready var w: World = get_parent()

static func path(i: int) -> String: return "user://save_%d.json" % i
static func peek(i: int) -> Dictionary:
	if i < 0 or not FileAccess.file_exists(path(i)): return {}
	var d = JSON.parse_string(FileAccess.get_file_as_string(path(i)))
	return d if d is Dictionary else {}
static func erase(i: int): DirAccess.remove_absolute(path(i))

## Two lines for the save list: what is in the slot, then when it was saved.
static func summary(i: int) -> String:
	var d := peek(i)
	if d.is_empty(): return "Slot %d   -   empty\nStart a new world here" % (i + 1)
	return "Slot %d   -   %d min played, %d built\nSaved %s" % [i + 1, int(d.time / 60), d.built.size(), when(d)]


## "Nov 28, 14:03" in local time.
static func when(d: Dictionary) -> String:
	var tz: int = Time.get_time_zone_from_system().bias * 60
	var dt := Time.get_datetime_dict_from_unix_time(int(d.get("saved", 0)) + tz)
	var mon: String = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"][dt.month - 1]
	return "%s %d, %02d:%02d" % [mon, dt.day, dt.hour, dt.minute]


## The most recently saved slot, or -1 if there are no saves.
static func latest() -> int:
	var best := -1; var at := -1.0
	for i in SLOTS:
		var d := peek(i)
		if not d.is_empty() and float(d.get("saved", 0)) > at: best = i; at = float(d.get("saved", 0))
	return best


static func first_empty() -> int:
	for i in SLOTS:
		if peek(i).is_empty(): return i
	return -1

func write(quiet := true):
	if slot < 0: return
	var p: Player = w.player
	var built := []
	for b in get_tree().get_nodes_in_group("built"):
		if b.is_queued_for_deletion(): continue
		var hp = b.get_meta("ctl").hp if b.has_meta("ctl") else -1
		built.append([b.get_meta("kind"), b.position.x, b.position.y, b.position.z, b.basis.get_euler().y, hp])
	var balloons := []
	for b in get_tree().get_nodes_in_group("target"): balloons.append([b.position.x, b.get_meta("base_y"), b.position.z])
	# enemies near the drone are kept, so saving and loading can't be used to shake them off
	var enemies := []
	for e in get_tree().get_nodes_in_group("enemy"):
		if e.kind == "dragon": continue  # a flyby isn't saved; its timer is
		if e.global_position.distance_to(p.global_position) < NEAR: enemies.append([e.position.x, e.position.y, e.position.z, e.hp, e.kind])
	var d := {"v": 1, "enemies": enemies, "enemy_t": w.enemies.timer, "dragon_t": w.enemies.dragon_t, "seeds": w.seeds, "saved": int(Time.get_unix_time_from_system()), "time": w.play_time,
		"player": [p.global_position.x, p.global_position.y, p.global_position.z, p.look_yaw, p.look_pitch, p.battery, p.hull],
		"inv": w.inventory.carried, "bank": w.inventory.stored, "kit": w.craft.kit, "qbar": w.qbar.ids, "taken": w.taken, "built": built, "balloons": balloons, "loot": w.loot.snapshot(), "piles": w.piles.snapshot(), "pile_t": w.piles.timer, "day_t": w.daynight.t}
	var f := FileAccess.open(path(slot), FileAccess.WRITE)
	if f == null: w.hud.toast("Couldn't save!", 2.0); return
	f.store_string(JSON.stringify(d)); f.close()
	if not quiet: w.hud.toast("Game saved", 1.5)

func apply(d: Dictionary):
	if d.is_empty(): return
	var p: Player = w.player; var pl: Array = d.player
	p.global_position = Vector3(pl[0], pl[1], pl[2]); p.look_yaw = pl[3]; p.look_pitch = pl[4]; p.battery = pl[5]; p.hull = pl[6]
	for k in d.inv: w.inventory.carried[k] = int(d.inv[k])
	for k in d.bank: w.inventory.stored[k] = int(d.bank[k])
	for k in d.kit: if w.craft.kit.has(k): w.craft.kit[k] = int(d.kit[k])
	for i in d.qbar.size(): w.qbar.ids[i] = d.qbar[i]
	w.play_time = d.time; w.enemies.timer = d.get("enemy_t", w.enemies.timer); w.enemies.dragon_t = d.get("dragon_t", w.enemies.dragon_t)
	w.daynight.t = d.get("day_t", DayNight.START); w.daynight.update(0.0)
	for e in d.get("enemies", []):
		var en := w.enemies.spawn(Vector3(e[0], e[1], e[2]), e[4] if e.size() > 4 else "scav")
		if en: en.hp = e[3]
	for l in d.get("loot", []):
		if l.size() > 5: w.loot.drop_cargo(Vector3(l[1], l[2], l[3]), l[5], l[4]); continue
		w.loot.drop(Vector3(l[1], l[2], l[3]), l[0], 1, false, l[4] if l.size() > 4 else 0.0)
	var gone := {}
	for r in d.taken: gone[int(r)] = true; w.taken.append(int(r))
	for b in get_tree().get_nodes_in_group("res"):
		if gone.has(b.get_meta("rid")):
			var xf: Transform3D = b.get_meta("xf")
			b.get_meta("mm").set_instance_transform(b.get_meta("idx"), Transform3D(Basis().scaled(Vector3.ONE * 0.001), xf.origin))
			b.remove_from_group("res"); b.queue_free()
	for e in d.built:
		var body: Node3D = w.craft.spawn_piece(e[0], Transform3D(Basis(Vector3.UP, e[4]), Vector3(e[1], e[2], e[3])))
		if e[5] >= 0 and body.has_meta("ctl"): body.get_meta("ctl").hp = e[5]

func _process(d):
	if slot < 0 or w.state != "playing": return
	t += d
	if t > 60.0: t = 0.0; write()  # autosave every minute of play
