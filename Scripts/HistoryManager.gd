extends Node

## HistoryManager
## Singleton responsible for persistent conversation history storage in user://data/history.json.

signal history_updated
signal history_loaded

const DATA_DIR := "user://data/"
const HISTORY_FILE_PATH := "user://data/history.json"

var _history_entries: Array = []


func _ready() -> void:
	_ensure_directory_exists()
	load_history()


func _ensure_directory_exists() -> void:
	var err := DirAccess.make_dir_recursive_absolute(DATA_DIR)
	if err != OK and err != ERR_ALREADY_EXISTS:
		printerr("[HistoryManager] Failed to create directory ", DATA_DIR, ": Error ", err)


## Loads persistent history array from JSON file.
func load_history() -> Array:
	_history_entries.clear()

	if not FileAccess.file_exists(HISTORY_FILE_PATH):
		print("[HistoryManager] No existing history file found. Initializing empty history.")
		history_loaded.emit()
		return _history_entries

	var file := FileAccess.open(HISTORY_FILE_PATH, FileAccess.READ)
	if not file:
		printerr("[HistoryManager] Could not open history file: ", HISTORY_FILE_PATH)
		history_loaded.emit()
		return _history_entries

	var content := file.get_as_text()
	file.close()

	if content.strip_edges().is_empty():
		history_loaded.emit()
		return _history_entries

	var json := JSON.new()
	var parse_err := json.parse(content)
	if parse_err != OK:
		printerr("[HistoryManager] Failed to parse history JSON: ", json.get_error_message(), ". Resetting corrupted file.")
		history_loaded.emit()
		return _history_entries

	var data = json.get_data()
	if typeof(data) == TYPE_ARRAY:
		_history_entries = data
	else:
		printerr("[HistoryManager] Invalid data structure in history file (expected Array). Resetting.")
		_history_entries = []

	history_loaded.emit()
	return _history_entries


## Persists history array to disk.
func save_history() -> void:
	_ensure_directory_exists()

	var file := FileAccess.open(HISTORY_FILE_PATH, FileAccess.WRITE)
	if not file:
		printerr("[HistoryManager] Failed to open history file for writing: ", HISTORY_FILE_PATH)
		return

	var json_string := JSON.stringify(_history_entries, "\t")
	file.store_string(json_string)
	file.close()


## Adds a new conversation entry to history (newest first).
func add_entry(source_lang: String, target_lang: String, recognized_text: String, translated_text: String) -> Dictionary:
	var timestamp_str := Time.get_datetime_string_from_system().replace("T", " ")
	var entry_id := "conv_" + str(Time.get_ticks_msec()) + "_" + str(randi() % 10000)

	var new_entry := {
		"id": entry_id,
		"timestamp": timestamp_str,
		"source_lang": source_lang,
		"target_lang": target_lang,
		"recognized_text": recognized_text.strip_edges(),
		"translated_text": translated_text.strip_edges()
	}

	_history_entries.push_front(new_entry)
	save_history()
	history_updated.emit()
	return new_entry


## Returns copy of history entries array (newest first).
func get_history() -> Array:
	return _history_entries.duplicate()


## Deletes a single history entry by ID.
func delete_entry(entry_id: String) -> bool:
	for i in range(_history_entries.size()):
		var entry = _history_entries[i]
		if typeof(entry) == TYPE_DICTIONARY and entry.get("id", "") == entry_id:
			_history_entries.remove_at(i)
			save_history()
			history_updated.emit()
			return true
	return false


## Clears all history entries.
func clear_history() -> void:
	_history_entries.clear()
	save_history()
	history_updated.emit()
