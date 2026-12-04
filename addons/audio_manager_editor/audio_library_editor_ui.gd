@tool
extends Control
class_name AudioLibraryEditorUI

const KEYWORDS_TOOLTIP: String = "Optional search keywords, separated by commas. Example: hit, impact, kick. Spaces are trimmed and empty entries are ignored. Search is case-insensitive/fuzzy and also checks the tag and stream filename."

enum LibraryTab { SFX, MUSIC, ROOM_TONE }

var audio_library: AudioLibrary

# UI Components
var tab_container: TabContainer
var sfx_list: AudioFileDropList
var music_list: AudioFileDropList
var room_tone_list: AudioFileDropList
var search_bar: LineEdit
var details_panel: VBoxContainer
var preview_player: AudioStreamPlayer
var level_meter: AudioLevelMeter
var bus_option: OptionButton
var tag_field: LineEdit
var keyword_field: LineEdit

# Active selection tracking
var current_selected_index: int = -1
var active_tab: int = LibraryTab.SFX
var search_query: String = ""

# Preview tracking
var preview_sfx: SFX
var preview_streams: Array[AudioStream] = []
var preview_stream_index: int = 0
var preview_offset: float = 0.0
var preview_loop: bool = false
var preview_token: int = 0
var preview_is_audition: bool = false
var audition_index: int = 0
var audition_token: int = 0

func _init() -> void:
	name = "AudioLibraryEditor"
	custom_minimum_size = Vector2(0, 350)

func _ready() -> void:
	_build_ui()
	preview_player = AudioStreamPlayer.new()
	add_child(preview_player)
	preview_player.finished.connect(_on_preview_finished)
	_apply_selected_preview_bus()

func _build_ui() -> void:
	var main_layout = HBoxContainer.new()
	main_layout.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 5)
	add_child(main_layout)

	# --- Left Pane: List & Search ---
	var left_vbox = VBoxContainer.new()
	left_vbox.custom_minimum_size = Vector2(280, 0)
	main_layout.add_child(left_vbox)

	search_bar = LineEdit.new()
	search_bar.placeholder_text = "Search tags, keywords, files..."
	search_bar.clear_button_enabled = true
	search_bar.text_changed.connect(_on_search_text_changed)
	left_vbox.add_child(search_bar)

	tab_container = TabContainer.new()
	tab_container.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tab_container.tab_changed.connect(_on_tab_changed)
	left_vbox.add_child(tab_container)

	sfx_list = AudioFileDropList.new()
	sfx_list.name = "SFX"
	sfx_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sfx_list.item_selected.connect(_on_sfx_selected)
	sfx_list.gui_input.connect(func(event: InputEvent): _on_list_gui_input(event, LibraryTab.SFX))
	sfx_list.files_dropped.connect(func(files: PackedStringArray): _on_files_dropped(files, LibraryTab.SFX))
	tab_container.add_child(sfx_list)

	music_list = AudioFileDropList.new()
	music_list.name = "Music"
	music_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	music_list.item_selected.connect(_on_music_selected)
	music_list.gui_input.connect(func(event: InputEvent): _on_list_gui_input(event, LibraryTab.MUSIC))
	music_list.files_dropped.connect(func(files: PackedStringArray): _on_files_dropped(files, LibraryTab.MUSIC))
	tab_container.add_child(music_list)

	room_tone_list = AudioFileDropList.new()
	room_tone_list.name = "Room Tone"
	room_tone_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	room_tone_list.item_selected.connect(_on_room_tone_selected)
	room_tone_list.gui_input.connect(func(event: InputEvent): _on_list_gui_input(event, LibraryTab.ROOM_TONE))
	room_tone_list.files_dropped.connect(func(files: PackedStringArray): _on_files_dropped(files, LibraryTab.ROOM_TONE))
	tab_container.add_child(room_tone_list)

	var btn_hbox = HBoxContainer.new()
	left_vbox.add_child(btn_hbox)

	var add_btn = Button.new()
	add_btn.text = "Add"
	add_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_btn.pressed.connect(_on_add_pressed)
	btn_hbox.add_child(add_btn)

	var duplicate_btn = Button.new()
	duplicate_btn.text = "Duplicate"
	duplicate_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	duplicate_btn.pressed.connect(_duplicate_selected)
	btn_hbox.add_child(duplicate_btn)

	var delete_btn = Button.new()
	delete_btn.text = "Delete"
	delete_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	delete_btn.pressed.connect(_delete_selected)
	btn_hbox.add_child(delete_btn)

	# --- Middle Pane: Details & Preview ---
	details_panel = VBoxContainer.new()
	details_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	details_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	main_layout.add_child(details_panel)

	# --- Right Pane: Preview Bus + Persistent RMS/Peak Meter ---
	main_layout.add_child(VSeparator.new())

	var meter_column := VBoxContainer.new()
	meter_column.custom_minimum_size = Vector2(110, 0)
	meter_column.size_flags_horizontal = Control.SIZE_SHRINK_END
	main_layout.add_child(meter_column)

	var bus_label := Label.new()
	bus_label.text = "Preview Bus:"
	meter_column.add_child(bus_label)

	bus_option = OptionButton.new()
	bus_option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for i in range(AudioServer.get_bus_count()):
		var bus_name := AudioServer.get_bus_name(i)
		bus_option.add_item(bus_name, i)
		if bus_name == "Master":
			bus_option.select(i)
	bus_option.item_selected.connect(_on_preview_bus_selected)
	meter_column.add_child(bus_option)

	level_meter = AudioLevelMeter.new()
	level_meter.size_flags_vertical = Control.SIZE_EXPAND_FILL
	meter_column.add_child(level_meter)

