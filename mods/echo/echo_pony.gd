extends "res://world/characters/background/background_pony.gd"
## Echo, a bat pony. She is an ordinary background pegasus on the shared hybrid rig, with three
## bat-pony touches layered on top after the rig has built itself:
##
## - Bat wings. The folded wing meshes on the body are swapped for folded bat wings (rigid on the
##   same pony_foldedWing_* bones), and `open_wing_scene` points hybrid_open_wings.gd at a copy of
##   the game's open-wing scene whose meshes are the bat wings, skinned with the pegasus wing
##   weights, so spreading, tucking and flight all keep working.
## - Fangs: welded into this pony's copy of the head's Teeth mesh, skinned to the upper-teeth bone
##   with the teeth's own material, so they show, hide and move exactly like the other teeth.
## - Slit pupils: every show-style eye material is moved onto a copy of the game's iris shader
##   whose pupil is a pointed vertical slit; all other uniforms are carried over unchanged.

const MOD := "res://mods/echo/"
const OPEN_WINGS := MOD + "echo_open_wings.scn"
const FOLDED := {"wing folded_L": MOD + "wing_folded_L.res", "wing folded_R": MOD + "wing_folded_R.res"}
const SLIT_IRIS := preload("res://mods/echo/echo_iris.gdshader")
const SOUNDS := [MOD + "sounds/bat_idle1.res", MOD + "sounds/bat_idle2.res", MOD + "sounds/bat_idle3.res", MOD + "sounds/bat_idle4.res"]

const WING_SHADER := preload("res://mods/echo/echo_wing.gdshader")
var _echo_membrane: ShaderMaterial

## Fangs welded onto the upper teeth row (Teeth mesh space, metres): distance from the middle,
## how far they hang below the row, half-width, front-to-back thickness, and how far the root
## reaches up into the row so the joint is hidden.
const FANG_SIDE := 0.024
const FANG_LENGTH := 0.0085
const FANG_RADIUS := 0.0045
const FANG_DEPTH := 0.005
const FANG_ROOT := 0.006

var _chirp: AudioStreamPlayer3D
var _chirp_wait := 0.0


func _ready() -> void:
	set_meta("open_wing_scene", OPEN_WINGS)
	super._ready()
	if skeleton == null or head == null: return
	_add_fangs()
	_slit_pupils()
	_setup_chirps()
	_hinge_l = skeleton.find_bone("pony_foldedWing_L")
	_hinge_r = skeleton.find_bone("pony_foldedWing_R")
	if _hinge_l >= 0 and _hinge_r >= 0:
		_spine = skeleton.find_bone("pony_spine3")
		for side in ["L","R"]:
			for joint in ["pony_WingBaseF_", "pony_FeatherBaseF_", "pony_FeatherTipF_%s_end"]:
				_joints.append(skeleton.find_bone(joint % side if joint.contains("%s") else joint + side))
		skeleton.skeleton_updated.connect(_update_echo_fold)
	var tick := Timer.new()
	tick.name = "EchoTick"; tick.wait_time = 0.5; tick.autostart = true
	tick.timeout.connect(_on_echo_tick)
	add_child(tick)


func _dress_body_for_race() -> void:
	super._dress_body_for_race()
	_swap_folded_wings()


## Shading pass: runs on spawn and whenever the rig redresses itself (quality changes, LOD).
func _apply_show_shading(model: Node) -> void:
	super._apply_show_shading(model)
	_paint_wings(model)
	_slit_pupils()
	if head != null: _add_fangs()


func _redress() -> void:
	super._redress()
	_paint_wings(_model)


# --- wings ---------------------------------------------------------------------------------------

func _swap_folded_wings() -> void:
	if _model == null: return
	for mi: MeshInstance3D in _model.find_children("wing folded*", "MeshInstance3D", true, false):
		var path: String = FOLDED.get(String(mi.name), "")
		if path.is_empty() or not ResourceLoader.exists(path): continue
		if mi.has_meta(&"echo_bat_wing"): continue
		mi.mesh = load(path)
		mi.set_meta(&"echo_bat_wing", true)
		mi.extra_cull_margin = 0.3


## Wings share one local two-tone material. Their UVs contain border and rib distances.
func _paint_wings(model: Node) -> void:
	if _echo_membrane == null:
		_echo_membrane = ShaderMaterial.new()
		_echo_membrane.shader = WING_SHADER
	for part in [model, skeleton]:
		if part == null: continue
		var meshes: Array = [part] if part is MeshInstance3D else part.find_children("wing *", "MeshInstance3D", true, false)
		for mi: MeshInstance3D in meshes:
			if not String(mi.name).begins_with("wing ") or mi.mesh == null: continue
			for surface in mi.mesh.get_surface_count():
				if mi.get_active_material(surface) != _echo_membrane:
					mi.set_surface_override_material(surface, _echo_membrane)


