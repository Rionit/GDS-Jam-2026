extends Node

## Stages of a looping music track.
enum BgmPhase {
	NONE, ## No background music is active.
	INTRO, ## The intro stream is playing before the main loop.
	LOOP, ## The main loop stream is playing.
	END, ## The outro stream is playing after a fade-out.
}

## Emitted when an SFX player starts. [code]player[/code] is the newly created AudioStreamPlayer node.
signal sfx_played(tag: String, player: Node)
## Emitted when a non-looping SFX finishes, or when any SFX is stopped manually.
signal sfx_stopped(tag: String)
## Emitted when a new BGM tag starts playing.
signal bgm_started(tag: String)
## Emitted after BGM has fully stopped, including any outro or fade-out.
signal bgm_stopped(tag: String)
## Emitted when BGM playback is paused.
signal bgm_paused(tag: String)
## Emitted when BGM playback resumes.
signal bgm_resumed(tag: String)
## Emitted whenever playback moves to a new [code]BgmPhase[/code].
signal bgm_phase_changed(tag: String, phase: BgmPhase)
## Emitted when a new room tone starts playing.
signal room_tone_started(tag: String)
## Emitted after the room tone has fully stopped, including any fade-out.
signal room_tone_stopped(tag: String)
## Emitted when room tone playback is paused.
signal room_tone_paused(tag: String)
## Emitted when room tone playback resumes.
signal room_tone_resumed(tag: String)
## Emitted after a bus volume changes; [code]linear[/code] is in the 0.0 to 1.0 range.
signal bus_volume_changed(bus_name: String, linear: float)

## Tagged SFX and music definitions. Falls back to [code]Constants.AUDIO_LIBRARY_PATH[/code] when unset.
@export var audio_library: AudioLibrary

@export_category("Audio Buses")
## Name of the audio bus used for the master volume.
@export var master_bus: String = "Master"
## Name of the audio bus used for SFX players.
@export var sfx_bus: String = "SFX"
## Name of the audio bus used for BGM players.
@export var bgm_bus: String = "Music"
## Name of the audio bus used for room tone players.
@export var room_tone_bus: String = "RoomTone"

## SFX player nodes currently tracked by the manager.
var active_sfx_players: Array[Node] = []

# Dual BGM players for smooth crossfading
var bgm_player_1: AudioStreamPlayer
var bgm_player_2: AudioStreamPlayer
var active_bgm_player: AudioStreamPlayer
var bgm_tween: Tween
var _bgm_request_id: int = 0
var bgm_tag: String = ""
var bgm_music_def: Music
var bgm_phase: BgmPhase = BgmPhase.NONE
var bgm_is_paused: bool = false

const ROOM_TONE_SILENCE_DB: float = -80.0
# db_to_linear(ROOM_TONE_SILENCE_DB), used as the floor for gain-based fades.
const ROOM_TONE_SILENCE_LINEAR: float = 0.0001

# Dual room tone players for smooth crossfading
var room_tone_player_1: AudioStreamPlayer
var room_tone_player_2: AudioStreamPlayer
var active_room_tone_player: AudioStreamPlayer
var room_tone_tween: Tween
var _room_tone_request_id: int = 0
var room_tone_tag: String = ""
var room_tone_def: RoomTone
var room_tone_is_paused: bool = false
var _room_tone_stopping: bool = false

# Stack of active zone requests: [{tag: String, source: Object, fade_duration: float}]
var _room_tone_stack: Array[Dictionary] = []

func _ready() -> void:
	if not audio_library:
		var fallback_path := Constants.AUDIO_LIBRARY_PATH
		if ResourceLoader.exists(fallback_path):
			audio_library = load(fallback_path) as AudioLibrary
		else:
			push_warning("No AudioLibrary assigned to AudioManager.")

	_warn_if_bus_missing(master_bus)
	_warn_if_bus_missing(sfx_bus)
	_warn_if_bus_missing(bgm_bus)
	_warn_if_bus_missing(room_tone_bus)

	# Initialize BGM crossfading players programmatically for plug-and-play ease
	bgm_player_1 = AudioStreamPlayer.new()
	bgm_player_1.bus = bgm_bus
	add_child(bgm_player_1)

	bgm_player_2 = AudioStreamPlayer.new()
	bgm_player_2.bus = bgm_bus
	add_child(bgm_player_2)

	bgm_player_1.finished.connect(func(): _on_bgm_player_finished(bgm_player_1))
	bgm_player_2.finished.connect(func(): _on_bgm_player_finished(bgm_player_2))

	active_bgm_player = bgm_player_1

	# Initialize room tone players the same way, on their own bus
	room_tone_player_1 = AudioStreamPlayer.new()
	room_tone_player_1.bus = room_tone_bus
	add_child(room_tone_player_1)

	room_tone_player_2 = AudioStreamPlayer.new()
	room_tone_player_2.bus = room_tone_bus
	add_child(room_tone_player_2)

	room_tone_player_1.finished.connect(func(): _on_room_tone_player_finished(room_tone_player_1))
	room_tone_player_2.finished.connect(func(): _on_room_tone_player_finished(room_tone_player_2))

	active_room_tone_player = room_tone_player_1
	load_audio_settings()