func set_audio_library(library: AudioLibrary) -> void:
	audio_library = library
	current_selected_index = -1
	_invalidate_preview()
	_clear_details()
	refresh_lists()

func _save_resource(resource: Resource) -> void:
	if resource and not resource.resource_path.is_empty():
		ResourceSaver.save(resource, resource.resource_path)
		EditorInterface.get_resource_filesystem().update_file(resource.resource_path)

func _commit_change() -> void:
	if audio_library:
		audio_library.emit_changed()
		audio_library.notify_property_list_changed()
		_save_resource(audio_library)

# --- Tab Helpers ---
func _list_for_tab(tab: int) -> AudioFileDropList:
	if tab == LibraryTab.SFX:
		return sfx_list
	if tab == LibraryTab.MUSIC:
		return music_list
	if tab == LibraryTab.ROOM_TONE:
		return room_tone_list
	return null

func _entries_for_tab(tab: int) -> Array:
	if not audio_library:
		return []
	if tab == LibraryTab.SFX:
		return audio_library.sound_effects
	if tab == LibraryTab.MUSIC:
		return audio_library.music_tracks
	if tab == LibraryTab.ROOM_TONE:
		return audio_library.room_tones
	return []

func _apply_selected_preview_bus() -> void:
	if not bus_option or bus_option.selected < 0:
		return
	var bus_name := bus_option.get_item_text(bus_option.selected)
	if preview_player:
		preview_player.bus = bus_name
	if is_instance_valid(level_meter):
		level_meter.bus_name = StringName(bus_name)

func _on_preview_bus_selected(_index: int) -> void:
	_apply_selected_preview_bus()
	_invalidate_preview()

# --- Search, Filtering, and Lists ---
func _on_search_text_changed(new_text: String) -> void:
	search_query = new_text.strip_edges().to_lower()
	current_selected_index = -1
	_invalidate_preview()
	refresh_lists()
	_clear_details()

func refresh_lists() -> void:
	if not audio_library or not sfx_list or not music_list or not room_tone_list:
		return

	for tab in [LibraryTab.SFX, LibraryTab.MUSIC, LibraryTab.ROOM_TONE]:
		var list := _list_for_tab(tab)
		var entries := _entries_for_tab(tab)
		var counts := _tag_counts(entries)
		list.clear()

		var filtered: Array[Dictionary] = []
		for i in range(entries.size()):
			var def: Resource = entries[i]
			var score := _search_score(def, tab)
			if score >= 0:
				filtered.append({"index": i, "score": score})
		if not search_query.is_empty():
			filtered.sort_custom(func(a, b):
				var score_a := int(a.get("score", 0))
				var score_b := int(b.get("score", 0))
				if score_a != score_b:
					return score_a > score_b
				return int(a.get("index", 0)) < int(b.get("index", 0))
			)
		for entry in filtered:
			var index := int(entry.get("index", -1))
			_add_list_entry(list, index, entries[index], counts, tab)

func _refresh_current_list_item() -> void:
	if not audio_library or current_selected_index < 0:
		return
	refresh_lists()
	var list := _list_for_tab(active_tab)
	if not list:
		return
	for i in range(list.item_count):
		if int(list.get_item_metadata(i)) == current_selected_index:
			list.select(i)
			list.ensure_current_is_visible()
			break

func _add_list_entry(list: ItemList, library_index: int, def: Resource, tag_counts: Dictionary, tab: int) -> void:
	var warning := _entry_warning(def, tag_counts, tab)
	var prefix := "! " if not warning.is_empty() else ""
	var text := prefix + _entry_name(def, tab)
	var item_index := list.add_item(text)
	list.set_item_metadata(item_index, library_index)
	list.set_item_tooltip(item_index, _entry_tooltip(def, warning, tab))
	if not warning.is_empty():
		list.set_item_custom_fg_color(item_index, Color(1.0, 0.68, 0.2))
		list.set_item_custom_bg_color(item_index, Color(0.22, 0.12, 0.04, 0.65))

func _tab_label(tab: int) -> String:
	if tab == LibraryTab.SFX:
		return "SFX"
	if tab == LibraryTab.MUSIC:
		return "Music"
	return "Room Tone"

func _entry_name(def: Resource, tab: int) -> String:
	if not def:
		return "[Null " + _tab_label(tab) + " Reference]"
	var tag: String = _object_string(def, "tag")
	if tag.is_empty():
		return "[Unnamed " + _tab_label(tab) + "]"
	return tag

func _tag_counts(entries: Array) -> Dictionary:
	var counts := {}
	for entry in entries:
		if not entry:
			continue
		var tag: String = _object_string(entry, "tag")
		if not tag.is_empty():
			counts[tag] = int(counts.get(tag, 0)) + 1
	return counts

