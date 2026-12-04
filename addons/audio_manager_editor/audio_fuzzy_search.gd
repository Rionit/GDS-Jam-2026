@tool
extends RefCounted
class_name AudioFuzzySearch

static func score(text: String, query: String) -> int:
	if query.is_empty():
		return 0

	var haystack := text.to_lower()
	var needle := query.to_lower()

	if haystack == needle:
		return 1000

	var exact_index := haystack.find(needle)
	if exact_index != -1:
		var exact_score := 500 + needle.length()
		if exact_index == 0:
			exact_score += 200
		elif _is_word_start(haystack, exact_index):
			exact_score += 120
		return exact_score

	var query_index := 0
	var fuzzy_score := 0
	var last_match := -1

	for i in range(haystack.length()):
		if query_index >= needle.length():
			break
		if haystack[i] == needle[query_index]:
			fuzzy_score += 10
			if _is_word_start(haystack, i):
				fuzzy_score += 25
			if last_match != -1 and i == last_match + 1:
				fuzzy_score += 8
			last_match = i
			query_index += 1

	if query_index == needle.length():
		return fuzzy_score
	return -1

static func _is_word_start(text: String, index: int) -> bool:
	if index <= 0:
		return true
	var previous := text[index - 1]
	return previous in [" ", "_", "-", "/", ".", "\\"]
