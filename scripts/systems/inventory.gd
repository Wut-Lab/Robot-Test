class_name Inventory
extends Node
## What the drone carries and what is stored at the base pad.
## Raw resources (wood, stone, ore, scrap, copper and the rare Dragon Core) live here; crafted items live in Crafting.kit, but both share
## the drone's SLOTS inventory slots, so stack and room maths covers both.

const SLOTS := 16
const RESOURCE_STACK := 25
const COLORS := {"wood": Color(0.85, 0.6, 0.3), "stone": Color(0.8, 0.8, 0.82), "ore": Color(1, 0.6, 0.15), "scrap": Color(0.6, 0.85, 1), "copper": Color(0.95, 0.5, 0.4), "core": Color(1, 0.5, 0.12)}
const USABLE := ["battery", "repair"]  # kit items you use up rather than place
const BATTERY_PACK_CHARGE := 20.0
const REPAIR_KIT_HULL := 20.0

var carried := {"wood": 0, "stone": 0, "ore": 0, "scrap": 0, "copper": 0, "core": 0}
var stored := {"wood": 0, "stone": 0, "ore": 0, "scrap": 0, "copper": 0, "core": 0}

@onready var w: World = get_parent()


func is_resource(id: String) -> bool: return carried.has(id)


## How many of id the drone holds (a resource or a crafted item).
func count(id: String) -> int: return carried[id] if is_resource(id) else w.craft.kit[id]


func label(id: String) -> String: return "Dragon Core" if id == "core" else id.capitalize()


func stack(id: String) -> int:
	if is_resource(id): return RESOURCE_STACK
	return 5 if id in ["battery", "repair", "turret", "port"] else 10


## [[id, n], ...] in inventory order, split into stacks.
func slots() -> Array:
	var out := []
	for id in carried.keys() + w.craft.kit.keys():
		var c := count(id)
		while c > 0:
			out.append([id, mini(c, stack(id))]); c -= stack(id)
	return out


## How many more of id fit: the space left in its last stack plus any free slots.
func room(id: String) -> int:
	var s := stack(id)
	return maxi(0, (s - count(id) % s) % s + (SLOTS - slots().size()) * s)


## Adds resources (as much as fits) and floats "+n wood" text at pos.
func add(give: Dictionary, pos: Vector3) -> void:
	var parts := []; var full := false
	for k in give:
		var n: int = mini(give[k], room(k))
		if n < give[k]: full = true
		if n <= 0: continue
		carried[k] += n; parts.append("+%d %s" % [n, label(k) if k == "core" else k])
	if full: w.hud.deny("Inventory full! Store resources at the pad", 2.5)
	w.fx.float_text(pos, "  ".join(parts), COLORS[give.keys()[0]])


## Adds one crafted item (picked up as loot).
func add_item(id: String, pos: Vector3) -> void:
	w.craft.kit[id] += 1
	w.fx.float_text(pos, "+1 " + w.craft.RECIPES[id].name, Color(0.3, 0.85, 1) if id == "battery" else Color(0.4, 1, 0.5))
	w.menu.refresh()


## Moves everything carried into base storage (on the pad).
func deposit() -> void:
	var any := false
	for k in carried:
		if carried[k] > 0:
			stored[k] += carried[k]; carried[k] = 0; any = true
	if any:
		w.fx.sfx("store", null, -8); w.hud.toast("Resources stored at base")


func use(id: String) -> void:
	if id == "battery": use_battery()
	elif id == "repair": use_repair()


func use_battery() -> void:
	var p: Player = w.player
	if w.craft.kit.battery <= 0: w.hud.deny("No battery packs. Craft one: %s" % w.craft.cost_text("battery"), 2.0); return
	if p.battery >= p.max_battery - 1: w.hud.deny("Battery already full", 1.5); return
	w.craft.kit.battery -= 1; p.battery = minf(p.max_battery, p.battery + BATTERY_PACK_CHARGE)
	w.fx.sfx("charge", null, -8); w.fx.float_text(p.global_position + Vector3.UP, "+%d battery" % BATTERY_PACK_CHARGE, Color(0.3, 0.85, 1))
	w.menu.refresh()


func use_repair() -> void:
	var p: Player = w.player
	if w.craft.kit.repair <= 0: w.hud.deny("No repair kits. Craft one: %s" % w.craft.cost_text("repair"), 2.0); return
	if p.hull >= p.max_hull - 0.5: w.hud.deny("Hull already fully repaired", 1.5); return
	w.craft.kit.repair -= 1; p.hull = minf(p.max_hull, p.hull + REPAIR_KIT_HULL)
	w.fx.sfx("repair", null, -6); w.fx.float_text(p.global_position + Vector3.UP, "+%d hull" % REPAIR_KIT_HULL, Color(0.4, 1, 0.5))
	w.fx.sparkle(p.global_position); w.menu.refresh()


## Text for the HUD's top-right readout.
func readout() -> String:
	var t := ""
	for k in carried:
		if k == "core" and carried[k] + stored[k] == 0: continue  # only listed once you have one
		t += "%s %d   (base %d)\n" % [label(k), carried[k], stored[k]]
	for id in w.craft.kit:
		if w.craft.kit[id] > 0:
			var key: String = {"battery": "  [B]", "repair": "  [H]"}.get(id, "") if not w.touch else ""
			t += "%s x%d%s\n" % [w.craft.RECIPES[id].name, w.craft.kit[id], key]
	return t