func _entry_warning(def: Resource, tag_counts: Dictionary, tab: int) -> String:
	if not def:
		return "Null reference in the library."

	var tag: String = _object_string(def, "tag")
	if tag.strip_edges().is_empty():
		return "Tag is empty."
	if int(tag_counts.get(tag, 0)) > 1:
		return "Duplicate tag: " + tag

	if tab == LibraryTab.SFX:
		var sfx := def as SFX
		if not sfx:
			return "Entry is not an SFX resource."
		if sfx.streams.is_empty():
			return "No audio streams assigned."
		var missing_count := 0
		for stream in sfx.streams:
			if not stream:
				missing_count += 1
		if missing_count == sfx.streams.size():
			return "No valid audio streams assigned."
		if missing_count > 0:
			return str(missing_count) + " variation stream(s) are empty."
		return ""

	if tab == LibraryTab.MUSIC:
		var music := def as Music
		if not music:
			return "Entry is not a Music resource."
		if not music.stream:
			return "No audio stream assigned."
		return ""

	var tone := def as RoomTone
	if not tone:
		return "Entry is not a RoomTone resource."
	if not tone.stream:
		return "No audio stream assigned."
	if not SFX.stream_loops(tone.stream):
		return "Stream is not imported as looping."
	return ""

func _entry_tooltip(def: Resource, warning: String, tab: int) -> String:
	if not def:
		return warning
	var lines: Array[String] = []
	if not warning.is_empty():
		lines.append("Warning: " + warning)

	if tab == LibraryTab.SFX:
		var sfx := def as SFX
		if sfx:
			if not sfx.keywords.is_empty():
				lines.append("Keywords: " + ", ".join(sfx.keywords))
			lines.append("Variations: " + str(sfx.streams.size()))
			if sfx.is_looping():
				lines.append("Looping SFX")
	elif tab == LibraryTab.MUSIC:
		var music := def as Music
		if music:
			if not music.keywords.is_empty():
				lines.append("Keywords: " + ", ".join(music.keywords))
			lines.append("Type: " + ("Intro / Loop / End" if music.playback_type == Music.PlaybackType.LOOPED else "Normal"))
	else:
		var tone := def as RoomTone
		if tone:
			if not tone.keywords.is_empty():
				lines.append("Keywords: " + ", ".join(tone.keywords))
			lines.append("Ambient bed")
	if lines.is_empty():
		return _entry_name(def, tab)
	return "\n".join(lines)

func _search_score(def: Resource, tab: int) -> int:
	if search_query.is_empty():
		return 0

	var candidates: Array[String] = []
	if not def:
		candidates.append("null")
	else:
		candidates.append(_object_string(def, "tag"))
		if def is SFX:
			var sfx := def as SFX
			for keyword in sfx.keywords:
				candidates.append(str(keyword))
			for stream in sfx.streams:
				if stream:
					candidates.append(stream.resource_path.get_file())
		elif def is Music:
			var music := def as Music
			for keyword in music.keywords:
				candidates.append(str(keyword))
			for stream in [music.stream, music.loop_stream, music.end_stream]:
				if stream:
					candidates.append(stream.resource_path.get_file())
		elif def is RoomTone:
			var tone := def as RoomTone
			for keyword in tone.keywords:
				candidates.append(str(keyword))
			if tone.stream:
				candidates.append(tone.stream.resource_path.get_file())

	var best := -1
	for candidate in candidates:
		var score := AudioFuzzySearch.score(candidate, search_query)
		if score > best:
			best = score
	return best

# --- Selection and Shortcuts ---
func _on_tab_changed(tab_idx: int) -> void:
	if tab_idx == LibraryTab.SFX:
		active_tab = LibraryTab.SFX
	elif tab_idx == LibraryTab.MUSIC:
		active_tab = LibraryTab.MUSIC
	else:
		active_tab = LibraryTab.ROOM_TONE
	current_selected_index = -1
	_invalidate_preview()
	_clear_details()

func _on_sfx_selected(index: int) -> void:
	_on_entry_selected(index, LibraryTab.SFX)

func _on_music_selected(index: int) -> void:
	_on_entry_selected(index, LibraryTab.MUSIC)

func _on_room_tone_selected(index: int) -> void:
	_on_entry_selected(index, LibraryTab.ROOM_TONE)

func _on_entry_selected(index: int, tab: int) -> void:
	current_selected_index = int(_list_for_tab(tab).get_item_metadata(index))
	active_tab = tab
	_invalidate_preview()
	if _is_valid_library_index(current_selected_index, tab):
		_populate_details(tab, current_selected_index)

func _populate_details(tab: int, index: int) -> void:
	var def: Resource = _entries_for_tab(tab)[index]
	if tab == LibraryTab.SFX:
		_populate_sfx_details(def as SFX)
	elif tab == LibraryTab.MUSIC:
		_populate_music_details(def as Music)
	else:
		_populate_room_tone_details(def as RoomTone)

func _is_valid_library_index(index: int, tab: int) -> bool:
	if not audio_library or index < 0:
		return false
	return index < _entries_for_tab(tab).size()

