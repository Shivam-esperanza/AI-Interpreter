class_name SettingsDialogUI
extends Control

## SettingsDialogUI
## UI controller for managing OpenAI API key, Audio settings, Appearance theme,
## Language defaults, and About info.

signal dialog_closed

@onready var back_button: Button = $PanelContainer/MarginContainer/VBoxContainer/HeaderHBox/BackButton

# API Key Controls
@onready var api_key_line_edit: LineEdit = $PanelContainer/MarginContainer/VBoxContainer/ScrollContainer/ContentVBox/ApiSection/ApiHBox/ApiKeyLineEdit
@onready var toggle_visibility_button: Button = $PanelContainer/MarginContainer/VBoxContainer/ScrollContainer/ContentVBox/ApiSection/ApiHBox/ToggleVisibilityButton
@onready var save_api_key_button: Button = $PanelContainer/MarginContainer/VBoxContainer/ScrollContainer/ContentVBox/ApiSection/ApiHBox/SaveApiKeyButton
@onready var api_key_status_label: Label = $PanelContainer/MarginContainer/VBoxContainer/ScrollContainer/ContentVBox/ApiSection/ApiKeyStatusLabel

# Audio Controls
@onready var mic_device_option: OptionButton = $PanelContainer/MarginContainer/VBoxContainer/ScrollContainer/ContentVBox/AudioSection/MicDeviceHBox/MicDeviceOption
@onready var volume_slider: HSlider = $PanelContainer/MarginContainer/VBoxContainer/ScrollContainer/ContentVBox/AudioSection/VolumeHBox/VolumeSlider
@onready var volume_val_label: Label = $PanelContainer/MarginContainer/VBoxContainer/ScrollContainer/ContentVBox/AudioSection/VolumeHBox/VolumeValLabel

# Appearance Controls
@onready var theme_option: OptionButton = $PanelContainer/MarginContainer/VBoxContainer/ScrollContainer/ContentVBox/AppearanceSection/ThemeHBox/ThemeOption

# Language Controls
@onready var default_source_option: OptionButton = $PanelContainer/MarginContainer/VBoxContainer/ScrollContainer/ContentVBox/LanguageSection/SourceHBox/DefaultSourceOption
@onready var default_target_option: OptionButton = $PanelContainer/MarginContainer/VBoxContainer/ScrollContainer/ContentVBox/LanguageSection/TargetHBox/DefaultTargetOption

# About Info
@onready var app_name_label: Label = $PanelContainer/MarginContainer/VBoxContainer/ScrollContainer/ContentVBox/AboutSection/AppNameLabel
@onready var app_version_label: Label = $PanelContainer/MarginContainer/VBoxContainer/ScrollContainer/ContentVBox/AboutSection/AppVersionLabel
@onready var app_desc_label: Label = $PanelContainer/MarginContainer/VBoxContainer/ScrollContainer/ContentVBox/AboutSection/AppDescLabel

var _is_key_hidden: bool = true


func _ready() -> void:
	visible = false

	# Connect signals
	back_button.pressed.connect(_on_back_button_pressed)
	toggle_visibility_button.pressed.connect(_on_toggle_visibility_pressed)
	save_api_key_button.pressed.connect(_on_save_api_key_pressed)
	mic_device_option.item_selected.connect(_on_mic_device_selected)
	volume_slider.value_changed.connect(_on_volume_changed)
	theme_option.item_selected.connect(_on_theme_selected)
	default_source_option.item_selected.connect(_on_default_source_selected)
	default_target_option.item_selected.connect(_on_default_target_selected)


func open() -> void:
	_load_current_ui_values()
	visible = true


func close() -> void:
	visible = false
	dialog_closed.emit()


func _load_current_ui_values() -> void:
	if not SettingsManager:
		return

	# Load API key
	var api_key: String = SettingsManager.get_openai_api_key()
	api_key_line_edit.text = api_key
	api_key_line_edit.secret = _is_key_hidden
	toggle_visibility_button.text = "👁️" if _is_key_hidden else "🙈"
	api_key_status_label.text = "Key set" if not api_key.is_empty() else "Key empty"

	# Populate & load mic input devices
	mic_device_option.clear()
	mic_device_option.add_item("Default")
	var devices := AudioServer.get_input_device_list()
	var current_device: String = SettingsManager.get_mic_device()
	var selected_idx := 0

	for i in range(devices.size()):
		var dev_name: String = devices[i]
		mic_device_option.add_item(dev_name)
		if dev_name == current_device:
			selected_idx = i + 1

	mic_device_option.selected = selected_idx

	# Load volume
	var vol: float = SettingsManager.get_mic_volume()
	volume_slider.value = vol
	volume_val_label.text = str(int(vol)) + "%"

	# Load Theme
	var theme_mode: String = SettingsManager.get_theme_mode()
	theme_option.selected = 1 if theme_mode == "Light" else 0

	# Load Language Defaults
	_select_option_by_text(default_source_option, SettingsManager.get_default_source_lang())
	_select_option_by_text(default_target_option, SettingsManager.get_default_target_lang())

	# Populate About Section
	app_name_label.text = "AI Interpreter"
	app_version_label.text = "Version 1.0.0"
	app_desc_label.text = "Real-time AI voice interpreter powered by OpenAI Whisper, GPT translation, and TTS synthesis."


func _select_option_by_text(option_button: OptionButton, text_to_match: String) -> void:
	for i in range(option_button.item_count):
		if option_button.get_item_text(i) == text_to_match:
			option_button.selected = i
			return
	if option_button.item_count > 0:
		option_button.selected = 0


func _on_back_button_pressed() -> void:
	close()


func _on_toggle_visibility_pressed() -> void:
	_is_key_hidden = not _is_key_hidden
	api_key_line_edit.secret = _is_key_hidden
	toggle_visibility_button.text = "👁️" if _is_key_hidden else "🙈"


func _on_save_api_key_pressed() -> void:
	var new_key := api_key_line_edit.text.strip_edges()
	SettingsManager.set_openai_api_key(new_key)
	api_key_status_label.text = "Saved successfully!"


func _on_mic_device_selected(index: int) -> void:
	var device_name := mic_device_option.get_item_text(index)
	SettingsManager.set_mic_device(device_name)


func _on_volume_changed(value: float) -> void:
	volume_val_label.text = str(int(value)) + "%"
	SettingsManager.set_mic_volume(value)


func _on_theme_selected(index: int) -> void:
	var mode := "Light" if index == 1 else "Dark"
	SettingsManager.set_theme_mode(mode)


func _on_default_source_selected(index: int) -> void:
	var lang := default_source_option.get_item_text(index)
	SettingsManager.set_default_source_lang(lang)


func _on_default_target_selected(index: int) -> void:
	var lang := default_target_option.get_item_text(index)
	SettingsManager.set_default_target_lang(lang)
