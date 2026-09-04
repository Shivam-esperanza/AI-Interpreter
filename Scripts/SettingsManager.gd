extends Node

## SettingsManager
## Singleton responsible for managing application configuration, persistent user settings, 
## API credentials, audio preferences, appearance theme, and language defaults.

# Signals
signal settings_changed(setting_name: String, value: Variant)
signal settings_saved
signal settings_loaded

const SETTINGS_PATH := "user://settings.cfg"
const GEMINI_API_KEY_NAME = "gemini_api_key"

var _config := ConfigFile.new()

var _gemini_api_key: String = ""
var _openai_api_key: String = ""
var _mic_device: String = "Default"
var _mic_volume: float = 100.0
var _theme_mode: String = "Dark"
var _default_source_lang: String = "Auto Detect"
var _default_target_lang: String = "Spanish"


func _ready() -> void:
	load_settings()
	
	var gemini_key : = get_gemini_api_key()
	
	if gemini_key.is_empty():
		print("key not found")
	else:
		print("key found")


## Loads persistent settings from configuration file and environment fallback.
func load_settings() -> void:
	var err := _config.load(SETTINGS_PATH)
	if err == OK:
		_openai_api_key = _config.get_value("api", "openai_api_key", "")
		_gemini_api_key = _config.get_value("api", "Translator", "")

		_mic_device = _config.get_value("audio", "mic_device", "Default")
		_mic_volume = float(_config.get_value("audio", "mic_volume", 100.0))
		_theme_mode = _config.get_value("appearance", "theme_mode", "Dark")
		_default_source_lang = _config.get_value("language", "default_source_lang", "Auto Detect")
		_default_target_lang = _config.get_value("language", "default_target_lang", "Spanish")

	# Fallback to system environment variable if key is empty in settings file
	if _openai_api_key.is_empty():
		_openai_api_key = OS.get_environment("OPENAI_API_KEY")
	if _gemini_api_key.is_empty():
		_gemini_api_key = OS.get_environment("GEMINI_API_KEY")

	_apply_audio_settings()
	settings_loaded.emit()


## Persists settings to user config file.
func save_settings() -> void:
	_config.set_value("api", "openai_api_key", _openai_api_key)
	_config.set_value("api", GEMINI_API_KEY_NAME, _gemini_api_key)
	_config.set_value("audio", "mic_device", _mic_device)
	_config.set_value("audio", "mic_volume", _mic_volume)
	_config.set_value("appearance", "theme_mode", _theme_mode)
	_config.set_value("language", "default_source_lang", _default_source_lang)
	_config.set_value("language", "default_target_lang", _default_target_lang)

	var err := _config.save(SETTINGS_PATH)
	if err != OK:
		printerr("[SettingsManager] Failed to save settings to ", SETTINGS_PATH, ": Error ", err)
	else:
		print("[SettingsManager] Settings saved successfully.")
		settings_saved.emit()


## Retrieves stored OpenAI API key.
func get_openai_api_key() -> String:
	if _openai_api_key.is_empty():
		_openai_api_key = OS.get_environment("OPENAI_API_KEY")
	return _openai_api_key


## Sets and persists OpenAI API key.
func set_openai_api_key(key: String) -> void:
	_openai_api_key = key
	save_settings()
	settings_changed.emit("openai_api_key", key)

## Retrieves stored Gemini API key.
func get_gemini_api_key() -> String:
	if _gemini_api_key.is_empty():
		_gemini_api_key = OS.get_environment("GEMINI_API_KEY")
	return _gemini_api_key


## Sets and persists Gemini API key.
func set_gemini_api_key(key: String) -> void:
	_gemini_api_key = key
	save_settings()
	settings_changed.emit("gemini_api_key", key)


## Microphone input device getter and setter
func get_mic_device() -> String:
	return _mic_device


func set_mic_device(device_name: String) -> void:
	_mic_device = device_name
	_apply_audio_settings()
	save_settings()
	settings_changed.emit("mic_device", device_name)


## Microphone volume getter and setter (0.0 to 100.0)
func get_mic_volume() -> float:
	return _mic_volume


func set_mic_volume(vol: float) -> void:
	_mic_volume = clampf(vol, 0.0, 100.0)
	_apply_audio_settings()
	save_settings()
	settings_changed.emit("mic_volume", _mic_volume)


## Theme mode getter and setter ("Dark" / "Light")
func get_theme_mode() -> String:
	return _theme_mode


func set_theme_mode(mode: String) -> void:
	_theme_mode = mode
	save_settings()
	settings_changed.emit("theme_mode", mode)


## Default source language getter and setter
func get_default_source_lang() -> String:
	return _default_source_lang


func set_default_source_lang(lang: String) -> void:
	_default_source_lang = lang
	save_settings()
	settings_changed.emit("default_source_lang", lang)


## Default target language getter and setter
func get_default_target_lang() -> String:
	return _default_target_lang


func set_default_target_lang(lang: String) -> void:
	_default_target_lang = lang
	save_settings()
	settings_changed.emit("default_target_lang", lang)


func _apply_audio_settings() -> void:
	# Apply input device if custom device selected
	if not _mic_device.is_empty() and _mic_device != "Default":
		var devices := AudioServer.get_input_device_list()
		if devices.has(_mic_device):
			AudioServer.input_device = _mic_device

	# Apply volume gain to Record bus if it exists
	var record_bus_idx := AudioServer.get_bus_index("Record")
	if record_bus_idx != -1:
		var linear_val := _mic_volume / 100.0
		var db_val := linear_to_db(linear_val) if linear_val > 0.0 else -80.0
		AudioServer.set_bus_volume_db(record_bus_idx, db_val)