func _on_list_gui_input(event: InputEvent, tab: int) -> void:
	if not (event is InputEventKey):
		return
	var key_event := event as InputEventKey
	if not key_event.pressed or key_event.echo:
		return

	active_tab = tab
	var list := _list_for_tab(tab)
	var selected := list.get_selected_items()
	if not selected.is_empty():
		current_selected_index = int(list.get_item_metadata(selected[0]))

	if key_event.ctrl_pressed and key_event.keycode == KEY_D:
		_duplicate_selected()
		list.accept_event()
		return
	if key_event.keycode == KEY_DELETE:
		_delete_selected()
		list.accept_event()
		return
	if key_event.ctrl_pressed and key_event.keycode == KEY_UP:
		_move_selected(-1)
		list.accept_event()
		return
	if key_event.ctrl_pressed and key_event.keycode == KEY_DOWN:
		_move_selected(1)
		list.accept_event()
		return
	if key_event.keycode == KEY_F2:
		if is_instance_valid(tag_field):
			tag_field.grab_focus()
			tag_field.select_all()
		list.accept_event()
		return
	if key_event.ctrl_pressed and key_event.keycode == KEY_F:
		if is_instance_valid(search_bar):
			search_bar.grab_focus()
			search_bar.select_all()
		list.accept_event()

# --- Add / Delete / Duplicate / Reorder / Focus ---
func _on_add_pressed() -> void:
	if not audio_library:
		return

	if active_tab == LibraryTab.SFX:
		var new_sfx := SFX.new()
		new_sfx.tag = "RENAME_ME!"
		audio_library.sound_effects.append(new_sfx)
	elif active_tab == LibraryTab.MUSIC:
		var new_music := Music.new()
		new_music.tag = "RENAME_ME!"
		audio_library.music_tracks.append(new_music)
	else:
		var new_tone := RoomTone.new()
		new_tone.tag = "RENAME_ME!"
		audio_library.room_tones.append(new_tone)

	var new_index := _entries_for_tab(active_tab).size() - 1
	_commit_change()
	_focus_entry(new_index, active_tab)

func _delete_selected() -> void:
	if not audio_library or current_selected_index < 0:
		return

	var entries := _entries_for_tab(active_tab)
	if current_selected_index >= entries.size():
		return
	entries.remove_at(current_selected_index)

	var focus_index := mini(current_selected_index, entries.size() - 1)
	current_selected_index = -1
	_commit_change()
	_invalidate_preview()
	_clear_details()
	refresh_lists()
	if focus_index >= 0:
		_focus_entry(focus_index, active_tab)

func _duplicate_selected() -> void:
	if not audio_library or not _is_valid_library_index(current_selected_index, active_tab):
		return

	var entries := _entries_for_tab(active_tab)
	var source: Resource = entries[current_selected_index]
	if not source:
		return
	var copy := source.duplicate(true) as Resource
	copy.set("tag", str(source.get("tag")) + " Copy")
	entries.insert(current_selected_index + 1, copy)

	_commit_change()
	_focus_entry(current_selected_index + 1, active_tab)

func _move_selected(direction: int) -> void:
	if not audio_library or not _is_valid_library_index(current_selected_index, active_tab):
		return

	var target := current_selected_index + direction
	var entries := _entries_for_tab(active_tab)
	if target < 0 or target >= entries.size():
		return
	var temp = entries[current_selected_index]
	entries[current_selected_index] = entries[target]
	entries[target] = temp

	_commit_change()
	_focus_entry(target, active_tab)

func _focus_entry(index: int, tab: int) -> void:
	if not audio_library or not _is_valid_library_index(index, tab):
		return

	if not search_query.is_empty():
		search_query = ""
		if is_instance_valid(search_bar):
			search_bar.text = ""

	active_tab = tab
	if is_instance_valid(tab_container):
		tab_container.current_tab = int(tab)
	refresh_lists()

	var list := _list_for_tab(tab)
	for i in range(list.item_count):
		if int(list.get_item_metadata(i)) == index:
			list.select(i)
			list.ensure_current_is_visible()
			current_selected_index = index
			_invalidate_preview()
			_populate_details(tab, index)
			return

# --- Drag and Drop Import ---
func _on_files_dropped(files: PackedStringArray, tab: int) -> void:
	if not audio_library or files.is_empty():
		return

	var first_index := -1
	for path in files:
		if not ResourceLoader.exists(path):
			push_warning("Dropped file does not exist: " + path)
			continue
		var stream := load(path) as AudioStream
		if not stream:
			push_warning("Dropped file is not an AudioStream: " + path)
			continue

		var base_name := path.get_file().get_basename()
		if tab == LibraryTab.SFX:
			var sfx := SFX.new()
			sfx.tag = base_name
			sfx.streams.append(stream)
			audio_library.sound_effects.append(sfx)
			if first_index == -1:
				first_index = audio_library.sound_effects.size() - 1
		elif tab == LibraryTab.MUSIC:
			var music := Music.new()
			music.tag = base_name
			music.stream = stream
			audio_library.music_tracks.append(music)
			if first_index == -1:
				first_index = audio_library.music_tracks.size() - 1
		else:
			var tone := RoomTone.new()
			tone.tag = base_name
			tone.stream = stream
			audio_library.room_tones.append(tone)
			if first_index == -1:
				first_index = audio_library.room_tones.size() - 1

	if first_index == -1:
		return

	_commit_change()
	_focus_entry(first_index, tab)