var _hinge_l := -1
var _hinge_r := -1
var _last_tuck := 0.0
var _spine := -1
var _joints: Array[int] = []
var _in_air := false

# Use the animated elbow and wrist in torso space. Individual feather twists
# would invert the long outer digit of a bat wing on the recovery stroke.
func _stroke(inverse: Transform3D, first: int) -> Vector2:
	var root_pos: Vector3 = inverse * skeleton.get_bone_global_pose(_joints[first]).origin
	var elbow: Vector3 = inverse * skeleton.get_bone_global_pose(_joints[first+1]).origin - root_pos
	var tip: Vector3 = inverse * skeleton.get_bone_global_pose(_joints[first+2]).origin - root_pos
	var arm_angle := atan2(elbow.y, absf(elbow.x)) - 1.0472
	var tip_angle := atan2(tip.y, absf(tip.x)) - 1.15
	return Vector2(clampf(arm_angle, -2.0, 0.4), clampf(tip_angle, -2.35, 0.35))


func _update_echo_fold() -> void:
	if _echo_membrane == null: return
	var wings: Variant = flight.get("wings") if flight != null else null
	var amount := 0.0
	if is_instance_valid(wings) and not wings.meshes.is_empty() and wings.meshes[0].visible:
		amount = clampf(wings.tuck, 0.0, 1.0)
	var flying: bool = _spine >= 0 and not _joints.has(-1) and is_instance_valid(wings) and flight.active() and wings.opened
	if flying or _in_air:
		_in_air = flying
		_echo_membrane.set_shader_parameter("airborne", flying)
		if flying:
			var torso: Transform3D = skeleton.get_bone_global_pose(_spine) * skeleton.get_bone_global_rest(_spine).affine_inverse()
			var inverse := torso.affine_inverse()
			_echo_membrane.set_shader_parameter("torso", torso)
			_echo_membrane.set_shader_parameter("stroke_l", _stroke(inverse, 0))
			_echo_membrane.set_shader_parameter("stroke_r", _stroke(inverse, 3))
	if amount == 0.0 and _last_tuck == 0.0: return
	_last_tuck = amount
	_echo_membrane.set_shader_parameter("tuck", amount)
	if amount > 0.0:
		_echo_membrane.set_shader_parameter("hinge_l", skeleton.get_bone_global_pose(_hinge_l) * skeleton.get_bone_global_rest(_hinge_l).affine_inverse())
		_echo_membrane.set_shader_parameter("hinge_r", skeleton.get_bone_global_pose(_hinge_r) * skeleton.get_bone_global_rest(_hinge_r).affine_inverse())


## Open wings are created lazily (first excitement or flight) and copy the folded material, so they
## are painted on a slow timer rather than in _process, which the rig switches off when idle.
func _on_echo_tick() -> void:
	var wings: Variant = flight.get("wings") if flight != null else null
	if wings is Node and not (wings as Node).has_meta(&"echo_painted"):
		(wings as Node).set_meta(&"echo_painted", true)
		_paint_wings(skeleton)
	_tick_chirps(0.5)


# --- fangs ---------------------------------------------------------------------------------------

func _add_fangs() -> void:
	var model: Node = head.get("model") if head != null else null
	if model == null: return
	for mi: MeshInstance3D in model.find_children("Teeth*", "MeshInstance3D", true, false):
		_fang_teeth(mi)