func _warn_if_bus_missing(bus_name: String) -> void:
	if AudioServer.get_bus_index(bus_name) == -1:
		push_warning("Audio bus [" + bus_name + "] not found in AudioBusLayout.")

# --- Lookup Helpers ---
func _get_audio_sfx(_tag: String) -> SFX:
	if not _tag:
		printerr("No tag provided, cannot get sound effect!")
		return null

	if not audio_library:
		printerr("No AudioLibrary assigned to AudioManager!")
		return null

	for sound in audio_library.sound_effects:
		if sound and sound.tag == _tag:
			return sound

	printerr("Sound with tag [", _tag, "] not found!")
	return null

func _get_audio_music(_tag: String) -> Music:
	if not _tag:
		printerr("No tag provided, cannot get music track!")
		return null

	if not audio_library:
		printerr("No AudioLibrary assigned to AudioManager!")
		return null

	for track in audio_library.music_tracks:
		if track and track.tag == _tag:
			return track

	printerr("Music track with tag [", _tag, "] not found!")
	return null

func _get_audio_room_tone(_tag: String) -> RoomTone:
	if not _tag:
		printerr("No tag provided, cannot get room tone!")
		return null

	if not audio_library:
		printerr("No AudioLibrary assigned to AudioManager!")
		return null

	for tone in audio_library.room_tones:
		if tone and tone.tag == _tag:
			return tone

	printerr("Room tone with tag [", _tag, "] not found!")
	return null

# --- SFX Playback & Control ---
## Plays a tagged sound effect and returns its player, or [code]null[/code] if the tag or stream is invalid.
##
## Non-looping players free themselves when they finish. Looping players stay in
## [code]active_sfx_players[/code] until stopped. Variation, pitch randomness,
## volume, and optional random start offset come from the [code]SFX[/code] resource.
func play_sfx(_tag: String) -> AudioStreamPlayer:
	var sound_def: SFX = _get_audio_sfx(_tag)
	if not sound_def:
		return null

	var stream: AudioStream = sound_def.get_next_stream()
	if not stream:
		return null

	var player := AudioStreamPlayer.new()
	_prepare_sfx_player(player, sound_def, _tag, stream)

	var parent_node = get_tree().current_scene
	if not parent_node:
		parent_node = get_tree().root
	parent_node.add_child(player)

	var from_position := _random_start_offset(sound_def, stream)
	_start_registered_sfx(player, from_position, _tag, sound_def.is_looping())
	return player

## Plays a tagged SFX with 2D panning and attenuation.
##
## Pass a [code]Node2D[/code] to parent the player to that node at its local
## origin, or a [code]Vector2[/code] to place it at that global position in the
## current scene. Returns [code]null[/code] for an invalid tag, stream, or position.
func play_sfx_at_2d(_tag: String, position: Variant) -> AudioStreamPlayer2D:
	var parent_node: Node
	var target_position: Variant = Vector2.ZERO
	var use_global_position := true

	if position is Node2D:
		parent_node = position
		use_global_position = false
	elif position is Vector2:
		parent_node = get_tree().current_scene if get_tree().current_scene else get_tree().root
		target_position = position
	else:
		printerr("play_sfx_at_2d expects a Node2D or Vector2, got type ", typeof(position))
		return null

	return _play_positional_sfx(_tag, target_position, AudioStreamPlayer2D, parent_node, use_global_position) as AudioStreamPlayer2D