# --- Details ---
func _clear_details() -> void:
	if not is_instance_valid(details_panel):
		return
	tag_field = null
	keyword_field = null
	for child in details_panel.get_children():
		details_panel.remove_child(child)
		child.queue_free()

func _make_details_scroll() -> VBoxContainer:
	var scroll = ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	details_panel.add_child(scroll)

	var vbox = VBoxContainer.new()
	vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(vbox)
	return vbox

func _add_header(vbox: VBoxContainer, text: String) -> void:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", 18)
	vbox.add_child(label)

func _populate_sfx_details(sfx: SFX) -> void:
	_clear_details()
	if not sfx:
		return

	var vbox := _make_details_scroll()
	_add_header(vbox, "Editing SFX: " + (sfx.tag if not sfx.tag.is_empty() else "[Unnamed]"))
	_add_preview_controls(vbox, sfx, null, null)

	tag_field = _add_input_field(vbox, "Tag Name:", sfx.tag, func(new_text: String):
		sfx.tag = new_text
		_commit_change()
		_refresh_current_list_item()
	)
	keyword_field = _add_input_field(vbox, "Keywords:", PackedStringArray_to_comma_string(sfx.keywords), func(new_text: String):
		sfx.keywords = comma_string_to_packed(new_text)
		_commit_change()
		_refresh_current_list_item()
	)
	keyword_field.tooltip_text = KEYWORDS_TOOLTIP

	_add_slider_field(vbox, "Volume (dB):", sfx.volume_db, -50.0, 20.0, 0.5, func(val: float):
		sfx.volume_db = val
		_commit_change()
	)
	_add_slider_field(vbox, "Pitch Scale:", sfx.pitch_scale, 0.5, 2.0, 0.05, func(val: float):
		sfx.pitch_scale = val
		_commit_change()
	)
	var var_sep := HSeparator.new()
	vbox.add_child(var_sep)
	_add_section_label(vbox, "Variation Settings")

	_add_checkbox_field(vbox, "Random Start Offset:", sfx.random_start_offset, func(pressed: bool):
		sfx.random_start_offset = pressed
		_commit_change()
	)
	_add_slider_field(vbox, "Pitch Randomness:", sfx.pitch_randomness, 0.0, 0.5, 0.01, func(val: float):
		sfx.pitch_randomness = val
		_commit_change()
	)

	var mode_hbox := HBoxContainer.new()
	var mode_lbl := Label.new()
	mode_lbl.text = "Variation Mode:"
	mode_lbl.custom_minimum_size = Vector2(160, 0)
	mode_hbox.add_child(mode_lbl)
	var mode_option := OptionButton.new()
	mode_option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mode_option.add_item("Sequential", SFX.VariationMode.SEQUENTIAL)
	mode_option.add_item("Random", SFX.VariationMode.RANDOM)
	mode_option.add_item("Random Without Repeats", SFX.VariationMode.RANDOM_WITHOUT_REPEATS)
	mode_option.select(sfx.variation_mode)
	mode_option.item_selected.connect(func(idx: int):
		sfx.variation_mode = mode_option.get_item_id(idx)
		_commit_change()
	)
	mode_hbox.add_child(mode_option)
	vbox.add_child(mode_hbox)

	var spatial_sep := HSeparator.new()
	vbox.add_child(spatial_sep)
	_add_section_label(vbox, "Spatial Settings")

	_add_slider_field(vbox, "Max Distance:", sfx.max_distance, 0.0, 4096.0, 1.0, func(val: float):
		sfx.max_distance = val
		_commit_change()
	)
	_add_slider_field(vbox, "2D Attenuation:", sfx.attenuation_2d, 0.0, 2.0, 0.05, func(val: float):
		sfx.attenuation_2d = val
		_commit_change()
	)
	_add_slider_field(vbox, "Panning Strength:", sfx.panning_strength, 0.0, 2.0, 0.05, func(val: float):
		sfx.panning_strength = val
		_commit_change()
	)

	var attenuation_hbox := HBoxContainer.new()
	var attenuation_lbl := Label.new()
	attenuation_lbl.text = "3D Attenuation:"
	attenuation_lbl.custom_minimum_size = Vector2(160, 0)
	attenuation_hbox.add_child(attenuation_lbl)
	var attenuation_option := OptionButton.new()
	attenuation_option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	attenuation_option.add_item("Inverse Distance", AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE)
	attenuation_option.add_item("Inverse Square", AudioStreamPlayer3D.ATTENUATION_INVERSE_SQUARE_DISTANCE)
	attenuation_option.add_item("Logarithmic", AudioStreamPlayer3D.ATTENUATION_LOGARITHMIC)
	attenuation_option.add_item("Disabled", AudioStreamPlayer3D.ATTENUATION_DISABLED)
	attenuation_option.select(sfx.attenuation_model_3d)
	attenuation_option.item_selected.connect(func(idx: int):
		sfx.attenuation_model_3d = attenuation_option.get_item_id(idx)
		_commit_change()
	)
	attenuation_hbox.add_child(attenuation_option)
	vbox.add_child(attenuation_hbox)

	var stream_sep := HSeparator.new()
	vbox.add_child(stream_sep)

	var stream_header := HBoxContainer.new()
	var stream_lbl := Label.new()
	stream_lbl.text = "Audio Streams (" + str(sfx.streams.size()) + ")"
	stream_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stream_header.add_child(stream_lbl)

	var add_stream_btn := Button.new()
	add_stream_btn.text = "+ Add Empty Stream"
	add_stream_btn.pressed.connect(func():
		sfx.streams.append(null)
		_commit_change()
		_populate_sfx_details(sfx)
		_refresh_current_list_item()
	)
	stream_header.add_child(add_stream_btn)
	vbox.add_child(stream_header)

	for i in range(sfx.streams.size()):
		var stream_index := i
		var stream_row := HBoxContainer.new()

		var idx_lbl := Label.new()
		idx_lbl.text = "#" + str(stream_index + 1)
		idx_lbl.custom_minimum_size = Vector2(35, 0)
		stream_row.add_child(idx_lbl)

		var up_btn := Button.new()
		up_btn.text = "▲"
		up_btn.disabled = (stream_index == 0)
		up_btn.pressed.connect(func():
			var temp = sfx.streams[stream_index]
			sfx.streams[stream_index] = sfx.streams[stream_index - 1]
			sfx.streams[stream_index - 1] = temp
			_commit_change()
			_populate_sfx_details(sfx)
		)
		stream_row.add_child(up_btn)

		var down_btn := Button.new()
		down_btn.text = "▼"
		down_btn.disabled = (stream_index == sfx.streams.size() - 1)
		down_btn.pressed.connect(func():
			var temp = sfx.streams[stream_index]
			sfx.streams[stream_index] = sfx.streams[stream_index + 1]
			sfx.streams[stream_index + 1] = temp
			_commit_change()
			_populate_sfx_details(sfx)
		)
		stream_row.add_child(down_btn)

		var name_lbl := Label.new()
		var current_stream = sfx.streams[stream_index]
		name_lbl.text = _stream_file_name(current_stream)
		name_lbl.custom_minimum_size = Vector2(140, 0)
		stream_row.add_child(name_lbl)

		var picker := EditorResourcePicker.new()
		picker.base_type = "AudioStream"
		picker.edited_resource = current_stream
		picker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		picker.resource_changed.connect(func(res):
			sfx.streams[stream_index] = res
			name_lbl.text = _stream_file_name(res)
			_commit_change()
			_set_preview_streams(sfx, null, null)
			_refresh_current_list_item()
		)
		stream_row.add_child(picker)

		var remove_btn := Button.new()
		remove_btn.text = "✕"
		remove_btn.pressed.connect(func():
			sfx.streams.remove_at(stream_index)
			_commit_change()
			_populate_sfx_details(sfx)
			_refresh_current_list_item()
		)
		stream_row.add_child(remove_btn)

		vbox.add_child(stream_row)

