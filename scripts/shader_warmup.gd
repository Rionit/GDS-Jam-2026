extends Control

## Optional shader warmup/loading screen.
##
## Runs once before the main game scene, scans project resources for shaders and
## materials, and renders each item sequentially in a tiny in-frustum viewport.
## This helps reduce first-use shader compilation stutter, especially on WebGL.

const SUPPORTED_EXTENSIONS: Array[String] = ["gdshader", "material", "tres", "res", "tscn", "scn"]
const SKIP_DIR_NAMES: Array[String] = [".git", ".godot", ".import"]

@export_file("*.tscn", "*.scn") var fallback_target_scene: String = ""
@export_range(1, 10, 1) var warmup_frames_per_item: int = 2
@export_dir var scan_root: String = "res://"
@export var extra_resources: Array[Resource] = []
@export var extra_scenes: Array[PackedScene] = []

var _items: Array[Dictionary] = []
var _seen_keys: Dictionary = {}
var _scene_mute_states: Array[bool] = []

@onready var _status_label: Label = %StatusLabel
@onready var _detail_label: Label = %DetailLabel
@onready var _progress_bar: ProgressBar = %ProgressBar
@onready var _warmup_viewport: SubViewport = %WarmupViewport
@onready var _mesh_instance: MeshInstance3D = %WarmupMesh
@onready var _gpu_particles: GPUParticles3D = %WarmupParticles
@onready var _world_environment: WorldEnvironment = %WarmupWorldEnvironment
@onready var _canvas_item_host: ColorRect = %WarmupCanvasItem

func _ready() -> void:
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	_status_label.text = "Preparing shaders..."
	_detail_label.text = "Scanning project resources"
	_progress_bar.value = 0.0
	_warmup_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_mute_all_audio_buses()
	await get_tree().process_frame
	await _run_warmup()

func _run_warmup() -> void:
	_collect_items()
	var total := _items.size()
	if total == 0:
		_progress_bar.value = 100.0
		_detail_label.text = "No shaders or materials found."
		await get_tree().process_frame
		_finish()
		return

	for i: int in range(total):
		var item: Dictionary = _items[i]
		_update_progress(i, total, item)
		_apply_item(item)
		await _wait_warmup_frames()
		_clear_hosts()
		_update_progress(i + 1, total, item)

	_detail_label.text = "Done"
	await get_tree().process_frame
	_finish()

func _wait_warmup_frames() -> void:
	for _i: int in range(maxi(warmup_frames_per_item, 1)):
		await get_tree().process_frame
		await RenderingServer.frame_post_draw

func _finish() -> void:
	_restore_audio_buses()
	var target := _resolve_target_scene()
	if target.is_empty() or not ResourceLoader.exists(target):
		push_error("ShaderWarmup: no valid target scene to load.")
		_status_label.text = "Shader warmup failed"
		_detail_label.text = "Missing target scene."
		return
	var gm := get_node_or_null("/root/GameManager")
	if gm and gm.has_method("start_game"):
		# Warmup is already marked done in GameManager, so this goes directly to target.
		gm.call("start_game", target)
		return
	get_tree().change_scene_to_file(target)

func _resolve_target_scene() -> String:
	var pending := ""
	if Engine.has_singleton("GameManager"):
		# Autoload singletons are exposed as nodes; GameManager is registered as autoload.
		pass
	var gm := get_node_or_null("/root/GameManager")
	if gm and gm.has_method("consume_pending_game_scene_path"):
		pending = String(gm.call("consume_pending_game_scene_path"))
	if not pending.is_empty():
		return pending
	if not fallback_target_scene.is_empty():
		return fallback_target_scene
	return Constants.MAIN_GAME_SCENE

func _update_progress(completed: int, total: int, item: Dictionary) -> void:
	var progress := 100.0 * float(completed) / float(maxi(total, 1))
	_progress_bar.value = progress
	var label := String(item.get("label", "Shader warmup"))
	_status_label.text = "Preparing shaders... %d/%d" % [mini(completed + 1, total), total]
	_detail_label.text = label

func _collect_items() -> void:
	_items.clear()
	_seen_keys.clear()
	_scan_path(scan_root)
	for resource: Resource in extra_resources:
		_add_resource(resource, resource.resource_path, "Extra resource")
	for scene: PackedScene in extra_scenes:
		_add_resource(scene, scene.resource_path, "Extra scene")

func _scan_path(path: String) -> void:
	if DirAccess.dir_exists_absolute(path):
		var dir := DirAccess.open(path)
		if dir == null:
			push_warning("ShaderWarmup: cannot open directory: %s" % path)
			return
		dir.list_dir_begin()
		var name := dir.get_next()
		while not name.is_empty():
			if name.begins_with("."):
				name = dir.get_next()
				continue
			var child_path := path.path_join(name)
			if dir.current_is_dir():
				if not SKIP_DIR_NAMES.has(name):
					_scan_path(child_path)
			else:
				_scan_file(child_path)
			name = dir.get_next()
		dir.list_dir_end()
	elif FileAccess.file_exists(path):
		_scan_file(path)