## Plays a tagged SFX with 3D panning and attenuation.
##
## Pass a [code]Node3D[/code] to parent the player to that node at its local
## origin, or a [code]Vector3[/code] to place it at that global position in the
## current scene. Returns [code]null[/code] for an invalid tag, stream, or position.
func play_sfx_at_3d(_tag: String, position: Variant) -> AudioStreamPlayer3D:
	var parent_node: Node
	var target_position: Variant = Vector3.ZERO
	var use_global_position := true

	if position is Node3D:
		parent_node = position
		use_global_position = false
	elif position is Vector3:
		parent_node = get_tree().current_scene if get_tree().current_scene else get_tree().root
		target_position = position
	else:
		printerr("play_sfx_at_3d expects a Node3D or Vector3, got type ", typeof(position))
		return null

	return _play_positional_sfx(_tag, target_position, AudioStreamPlayer3D, parent_node, use_global_position) as AudioStreamPlayer3D

func _play_positional_sfx(_tag: String, target_position: Variant, player_class, parent_node: Node, use_global_position: bool = true) -> Node:
	if not is_instance_valid(parent_node):
		return null

	var sound_def: SFX = _get_audio_sfx(_tag)
	if not sound_def:
		return null

	var stream: AudioStream = sound_def.get_next_stream()
	if not stream:
		return null

	var player = player_class.new()
	_prepare_sfx_player(player, sound_def, _tag, stream)
	_apply_spatial_settings(player, sound_def)

	parent_node.add_child.call_deferred(player)

	var from_position := _random_start_offset(sound_def, stream)
	if player.is_inside_tree():
		_apply_player_position(player, target_position, use_global_position)
		_start_registered_sfx(player, from_position, _tag, sound_def.is_looping())
	else:
		player.tree_entered.connect(func():
			if is_instance_valid(player) and is_instance_valid(parent_node):
				_apply_player_position(player, target_position, use_global_position)
				_start_registered_sfx(player, from_position, _tag, sound_def.is_looping())
		, CONNECT_ONE_SHOT)

	return player

func _prepare_sfx_player(player, sound_def: SFX, tag: String, stream: AudioStream) -> void:
	player.stream = stream
	player.volume_db = sound_def.volume_db
	player.pitch_scale = sound_def.pitch_scale + randf_range(-sound_def.pitch_randomness, sound_def.pitch_randomness)
	player.bus = sfx_bus

	active_sfx_players.append(player)
	player.set_meta("sfx_tag", tag)
	player.set_meta("looping", sound_def.is_looping())
	player.set_meta("stopping", false)
	player.tree_exiting.connect(func():
		active_sfx_players.erase(player)
	)

func _start_registered_sfx(player, from_position: float, tag: String, loop: bool) -> void:
	player.connect("finished", func():
		_on_sfx_finished(player, tag, loop, from_position)
	)
	player.play(from_position)
	sfx_played.emit(tag, player)

func _on_sfx_finished(player, tag: String, loop: bool, from_position: float) -> void:
	if not is_instance_valid(player):
		return
	if player.get_meta("stopping", false):
		return

	if loop:
		player.play(from_position)
	else:
		active_sfx_players.erase(player)
		player.queue_free()
		sfx_stopped.emit(tag)

func _random_start_offset(sound_def: SFX, stream: AudioStream) -> float:
	if sound_def.random_start_offset and stream.get_length() > 0.5:
		return randf_range(0.0, stream.get_length() - 0.5)
	return 0.0

func _apply_player_position(player: Node, target_position: Variant, use_global_position: bool) -> void:
	if use_global_position:
		player.set("global_position", target_position)
	else:
		player.set("position", target_position)

func _apply_spatial_settings(player, sound_def: SFX) -> void:
	if player is AudioStreamPlayer2D:
		player.max_distance = sound_def.max_distance
		player.attenuation = sound_def.attenuation_2d
		player.panning_strength = sound_def.panning_strength
	elif player is AudioStreamPlayer3D:
		player.max_distance = sound_def.max_distance
		player.attenuation_model = sound_def.attenuation_model_3d
		player.panning_strength = sound_def.panning_strength

## Stops and frees a player returned by [code]play_sfx()[/code] or its positional variants.
##
## Emits [code]sfx_stopped[/code] when the player has a tag. Invalid or unrelated
## nodes are ignored.
func stop_sfx(player: Node) -> void:
	if not is_instance_valid(player):
		return
	if not (player is AudioStreamPlayer or player is AudioStreamPlayer2D or player is AudioStreamPlayer3D):
		return

	var tag := str(player.get_meta("sfx_tag", ""))
	player.set_meta("stopping", true)
	if player.playing:
		player.call("stop")
	active_sfx_players.erase(player)
	player.queue_free()
	if not tag.is_empty():
		sfx_stopped.emit(tag)