func _populate_music_details(music: Music) -> void:
	_clear_details()
	if not music:
		return

	var vbox := _make_details_scroll()
	_add_header(vbox, "Editing Music Track: " + (music.tag if not music.tag.is_empty() else "[Unnamed]"))
	_add_preview_controls(vbox, null, music, null)

	tag_field = _add_input_field(vbox, "Tag Name:", music.tag, func(new_text: String):
		music.tag = new_text
		_commit_change()
		_refresh_current_list_item()
	)
	keyword_field = _add_input_field(vbox, "Keywords:", PackedStringArray_to_comma_string(music.keywords), func(new_text: String):
		music.keywords = comma_string_to_packed(new_text)
		_commit_change()
		_refresh_current_list_item()
	)
	keyword_field.tooltip_text = KEYWORDS_TOOLTIP

	var type_hbox := HBoxContainer.new()
	var type_lbl := Label.new()
	type_lbl.text = "Playback Type:"
	type_lbl.custom_minimum_size = Vector2(160, 0)
	type_hbox.add_child(type_lbl)
	var type_option := OptionButton.new()
	type_option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	type_option.add_item("Normal", Music.PlaybackType.NORMAL)
	type_option.add_item("Intro / Loop / End", Music.PlaybackType.LOOPED)
	type_option.select(music.playback_type)
	type_option.item_selected.connect(func(idx: int):
		music.playback_type = type_option.get_item_id(idx)
		_commit_change()
		_set_preview_streams(null, music, null)
		_populate_music_details(music)
	)
	type_hbox.add_child(type_option)
	vbox.add_child(type_hbox)

	_add_slider_field(vbox, "Volume (dB):", music.volume_db, -50.0, 20.0, 0.5, func(val: float):
		music.volume_db = val
		_commit_change()
	)
	_add_slider_field(vbox, "Pitch Scale:", music.pitch_scale, 0.5, 2.0, 0.05, func(val: float):
		music.pitch_scale = val
		_commit_change()
	)

	var stream_sep := HSeparator.new()
	vbox.add_child(stream_sep)
	_add_section_label(vbox, "Music Streams")

	_add_resource_picker(vbox, "Main Stream:", music.stream, func(res):
		music.stream = res
		_commit_change()
		_set_preview_streams(null, music, null)
		_refresh_current_list_item()
	)

	if music.playback_type == Music.PlaybackType.LOOPED:
		_add_resource_picker(vbox, "Loop Stream:", music.loop_stream, func(res):
			music.loop_stream = res
			_commit_change()
			_set_preview_streams(null, music, null)
			_refresh_current_list_item()
		)
		_add_resource_picker(vbox, "End Stream:", music.end_stream, func(res):
			music.end_stream = res
			_commit_change()
			_set_preview_streams(null, music, null)
			_refresh_current_list_item()
		)