## Rebuild this head's Teeth mesh with two fangs welded onto the upper row. The fang vertices are
## skinned 100% to the same bind as the upper teeth (mFaceTeethUpper) and reuse the teeth's own
## material, UVs and vertex colour, so they open, close, hide and show exactly like the other
## teeth. The mesh is copied per pony; other ponies keep the shared original.
func _fang_teeth(mi: MeshInstance3D) -> void:
	if mi.mesh == null or mi.has_meta(&"echo_fangs") or mi.skin == null: return
	var source: Mesh = mi.mesh
	var arrays: Array = source.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	if bones.is_empty() or verts.is_empty(): return
	var per: int = bones.size() / verts.size()
	var upper := -1
	for bind in mi.skin.get_bind_count():
		if String(mi.skin.get_bind_name(bind)) == "mFaceTeethUpper": upper = bind
	if upper < 0: return
	# The upper row: vertices mostly on mFaceTeethUpper. Its bottom edge and front face at the
	# fang's x give where the fang hangs from.
	var row := PackedInt32Array()
	var bottom := INF
	for i in verts.size():
		var w := 0.0
		for j in per:
			if bones[i * per + j] == upper: w += weights[i * per + j]
		if w > 0.5:
			row.append(i)
			bottom = minf(bottom, verts[i].y)
	if row.is_empty(): return
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
	if indices.is_empty():
		for i in verts.size(): indices.append(i)
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var tangents: PackedFloat32Array = arrays[Mesh.ARRAY_TANGENT] if arrays[Mesh.ARRAY_TANGENT] != null else PackedFloat32Array()
	var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV] if arrays[Mesh.ARRAY_TEX_UV] != null else PackedVector2Array()
	var colours: PackedColorArray = arrays[Mesh.ARRAY_COLOR] if arrays[Mesh.ARRAY_COLOR] != null else PackedColorArray()
	for side in [-1.0, 1.0]:
		var x: float = side * FANG_SIDE
		# Front-most upper-row vertex near this x: the fang's face sits on it, and its UV/colour
		# make the fang read as the same enamel.
		var ref := -1
		var front := INF
		for i in row:
			if absf(verts[i].x - x) < 0.004 and verts[i].z < front:
				front = verts[i].z
				ref = i
		if ref < 0: continue
		var top := bottom + FANG_ROOT
		var tip := Vector3(x * 0.955, bottom - FANG_LENGTH, front + FANG_DEPTH * 0.76)
		var ring: Array[Vector3] = [
			Vector3(x - FANG_RADIUS, top, front + FANG_DEPTH),
			Vector3(x - FANG_RADIUS * 0.8, top, front),
			Vector3(x + FANG_RADIUS * 0.8, top, front),
			Vector3(x + FANG_RADIUS, top, front + FANG_DEPTH),
		]
		var base := verts.size()
		var points: Array[Vector3] = [tip]
		points.append_array(ring)
		for p in points:
			verts.append(p)
			if not uvs.is_empty(): uvs.append(uvs[ref])
			if not colours.is_empty(): colours.append(colours[ref])
			if not tangents.is_empty():
				for k in 4: tangents.append(tangents[ref * 4 + k])
			for j in per:
				bones.append(upper if j == 0 else 0)
				weights.append(1.0 if j == 0 else 0.0)
			normals.append(Vector3.ZERO)
		# Four faces from the root edge to the tip (winding matches the source: front faces -z).
		for k in 4:
			var a := base + 1 + k
			var b := base + 1 + (k + 1) % 4
			indices.append_array([base, b, a])
		# Normals: average of the faces touching each new vertex.
		for t in range(indices.size() - 12, indices.size(), 3):
			var i0 := indices[t]; var i1 := indices[t + 1]; var i2 := indices[t + 2]
			var n := (verts[i2] - verts[i0]).cross(verts[i1] - verts[i0])
			for i in [i0, i1, i2]: normals[i] += n
		for i in range(base, verts.size()): normals[i] = normals[i].normalized()
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_BONES] = bones
	arrays[Mesh.ARRAY_WEIGHTS] = weights
	arrays[Mesh.ARRAY_INDEX] = indices
	if not tangents.is_empty(): arrays[Mesh.ARRAY_TANGENT] = tangents
	if not uvs.is_empty(): arrays[Mesh.ARRAY_TEX_UV] = uvs
	if not colours.is_empty(): arrays[Mesh.ARRAY_COLOR] = colours
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, source.surface_get_material(0))
	mesh.resource_name = source.resource_name + "_echo_fangs"
	mi.mesh = mesh
	mi.set_meta(&"echo_fangs", true)


# --- slit pupils ---------------------------------------------------------------------------------

func _slit_pupils() -> void:
	if head == null: return
	var layers: Variant = head.get("_eye_layers")
	if not layers is Array: return
	for mat: ShaderMaterial in layers:
		if mat == null or not mat.has_meta("show_iris") or mat.shader == SLIT_IRIS: continue
		var values := {}
		for uniform in mat.shader.get_shader_uniform_list():
			values[uniform.name] = mat.get_shader_parameter(uniform.name)
		mat.shader = SLIT_IRIS
		for name: String in values:
			if values[name] != null: mat.set_shader_parameter(name, values[name])


# --- sounds --------------------------------------------------------------------------------------

func _setup_chirps() -> void:
	_chirp = AudioStreamPlayer3D.new()
	_chirp.name = "EchoChirp"
	_chirp.bus = "SFX" if AudioServer.get_bus_index("SFX") >= 0 else "Master"
	_chirp.max_distance = 14.0
	_chirp.unit_size = 2.0
	_chirp.volume_db = -6.0
	add_child(_chirp)
	_chirp_wait = randf_range(8.0, 25.0)


func _tick_chirps(delta: float) -> void:
	if _chirp == null: return
	_chirp_wait -= delta
	if _chirp_wait > 0.0: return
	_chirp_wait = randf_range(20.0, 60.0)
	if bool(get("sleeping")) or (has_method("is_speaking") and is_speaking()): return
	var camera := get_viewport().get_camera_3d() if is_inside_tree() else null
	if camera == null or camera.global_position.distance_to(global_position) > 12.0: return
	var path: String = SOUNDS.pick_random()
	if not ResourceLoader.exists(path): return
	_chirp.stream = load(path)
	_chirp.pitch_scale = randf_range(0.95, 1.08)
	_chirp.play()