## Stops all tracked SFX players.
##
## Looping effects are skipped unless [code]include_looping[/code] is [code]true[/code].
func stop_all_sfx(include_looping: bool = false) -> void:
	for player in active_sfx_players.duplicate():
		if not is_instance_valid(player):
			active_sfx_players.erase(player)
			continue
		if not include_looping and player.get_meta("looping", false):
			continue
		stop_sfx(player)

# --- Smooth BGM Crossfading System ---
## Starts or crossfades to tagged background music.
##
## An empty [code]tag[/code] calls [code]stop_bgm()[/code]. Looped tracks can
## define intro, loop, and outro streams; transitions emit
## [code]bgm_started[/code] and [code]bgm_phase_changed[/code]. Calling this with
## the already-playing tag is ignored unless that track is in its END phase.
func play_bgm(tag: String, fade_duration: float = 1.0) -> void:
	if tag.is_empty():
		stop_bgm(fade_duration)
		return

	var music_def: Music = _get_audio_music(tag)
	if not music_def or not music_def.stream:
		return
	if not bgm_player_1 or not bgm_player_2:
		return

	for player in [bgm_player_1, bgm_player_2]:
		if player and player.playing and player.volume_db > -79.9 and player.has_meta("current_tag") and player.get_meta("current_tag") == tag and bgm_phase != BgmPhase.END:
			return

	_cancel_bgm_tween()
	_bgm_request_id += 1
	var request_id := _bgm_request_id

	var old_player := active_bgm_player
	var new_player := bgm_player_2 if old_player == bgm_player_1 else bgm_player_1
	if new_player.playing:
		new_player.stop()

	var initial_stream := music_def.stream
	var initial_phase := BgmPhase.LOOP
	if music_def.playback_type == Music.PlaybackType.LOOPED and music_def.stream:
		if music_def.loop_stream:
			initial_phase = BgmPhase.INTRO
		else:
			initial_phase = BgmPhase.LOOP

	new_player.stream = initial_stream
	new_player.pitch_scale = music_def.pitch_scale
	new_player.volume_db = -80.0
	new_player.stream_paused = false
	new_player.set_meta("current_tag", tag)
	new_player.set_meta("stopping", false)
	active_bgm_player = new_player
	bgm_tag = tag
	bgm_music_def = music_def
	bgm_is_paused = false
	new_player.play()

	_set_bgm_phase(initial_phase)
	bgm_started.emit(tag)

	bgm_tween = create_tween().set_parallel(true).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	if old_player and old_player.playing:
		bgm_tween.tween_property(old_player, "volume_db", -80.0, fade_duration)
	bgm_tween.tween_property(new_player, "volume_db", music_def.volume_db, fade_duration)
	bgm_tween.set_parallel(false)
	bgm_tween.tween_callback(func():
		_finish_bgm_fade(request_id, old_player, new_player)
	)

## Fades out the current BGM, optionally playing the track's outro stream.
##
## When the outro finishes, state is cleared and [code]bgm_stopped[/code] is
## emitted. Set [code]hard_stop[/code] to skip the fade and outro and clear
## immediately.
func stop_bgm(fade_duration: float = 1.0, hard_stop: bool = false) -> void:
	if bgm_phase == BgmPhase.END and not hard_stop:
		stop_bgm(0.0, true)
		return

	if hard_stop:
		_clear_bgm_state(true)
		return

	var has_playing_player := false
	for player in [bgm_player_1, bgm_player_2]:
		if player and player.playing:
			has_playing_player = true
			break
	if not has_playing_player:
		return

	_cancel_bgm_tween()
	_bgm_request_id += 1
	var request_id := _bgm_request_id

	bgm_tween = create_tween().set_parallel(true).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	for player in [bgm_player_1, bgm_player_2]:
		if player and player.playing:
			bgm_tween.tween_property(player, "volume_db", -80.0, fade_duration)

	bgm_tween.set_parallel(false)
	bgm_tween.tween_callback(func():
		_on_bgm_fade_out_finished(request_id)
	)

## Pauses both BGM players and emits [code]bgm_paused[/code].
func pause_bgm() -> void:
	if bgm_is_paused:
		return
	bgm_is_paused = true
	for player in [bgm_player_1, bgm_player_2]:
		if player:
			player.stream_paused = true
	if not bgm_tag.is_empty():
		bgm_paused.emit(bgm_tag)