func _populate_room_tone_details(tone: RoomTone) -> void:
	_clear_details()
	if not tone:
		return

	var vbox := _make_details_scroll()
	_add_header(vbox, "Editing Room Tone: " + (tone.tag if not tone.tag.is_empty() else "[Unnamed]"))
	_add_preview_controls(vbox, null, null, tone)

	tag_field = _add_input_field(vbox, "Tag Name:", tone.tag, func(new_text: String):
		tone.tag = new_text
		_commit_change()
		_refresh_current_list_item()
	)
	keyword_field = _add_input_field(vbox, "Keywords:", PackedStringArray_to_comma_string(tone.keywords), func(new_text: String):
		tone.keywords = comma_string_to_packed(new_text)
		_commit_change()
		_refresh_current_list_item()
	)
	keyword_field.tooltip_text = KEYWORDS_TOOLTIP

	_add_slider_field(vbox, "Volume (dB):", tone.volume_db, -50.0, 20.0, 0.5, func(val: float):
		tone.volume_db = val
		_commit_change()
	)
	_add_slider_field(vbox, "Pitch Scale:", tone.pitch_scale, 0.5, 2.0, 0.05, func(val: float):
		tone.pitch_scale = val
		_commit_change()
	)

	var stream_sep := HSeparator.new()
	vbox.add_child(stream_sep)
	_add_section_label(vbox, "Room Tone Stream")

	_add_resource_picker(vbox, "Looping Stream:", tone.stream, func(res):
		tone.stream = res
		_commit_change()
		_set_preview_streams(null, null, tone)
		_refresh_current_list_item()
	)

# --- Preview Controls ---
func _add_preview_controls(vbox: VBoxContainer, sfx: SFX, music: Music, tone: RoomTone) -> void:
	_set_preview_streams(sfx, music, tone)

	var preview_hbox := HBoxContainer.new()
	vbox.add_child(preview_hbox)

	var preview_btn := Button.new()
	preview_btn.text = "▶ Preview"
	preview_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	preview_btn.pressed.connect(func(): _play_preview(0))
	preview_hbox.add_child(preview_btn)

	var stop_btn := Button.new()
	stop_btn.text = "⏹ Stop"
	stop_btn.pressed.connect(_invalidate_preview)
	preview_hbox.add_child(stop_btn)

	var prev_btn := Button.new()
	prev_btn.text = "◀"
	prev_btn.disabled = preview_streams.size() <= 1
	prev_btn.pressed.connect(func(): _step_preview(-1))
	preview_hbox.add_child(prev_btn)

	var next_btn := Button.new()
	next_btn.text = "▶"
	next_btn.disabled = preview_streams.size() <= 1
	next_btn.pressed.connect(func(): _step_preview(1))
	preview_hbox.add_child(next_btn)

	if sfx and preview_streams.size() > 1:
		var random_btn := Button.new()
		random_btn.text = "Random"
		random_btn.pressed.connect(func(): _play_preview(randi() % preview_streams.size()))
		preview_hbox.add_child(random_btn)

		var audition_btn := Button.new()
		audition_btn.text = "Play All"
		audition_btn.pressed.connect(_start_audition)
		preview_hbox.add_child(audition_btn)

	var loop_btn := CheckButton.new()
	loop_btn.text = "Loop"
	loop_btn.button_pressed = preview_loop
	loop_btn.toggled.connect(func(pressed: bool): preview_loop = pressed)
	preview_hbox.add_child(loop_btn)

func _set_preview_streams(sfx: SFX, music: Music, tone: RoomTone) -> void:
	preview_sfx = sfx
	preview_streams.clear()
	preview_stream_index = 0
	preview_offset = 0.0

	if sfx:
		for stream in sfx.streams:
			if stream:
				preview_streams.append(stream)
	elif music:
		if music.stream:
			preview_streams.append(music.stream)
		if music.playback_type == Music.PlaybackType.LOOPED:
			if music.loop_stream:
				preview_streams.append(music.loop_stream)
			if music.end_stream:
				preview_streams.append(music.end_stream)
	elif tone:
		if tone.stream:
			preview_streams.append(tone.stream)

func _play_preview(index: int) -> void:
	_play_preview_internal(index, true)

