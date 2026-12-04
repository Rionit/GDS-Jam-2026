@tool
extends ItemList
class_name AudioFileDropList

signal files_dropped(files: PackedStringArray)

const AUDIO_EXTENSIONS: Array[String] = [".wav", ".ogg", ".mp3"]

func _can_drop_data(at_position: Vector2, data: Variant) -> bool:
	return not _audio_files_from_data(data).is_empty()

func _drop_data(at_position: Vector2, data: Variant) -> void:
	var files := _audio_files_from_data(data)
	if not files.is_empty():
		files_dropped.emit(files)

func _audio_files_from_data(data: Variant) -> PackedStringArray:
	var result := PackedStringArray()
	if not data is Dictionary:
		return result
	if not data.has("files"):
		return result

	var incoming: Variant = data["files"]
	if not (incoming is PackedStringArray or incoming is Array):
		return result

	for item in incoming:
		var path := str(item)
		var extension := path.get_extension().to_lower()
		if AUDIO_EXTENSIONS.has("." + extension):
			result.append(path)

	return result