## Resumes paused BGM players and emits [code]bgm_resumed[/code].
func resume_bgm() -> void:
	if not bgm_is_paused:
		return
	bgm_is_paused = false
	for player in [bgm_player_1, bgm_player_2]:
		if player:
			player.stream_paused = false
	if not bgm_tag.is_empty():
		bgm_resumed.emit(bgm_tag)

## Returns the tag of the current BGM, or an empty string when none is active.
func get_current_bgm_tag() -> String:
	return bgm_tag

## Returns the current [code]BgmPhase[/code].
func get_bgm_phase() -> BgmPhase:
	return bgm_phase

## Returns [code]true[/code] when BGM is active and not paused.
func is_bgm_playing() -> bool:
	if bgm_phase == BgmPhase.NONE or bgm_is_paused:
		return false
	return (bgm_player_1 and bgm_player_1.playing) or (bgm_player_2 and bgm_player_2.playing)

## Returns [code]true[/code] when BGM playback is paused.
func is_bgm_paused() -> bool:
	return bgm_is_paused

func _set_bgm_phase(phase: BgmPhase) -> void:
	bgm_phase = phase
	bgm_phase_changed.emit(bgm_tag, phase)

func _on_bgm_player_finished(player: AudioStreamPlayer) -> void:
	if player != active_bgm_player or not bgm_music_def:
		return
	if player.get_meta("stopping", false):
		return

	match bgm_phase:
		BgmPhase.INTRO:
			if bgm_music_def.playback_type == Music.PlaybackType.LOOPED and bgm_music_def.loop_stream:
				player.stream = bgm_music_def.loop_stream
			player.play()
			_set_bgm_phase(BgmPhase.LOOP)
		BgmPhase.LOOP:
			player.play()
		BgmPhase.END:
			if player.get_meta("end_request_id", -1) == _bgm_request_id:
				_finalize_bgm_stop()
		BgmPhase.NONE:
			pass

func _on_bgm_fade_out_finished(request_id: int) -> void:
	if request_id != _bgm_request_id:
		return

	for player in [bgm_player_1, bgm_player_2]:
		if player and player != active_bgm_player:
			player.stop()
			if player.has_meta("current_tag"):
				player.remove_meta("current_tag")

	if bgm_music_def and bgm_music_def.playback_type == Music.PlaybackType.LOOPED and bgm_music_def.end_stream and active_bgm_player:
		active_bgm_player.stream = bgm_music_def.end_stream
		active_bgm_player.volume_db = bgm_music_def.volume_db
		active_bgm_player.stream_paused = false
		active_bgm_player.set_meta("stopping", false)
		active_bgm_player.set_meta("end_request_id", request_id)
		active_bgm_player.play()
		_set_bgm_phase(BgmPhase.END)
	else:
		_finalize_bgm_stop()

func _finalize_bgm_stop() -> void:
	_clear_bgm_state(true)

func _clear_bgm_state(emit_stopped: bool) -> void:
	var stopped_tag := bgm_tag

	_cancel_bgm_tween()
	_bgm_request_id += 1

	for player in [bgm_player_1, bgm_player_2]:
		if not player:
			continue
		player.set_meta("stopping", true)
		player.stop()
		player.stream_paused = false
		if player.has_meta("current_tag"):
			player.remove_meta("current_tag")
		if player.has_meta("end_request_id"):
			player.remove_meta("end_request_id")
		player.set_meta("stopping", false)

	bgm_tag = ""
	bgm_music_def = null
	bgm_phase = BgmPhase.NONE
	bgm_is_paused = false
	active_bgm_player = bgm_player_1
	bgm_tween = null

	if emit_stopped and not stopped_tag.is_empty():
		bgm_stopped.emit(stopped_tag)

func _cancel_bgm_tween() -> void:
	if is_instance_valid(bgm_tween) and bgm_tween.is_running():
		bgm_tween.kill()
	bgm_tween = null

func _finish_bgm_fade(request_id: int, old_player: AudioStreamPlayer, new_player: AudioStreamPlayer) -> void:
	if request_id != _bgm_request_id:
		return

	if is_instance_valid(old_player) and old_player != new_player:
		old_player.stop()
		if old_player.has_meta("current_tag"):
			old_player.remove_meta("current_tag")

	if is_instance_valid(new_player):
		active_bgm_player = new_player

	bgm_tween = null

