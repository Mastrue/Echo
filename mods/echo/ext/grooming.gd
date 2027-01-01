extends "res://mods/grooming/main.gd"

# Match the character, independent of display names and relationship aliases.
func _echo_bat_wings(pony: Variant) -> bool:
	if not is_instance_valid(pony):
		return false
	var identity: Variant = pony.get("identity")
	return identity != null and str(identity.get("id")) == "echo"


# Only the preening hint uses this hit. Wing petting goes through touch_body.
func _desktop_wing() -> Dictionary:
	var hit: Dictionary = super()
	return {} if _echo_bat_wings(hit.get("target")) else hit


func _spawn_ruffled(pony: Node3D, session: Dictionary) -> void:
	if _echo_bat_wings(pony):
		# Keep spawned false. A completed spawn with zero feathers would
		# award preening progress just for holding the wing.
		return
	super(pony, session)


# Also block the shared desktop/VR action if handed a stray feather.
func _preen_feather(pony: Node3D, feather: Node3D, toward: Vector3, dt: float) -> void:
	if not _echo_bat_wings(pony):
		super(pony, feather, toward, dt)
