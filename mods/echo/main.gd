extends Node
## Echo, a bat pony mare living in Ponyville.
##
## Her look and voice are data (echo.tres, echo.tscn, echo.json/echo.md) plus echo_pony.gd for the
## bat-pony parts. The merged catalog.json / default_assignments.json put her in Ponyville. This
## script only makes sure she stays on the roster of worlds whose population file predates the mod
## (PonyPopulationConfig.apply_data() replaces assignments wholesale), the same way the Minty mod does.

const ID := "echo"
const SCENE := "res://mods/echo/echo.tscn"
const HOME := "ponyville"

var _checked := false
var _sock_timer: Timer

## The game's wardrobe dresses every mare for the weather: in the cold it gives her thigh-high
## socks picked from a hash of her id. Echo should only wear socks someone actually gave her, so
## the weather socks are put on the game's own "took it off" list while she has no gifted pair.
## Giving her socks removes that kind from the list (pony_wardrobe.give), so a gift shows at once.
const SOCK_KINDS := ["socks", "plain-socks"]


func _ready() -> void:
	if not ResourceLoader.exists(SCENE):
		push_error("[echo] %s does not resolve; reinstall echo.pck and restart." % SCENE)
		return
	Mods.world_ready.connect(_on_world_ready)
	if Mods.game != null: _on_world_ready(Mods.game)
	_sock_timer = Timer.new()
	_sock_timer.wait_time = 3.0
	_sock_timer.timeout.connect(_no_weather_socks)
	add_child(_sock_timer)
	_sock_timer.start()


func _on_world_ready(game: Node) -> void:
	_checked = false
	for attempt in 240:
		if not is_instance_valid(game): return
		if _restore_roster(game): return
		await get_tree().physics_frame


func _restore_roster(game: Node) -> bool:
	var population: Node = game.get("population")
	if not is_instance_valid(population) or population.get("config") == null: return false
	var config: RefCounted = population.config
	if not ("assignments" in config) or not (config.assignments is Dictionary): return false
	var available: Variant = population.get("available")
	if available is Dictionary and not available.has(ID):
		population.available[ID] = SCENE
		print("[echo] added her scene to the population catalogue")
	if config.assignments.has(ID) or _checked: return true
	_checked = true
	config.assignments[ID] = HOME
	if config.has_method("save_file") and not config.save_file(population.get("config_path")):
		push_warning("[echo] could not add her to the roster: %s" % str(config.get("error")))
		return true
	if "_stamp" in population and population.has_method("_signature"):
		population.set("_stamp", population.call("_signature"))
	print("[echo] joined the %s roster" % HOME)
	return true


func _no_weather_socks() -> void:
	var wardrobe := get_tree().get_first_node_in_group("pony_wardrobe")
	if wardrobe == null or not wardrobe.has_method("taken_off") or not wardrobe.has_method("gifts"): return
	var context: Variant = wardrobe.get("game").get("world_context") if wardrobe.get("game") != null else null
	if context == null or not (context.get("state") is Dictionary): return
	for gift: Variant in wardrobe.gifts().get(ID, []):
		var parts := str(gift).split(":")
		if parts.size() == 3 and parts[1] in SOCK_KINDS: return   # she owns a pair: leave her be
	var off: Dictionary = wardrobe.taken_off()
	var list: Array = off.get(ID, [])
	var changed := false
	for kind: String in SOCK_KINDS:
		if kind not in list:
			list.append(kind)
			changed = true
	if changed:
		off[ID] = list
		print("[echo] no weather socks until someone gives her a pair")