# --- Room Tone Crossfading System ---
## Returns the current linear gain of a room tone player, with a silence floor.
func _room_tone_gain(player: AudioStreamPlayer) -> float:
	if not player or not player.playing:
		return ROOM_TONE_SILENCE_LINEAR
	return maxf(db_to_linear(player.volume_db), ROOM_TONE_SILENCE_LINEAR)

## Starts or crossfades to a tagged room tone on the RoomTone bus.
##
## Room tones are single looping beds: unlike BGM there are no intro/loop/outro
## phases. Crossfading uses two players and an equal-power gain curve so both
## beds stay audible for the whole transition instead of dipping through
## silence at the midpoint. An empty [code]tag[/code] calls
## [code]stop_room_tone()[/code]. Calling this with the already-playing tag is
## ignored.
func play_room_tone(tag: String, fade_duration: float = 1.0) -> void:
	if tag.is_empty():
		stop_room_tone(fade_duration)
		return

	var tone_def: RoomTone = _get_audio_room_tone(tag)
	if not tone_def or not tone_def.stream:
		return
	if not room_tone_player_1 or not room_tone_player_2:
		return

	if not _room_tone_stopping and active_room_tone_player and active_room_tone_player.playing and active_room_tone_player.volume_db > -79.9 and active_room_tone_player.get_meta("current_tag", "") == tag:
		return

	_cancel_room_tone_tween()
	_room_tone_request_id += 1
	var request_id := _room_tone_request_id

	var old_player := active_room_tone_player
	var new_player := room_tone_player_2 if old_player == room_tone_player_1 else room_tone_player_1
	if new_player.playing:
		new_player.stop()

	new_player.stream = tone_def.stream
	new_player.pitch_scale = tone_def.pitch_scale
	new_player.volume_db = -80.0
	new_player.stream_paused = false
	new_player.set_meta("current_tag", tag)
	new_player.set_meta("stopping", false)
	active_room_tone_player = new_player
	room_tone_tag = tag
	room_tone_def = tone_def
	room_tone_is_paused = false
	_room_tone_stopping = false
	new_player.play()

	room_tone_started.emit(tag)

	var old_gain := _room_tone_gain(old_player)
	var new_gain := maxf(db_to_linear(tone_def.volume_db), ROOM_TONE_SILENCE_LINEAR)

	# Instant switch: no tween needed, still finish the handoff immediately.
	if fade_duration <= 0.0:
		if is_instance_valid(old_player) and old_player.playing:
			old_player.volume_db = ROOM_TONE_SILENCE_DB
		new_player.volume_db = tone_def.volume_db
		_finish_room_tone_fade(request_id, old_player, new_player)
		return

	# One tween drives both gains from the same weight, so the fade-in starts
	# on the exact frame the fade-out starts. cos/sin keep the combined power
	# roughly constant; tweening volume_db directly would dive to -40 dB at
	# the midpoint and sound like two sequential fades.
	room_tone_tween = create_tween().set_parallel(true).set_trans(Tween.TRANS_LINEAR)
	room_tone_tween.tween_method(func(weight: float):
		var angle := weight * PI * 0.5
		var old_amplitude := maxf(old_gain * cos(angle), ROOM_TONE_SILENCE_LINEAR)
		var new_amplitude := maxf(new_gain * sin(angle), ROOM_TONE_SILENCE_LINEAR)
		if is_instance_valid(old_player) and old_player.playing:
			old_player.volume_db = linear_to_db(old_amplitude)
		if is_instance_valid(new_player):
			new_player.volume_db = linear_to_db(new_amplitude)
	, 0.0, 1.0, fade_duration)
	room_tone_tween.set_parallel(false)
	room_tone_tween.tween_callback(func():
		_finish_room_tone_fade(request_id, old_player, new_player)
	)

