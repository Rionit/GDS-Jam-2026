@tool
extends EditorPlugin

var editor_dock: EditorDock
var editor_panel: Control

func _enter_tree() -> void:
	if not editor_dock:
		editor_dock = EditorDock.new()
		editor_dock.title = "Audio Library"
		editor_dock.default_slot = EditorDock.DOCK_SLOT_RIGHT_UL
		editor_dock.available_layouts = EditorDock.DOCK_LAYOUT_ALL
		editor_dock.closable = false
		editor_dock.custom_minimum_size = Vector2(320, 240)

	if not editor_panel:
		editor_panel = AudioLibraryEditorUI.new()
		editor_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		editor_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
		editor_dock.add_child(editor_panel)

	add_dock(editor_dock)

func _exit_tree() -> void:
	if editor_dock:
		remove_dock(editor_dock)
		editor_dock.queue_free()
		editor_dock = null
		editor_panel = null

func _has_main_screen() -> bool:
	return false

func _handles(object: Object) -> bool:
	return object is AudioLibrary

func _edit(object: Object) -> void:
	if object is AudioLibrary and editor_panel:
		editor_panel.set_audio_library(object)