func _scan_file(path: String) -> void:
	var ext := path.get_extension().to_lower()
	if not SUPPORTED_EXTENSIONS.has(ext):
		return
	if ext == "tscn" or ext == "scn":
		_scan_packed_scene(path)
		return
	var resource := ResourceLoader.load(path)
	_add_resource(resource, path, path.get_file())

func _scan_packed_scene(path: String) -> void:
	var packed := ResourceLoader.load(path) as PackedScene
	if packed == null:
		return
	var state := packed.get_state()
	if state == null:
		return
	var node_count := state.get_node_count()
	for node_idx: int in range(node_count):
		var prop_count := state.get_node_property_count(node_idx)
		for prop_idx: int in range(prop_count):
			var value: Variant = state.get_node_property_value(node_idx, prop_idx)
			_collect_variant_resources(value, path, "%s:%s" % [path.get_file(), String(state.get_node_name(node_idx))])

func _collect_variant_resources(value: Variant, source_path: String, label: String) -> void:
	match typeof(value):
		TYPE_OBJECT:
			var obj := value as Object
			var res := obj as Resource
			if res != null:
				_add_resource(res, source_path, label)
		TYPE_ARRAY:
			for entry: Variant in value:
				_collect_variant_resources(entry, source_path, label)
		TYPE_DICTIONARY:
			var dict := value as Dictionary
			for key: Variant in dict.keys():
				_collect_variant_resources(key, source_path, label)
				_collect_variant_resources(dict[key], source_path, label)

func _add_resource(resource: Resource, source_path: String, label: String) -> void:
	if resource == null:
		return
	if resource is PackedScene:
		# PackedScenes from extra_scenes are useful as manual warmup hosts;
		# scanned project scenes are inspected through PackedScene.State above.
		if extra_scenes.has(resource):
			var scene_key := _resource_key(resource, source_path)
			if _seen_keys.has(scene_key):
				return
			_seen_keys[scene_key] = true
			_items.append({
				"kind": "packed_scene",
				"resource": resource,
				"label": "Scene: %s" % _display_name(resource, source_path, label),
			})
		return

	if resource is Shader:
		_queue_item("shader", resource, source_path, "Shader: %s" % _display_name(resource, source_path, label))
		return

	if resource is Material:
		_queue_item("material", resource, source_path, "Material: %s" % _display_name(resource, source_path, label))
		if resource is ShaderMaterial:
			var shader_material := resource as ShaderMaterial
			if shader_material.shader != null:
				_add_resource(shader_material.shader, source_path, label)
		return

	# Generic resources can contain nested shader/material properties.
	if not source_path.is_empty() and resource.resource_path.is_empty():
		# Embedded subresource - inspect known/common material-like properties.
		pass
	_inspect_resource_properties(resource, source_path, label)

func _inspect_resource_properties(resource: Resource, source_path: String, label: String) -> void:
	for prop: Dictionary in resource.get_property_list():
		var usage := int(prop.get("usage", 0))
		if (usage & PROPERTY_USAGE_STORAGE) == 0 and (usage & PROPERTY_USAGE_EDITOR) == 0:
			continue
		var prop_name := StringName(prop.get("name", ""))
		if prop_name == StringName(""):
			continue
		if prop_name == StringName("script") or prop_name == StringName("resource_local_to_scene") or prop_name == StringName("resource_path"):
			continue
		var value: Variant = resource.get(prop_name)
		if value is Shader or value is Material:
			_collect_variant_resources(value, source_path, label)

func _queue_item(kind: String, resource: Resource, source_path: String, label: String) -> void:
	var key := _resource_key(resource, source_path)
	if _seen_keys.has(key):
		return
	_seen_keys[key] = true
	_items.append({
		"kind": kind,
		"resource": resource,
		"label": label,
	})

func _resource_key(resource: Resource, source_path: String) -> String:
	if not resource.resource_path.is_empty():
		return "path:%s" % resource.resource_path
	return "id:%s:%s" % [source_path, str(resource.get_instance_id())]

func _display_name(resource: Resource, source_path: String, label: String) -> String:
	if not resource.resource_path.is_empty():
		return resource.resource_path.get_file()
	if not source_path.is_empty():
		return label
	return resource.get_class()

func _clear_hosts() -> void:
	_mesh_instance.material_override = null
	_mesh_instance.visible = false
	_gpu_particles.emitting = false
	_gpu_particles.process_material = null
	_gpu_particles.visible = false
	_canvas_item_host.material = null
	_canvas_item_host.visible = false
	if _world_environment.environment:
		_world_environment.environment.sky = Sky.new()
		_world_environment.environment.sky.sky_material = ProceduralSkyMaterial.new()
		_world_environment.environment.volumetric_fog_enabled = false
		if _world_environment.environment.has_method("set") and "fog_material" in _world_environment.environment:
			_world_environment.environment.set("fog_material", null)
	# Clear temporary manual scene children.
	for child: Node in %ManualSceneHost.get_children():
		child.queue_free()