## Fades out the current room tone and emits [code]room_tone_stopped[/code].
##
## Set [code]hard_stop[/code] to skip the fade and clear immediately.
func stop_room_tone(fade_duration: float = 1.0, hard_stop: bool = false) -> void:
	if hard_stop:
		_clear_room_tone_state(true)
		return

	var has_playing_player := false
	for player in [room_tone_player_1, room_tone_player_2]:
		if player and player.playing:
			has_playing_player = true
			break
	if not has_playing_player:
		return

	_cancel_room_tone_tween()
	_room_tone_request_id += 1
	var request_id := _room_tone_request_id
	_room_tone_stopping = true

	for player in [room_tone_player_1, room_tone_player_2]:
		if player:
			player.set_meta("stopping", true)

	room_tone_tween = create_tween().set_parallel(true).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	for player in [room_tone_player_1, room_tone_player_2]:
		if player and player.playing:
			room_tone_tween.tween_property(player, "volume_db", -80.0, fade_duration)
	room_tone_tween.set_parallel(false)
	room_tone_tween.tween_callback(func():
		_on_room_tone_fade_out_finished(request_id)
	)

## Pauses both room tone players and emits [code]room_tone_paused[/code].
func pause_room_tone() -> void:
	if room_tone_is_paused:
		return
	room_tone_is_paused = true
	for player in [room_tone_player_1, room_tone_player_2]:
		if player:
			player.stream_paused = true
	if not room_tone_tag.is_empty():
		room_tone_paused.emit(room_tone_tag)

## Resumes paused room tone players and emits [code]room_tone_resumed[/code].
func resume_room_tone() -> void:
	if not room_tone_is_paused:
		return
	room_tone_is_paused = false
	for player in [room_tone_player_1, room_tone_player_2]:
		if player:
			player.stream_paused = false
	if not room_tone_tag.is_empty():
		room_tone_resumed.emit(room_tone_tag)

## Returns the tag of the current room tone, or an empty string when none is active.
func get_current_room_tone_tag() -> String:
	return room_tone_tag

## Returns [code]true[/code] when a room tone is active and not paused.
func is_room_tone_playing() -> bool:
	if room_tone_tag.is_empty() or room_tone_is_paused:
		return false
	return (room_tone_player_1 and room_tone_player_1.playing) or (room_tone_player_2 and room_tone_player_2.playing)

## Returns [code]true[/code] when room tone playback is paused.
func is_room_tone_paused() -> bool:
	return room_tone_is_paused

# --- Room Tone Zone Stack ---
## Adds a zone request to the room tone stack and crossfades to its tag.
##
## Entries are keyed by [code]source[/code] (usually the trigger area) so
## duplicate enter signals are ignored. The most recently pushed entry wins.
func push_room_tone(tag: String, fade_duration: float = 1.0, source: Object = null) -> void:
	if tag.is_empty():
		return

	for entry in _room_tone_stack:
		if str(entry.get("tag", "")) == tag and entry.get("source", null) == source:
			return

	_room_tone_stack.append({"tag": tag, "source": source, "fade_duration": fade_duration})
	_apply_top_room_tone()

## Removes all stack entries belonging to [code]source[/code] and restores the
## previous room tone, or fades to silence when the stack becomes empty.
func pop_room_tone(source: Object) -> void:
	if source == null:
		return

	var fade_duration := 1.0
	for i in range(_room_tone_stack.size() - 1, -1, -1):
		if _room_tone_stack[i].get("source", null) == source:
			fade_duration = float(_room_tone_stack[i].get("fade_duration", 1.0))
			_room_tone_stack.remove_at(i)

	_apply_top_room_tone(fade_duration)

## Removes all stack entries with the given tag and restores the previous tone.
func pop_room_tone_tag(tag: String) -> void:
	var fade_duration := 1.0
	for i in range(_room_tone_stack.size() - 1, -1, -1):
		if str(_room_tone_stack[i].get("tag", "")) == tag:
			fade_duration = float(_room_tone_stack[i].get("fade_duration", 1.0))
			_room_tone_stack.remove_at(i)

	_apply_top_room_tone(fade_duration)

## Clears all zone requests and fades out the current room tone.
func clear_room_tone_stack(fade_duration: float = 1.0) -> void:
	_room_tone_stack.clear()
	_apply_top_room_tone(fade_duration)

## Returns a copy of the active zone requests for HUDs and debugging.
func get_room_tone_stack() -> Array[Dictionary]:
	var copy: Array[Dictionary] = []
	for entry in _room_tone_stack:
		copy.append(entry.duplicate(true))
	return copy

## Returns the number of active zone requests.
func get_room_tone_stack_size() -> int:
	return _room_tone_stack.size()

func _apply_top_room_tone(default_fade: float = 1.0) -> void:
	if _room_tone_stack.is_empty():
		stop_room_tone(default_fade)
		return

	var top: Dictionary = _room_tone_stack[_room_tone_stack.size() - 1]
	play_room_tone(str(top.get("tag", "")), float(top.get("fade_duration", default_fade)))