func _play_preview_internal(index: int, cancel_audition: bool) -> void:
	if preview_streams.is_empty() or not is_instance_valid(preview_player):
		return

	if cancel_audition:
		preview_token += 1
		preview_is_audition = false

	preview_stream_index = wrapi(index, 0, preview_streams.size())
	var stream: AudioStream = preview_streams[preview_stream_index]
	preview_offset = 0.0
	if preview_sfx and preview_sfx.random_start_offset and stream.get_length() > 0.5:
		preview_offset = randf_range(0.0, stream.get_length() - 0.5)

	preview_player.stream = stream
	var audio_def := _current_audio_def()
	if preview_sfx:
		preview_player.volume_db = preview_sfx.volume_db
		preview_player.pitch_scale = preview_sfx.pitch_scale + randf_range(-preview_sfx.pitch_randomness, preview_sfx.pitch_randomness)
	else:
		preview_player.volume_db = float(audio_def.get("volume_db")) if audio_def else 0.0
		preview_player.pitch_scale = float(audio_def.get("pitch_scale")) if audio_def else 1.0

	preview_player.play(preview_offset)
	_reset_meter()

func _current_audio_def() -> Resource:
	if not audio_library or not _is_valid_library_index(current_selected_index, active_tab):
		return null
	return _entries_for_tab(active_tab)[current_selected_index]

func _step_preview(direction: int) -> void:
	if preview_streams.is_empty():
		return
	_play_preview(preview_stream_index + direction)

func _start_audition() -> void:
	if preview_streams.size() < 2:
		return
	preview_token += 1
	preview_is_audition = true
	audition_index = 0
	audition_token = preview_token
	_play_preview_internal(audition_index, false)

func _on_preview_finished() -> void:
	if preview_is_audition and audition_token == preview_token:
		audition_index += 1
		if audition_index < preview_streams.size():
			_play_preview_internal(audition_index, false)
		else:
			preview_is_audition = false
			_reset_meter()
		return

	if preview_loop and not preview_streams.is_empty() and is_instance_valid(preview_player):
		preview_player.play(preview_offset)
		return

	_reset_meter()

func _invalidate_preview() -> void:
	preview_token += 1
	preview_is_audition = false
	if is_instance_valid(preview_player) and preview_player.playing:
		preview_player.stop()
	_reset_meter()

func _reset_meter() -> void:
	if is_instance_valid(level_meter):
		level_meter.reset()

# --- Small UI Builders ---
func _add_section_label(parent: Control, text: String) -> void:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", 14)
	parent.add_child(label)

func _add_input_field(parent: Control, label_text: String, current_value: String, callback: Callable) -> LineEdit:
	var hbox := HBoxContainer.new()
	var lbl := Label.new()
	lbl.text = label_text
	lbl.custom_minimum_size = Vector2(160, 0)
	hbox.add_child(lbl)

	var line_edit := LineEdit.new()
	line_edit.text = current_value
	line_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line_edit.text_changed.connect(callback)
	hbox.add_child(line_edit)
	parent.add_child(hbox)
	return line_edit

func _add_slider_field(parent: Control, label_text: String, current_value: float, min_val: float, max_val: float, step_val: float, callback: Callable) -> void:
	var hbox := HBoxContainer.new()
	var lbl := Label.new()
	lbl.text = label_text
	lbl.custom_minimum_size = Vector2(160, 0)
	hbox.add_child(lbl)

	var slider := HSlider.new()
	slider.min_value = min_val
	slider.max_value = max_val
	slider.step = step_val
	slider.value = current_value
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER

	var spin := SpinBox.new()
	spin.min_value = min_val
	spin.max_value = max_val
	spin.step = step_val
	spin.value = current_value
	spin.custom_minimum_size = Vector2(90, 0)

	slider.value_changed.connect(func(val: float):
		spin.set_value_no_signal(val)
		callback.call(val)
	)
	spin.value_changed.connect(func(val: float):
		slider.set_value_no_signal(val)
		callback.call(val)
	)

	hbox.add_child(slider)
	hbox.add_child(spin)
	parent.add_child(hbox)

func _add_checkbox_field(parent: Control, label_text: String, checked: bool, callback: Callable) -> CheckButton:
	var hbox := HBoxContainer.new()
	var label := Label.new()
	label.text = label_text
	label.custom_minimum_size = Vector2(160, 0)
	hbox.add_child(label)
	var checkbox := CheckButton.new()
	checkbox.button_pressed = checked
	checkbox.toggled.connect(callback)
	hbox.add_child(checkbox)
	parent.add_child(hbox)
	return checkbox

func _add_resource_picker(parent: Control, label_text: String, resource: Resource, callback: Callable) -> void:
	var hbox := HBoxContainer.new()
	var label := Label.new()
	label.text = label_text
	label.custom_minimum_size = Vector2(160, 0)
	hbox.add_child(label)

	var picker := EditorResourcePicker.new()
	picker.base_type = "AudioStream"
	picker.edited_resource = resource
	picker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	picker.resource_changed.connect(callback)
	hbox.add_child(picker)
	parent.add_child(hbox)

func _object_string(obj: Object, property: String) -> String:
	var value: Variant = obj.get(property)
	return str(value) if value != null else ""

func _stream_file_name(stream: AudioStream) -> String:
	if stream and not stream.resource_path.is_empty():
		return stream.resource_path.get_file()
	return "[No File Assigned]"

func PackedStringArray_to_comma_string(values: PackedStringArray) -> String:
	return ", ".join(values)

func comma_string_to_packed(value: String) -> PackedStringArray:
	var result := PackedStringArray()
	for part in value.split(",", false):
		var trimmed := part.strip_edges()
		if not trimmed.is_empty():
			result.append(trimmed)
	return result