func _apply_item(item: Dictionary) -> void:
	var kind := String(item.get("kind", ""))
	var resource: Resource = item.get("resource")
	if resource == null:
		return
	if kind == "packed_scene" and resource is PackedScene:
		var instance := (resource as PackedScene).instantiate()
		_mute_audio_players(instance)
		%ManualSceneHost.add_child(instance)
		return
	if resource is Shader:
		_apply_shader(resource as Shader)
		return
	if resource is Material:
		_apply_material(resource as Material)

func _apply_shader(shader: Shader) -> void:
	var shader_type := _detect_shader_type(shader)
	match shader_type:
		"canvas_item":
			var mat := ShaderMaterial.new()
			mat.shader = shader
			_canvas_item_host.material = mat
			_canvas_item_host.visible = true
		"particles":
			var pmat := ShaderMaterial.new()
			pmat.shader = shader
			_gpu_particles.process_material = pmat
			_gpu_particles.visible = true
			_gpu_particles.emitting = true
			_gpu_particles.restart()
		"sky":
			var sky_mat := ShaderMaterial.new()
			sky_mat.shader = shader
			_ensure_environment()
			_world_environment.environment.sky.sky_material = sky_mat
		"fog":
			var fog_mat := ShaderMaterial.new()
			fog_mat.shader = shader
			_ensure_environment()
			_world_environment.environment.volumetric_fog_enabled = true
			if "fog_material" in _world_environment.environment:
				_world_environment.environment.fog_material = fog_mat
			# Also show on mesh as fallback; fog shaders may not render visibly in tiny viewport.
			_mesh_instance.material_override = fog_mat
			_mesh_instance.visible = true
		_:
			var smat := ShaderMaterial.new()
			smat.shader = shader
			_mesh_instance.material_override = smat
			_mesh_instance.visible = true

func _apply_material(material: Material) -> void:
	if material is CanvasItemMaterial:
		_canvas_item_host.material = material
		_canvas_item_host.visible = true
		return
	if material is ShaderMaterial:
		var shader := (material as ShaderMaterial).shader
		if shader != null:
			var shader_type := _detect_shader_type(shader)
			if shader_type == "canvas_item":
				_canvas_item_host.material = material
				_canvas_item_host.visible = true
				return
			if shader_type == "sky":
				_ensure_environment()
				_world_environment.environment.sky.sky_material = material
				return
			if shader_type == "particles":
				_gpu_particles.process_material = material
				_gpu_particles.visible = true
				_gpu_particles.emitting = true
				_gpu_particles.restart()
				return
		_mesh_instance.material_override = material
		_mesh_instance.visible = true
		return
	if material is ParticleProcessMaterial:
		_gpu_particles.process_material = material
		_gpu_particles.visible = true
		_gpu_particles.emitting = true
		_gpu_particles.restart()
		return
	if material is PanoramaSkyMaterial or material is ProceduralSkyMaterial or material is PhysicalSkyMaterial:
		_ensure_environment()
		_world_environment.environment.sky.sky_material = material
		return
	if material is FogMaterial:
		_ensure_environment()
		if "fog_material" in _world_environment.environment:
			_world_environment.environment.fog_material = material
		_world_environment.environment.volumetric_fog_enabled = true
		return
	if material is BaseMaterial3D:
		_mesh_instance.material_override = material
		_mesh_instance.visible = true
		return
	# Fallback for unknown/future material types.
	_mesh_instance.material_override = material
	_mesh_instance.visible = true

func _ensure_environment() -> void:
	if _world_environment.environment == null:
		_world_environment.environment = Environment.new()
	if _world_environment.environment.sky == null:
		_world_environment.environment.sky = Sky.new()

func _mute_all_audio_buses() -> void:
	_scene_mute_states.clear()
	for bus_idx: int in range(AudioServer.bus_count):
		_scene_mute_states.append(AudioServer.is_bus_mute(bus_idx))
		AudioServer.set_bus_mute(bus_idx, true)

func _restore_audio_buses() -> void:
	for bus_idx: int in range(mini(AudioServer.bus_count, _scene_mute_states.size())):
		AudioServer.set_bus_mute(bus_idx, _scene_mute_states[bus_idx])
	_scene_mute_states.clear()

func _mute_audio_players(root: Node) -> void:
	for node: Node in _all_nodes(root):
		if node is AudioStreamPlayer or node is AudioStreamPlayer2D or node is AudioStreamPlayer3D:
			if node.has_method("set_stream"):
				node.call("set_stream", null)
			if node.has_method("stop"):
				node.call("stop")
		if node is AudioListener3D:
			continue

func _all_nodes(root: Node) -> Array[Node]:
	var nodes: Array[Node] = []
	nodes.append(root)
	for child: Node in root.get_children():
		nodes.append_array(_all_nodes(child))
	return nodes

func _detect_shader_type(shader: Shader) -> String:
	var code := shader.code
	var regex := RegEx.new()
	var err := regex.compile("(?m)^\\s*shader_type\\s+([a-zA-Z_]+)\\s*;")
	if err != OK:
		return "spatial"
	var match := regex.search(code)
	if match == null:
		return "spatial"
	return match.get_string(1)