func _on_room_tone_player_finished(player: AudioStreamPlayer) -> void:
	if player != active_room_tone_player:
		return
	if player.get_meta("stopping", false):
		return
	# Restart non-looping imports so they still behave like a continuous bed.
	player.play()

func _on_room_tone_fade_out_finished(request_id: int) -> void:
	if request_id != _room_tone_request_id:
		return
	_clear_room_tone_state(true)

func _clear_room_tone_state(emit_stopped: bool) -> void:
	var stopped_tag := room_tone_tag

	_cancel_room_tone_tween()
	_room_tone_request_id += 1

	for player in [room_tone_player_1, room_tone_player_2]:
		if not player:
			continue
		player.set_meta("stopping", true)
		player.stop()
		player.stream_paused = false
		if player.has_meta("current_tag"):
			player.remove_meta("current_tag")
		player.set_meta("stopping", false)

	room_tone_tag = ""
	room_tone_def = null
	room_tone_is_paused = false
	_room_tone_stopping = false
	active_room_tone_player = room_tone_player_1
	room_tone_tween = null

	if emit_stopped and not stopped_tag.is_empty():
		room_tone_stopped.emit(stopped_tag)

func _cancel_room_tone_tween() -> void:
	if is_instance_valid(room_tone_tween) and room_tone_tween.is_running():
		room_tone_tween.kill()
	room_tone_tween = null

func _finish_room_tone_fade(request_id: int, old_player: AudioStreamPlayer, new_player: AudioStreamPlayer) -> void:
	if request_id != _room_tone_request_id:
		return

	if is_instance_valid(old_player) and old_player != new_player:
		old_player.stop()
		if old_player.has_meta("current_tag"):
			old_player.remove_meta("current_tag")

	if is_instance_valid(new_player):
		active_room_tone_player = new_player

	room_tone_tween = null

# --- Bus Volume Helpers (Linear to dB for Options Menus) ->
## Sets an audio bus volume from a linear 0.0 to 1.0 value.
##
## Values are clamped. [code]0.0[/code] maps to -80 dB; higher values are
## converted with [code]linear_to_db()[/code]. Emits [code]bus_volume_changed[/code].
func set_bus_volume_linear(bus_name: String, linear_value: float) -> void:
	var bus_idx = AudioServer.get_bus_index(bus_name)
	if bus_idx == -1:
		printerr("Audio bus [", bus_name, "] not found!")
		return

	var clamped := clampf(linear_value, 0.0, 1.0)
	var db_value = linear_to_db(clamp(clamped, 0.0001, 1.0)) if clamped > 0.0 else -80.0
	AudioServer.set_bus_volume_db(bus_idx, db_value)
	bus_volume_changed.emit(bus_name, clamped)

## Returns an audio bus volume as a linear 0.0 to 1.0 value, or [code]0.0[/code] if the bus is missing.
func get_bus_volume_linear(bus_name: String) -> float:
	var bus_idx = AudioServer.get_bus_index(bus_name)
	if bus_idx == -1:
		printerr("Audio bus [", bus_name, "] not found!")
		return 0.0

	return db_to_linear(AudioServer.get_bus_volume_db(bus_idx))

## Saves the configured master, SFX, Music, and RoomTone bus volumes to [code]Constants.AUDIO_SETTINGS_PATH[/code].
##
## Buses that do not exist in the current layout are skipped. Call this from
## settings UI handlers after changing a volume.
func save_audio_settings() -> void:
	var config := ConfigFile.new()
	for bus_name in [master_bus, sfx_bus, bgm_bus, room_tone_bus]:
		if AudioServer.get_bus_index(bus_name) != -1:
			config.set_value("volumes", bus_name, get_bus_volume_linear(bus_name))
	config.save(Constants.AUDIO_SETTINGS_PATH)

## Loads saved bus volumes from [code]Constants.AUDIO_SETTINGS_PATH[/code].
##
## Called automatically on ready. Missing or invalid files are ignored.
func load_audio_settings() -> void:
	var config := ConfigFile.new()
	if config.load(Constants.AUDIO_SETTINGS_PATH) != OK:
		return
	for bus_name in config.get_section_keys("volumes"):
		set_bus_volume_linear(bus_name, float(config.get_value("volumes", bus_name, 1.0)))
