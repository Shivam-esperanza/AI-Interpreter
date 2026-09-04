class_name MainUI
extends Control

## MainUI
## Coordinates user interface inputs with AudioManager, SpeechManager, TranslationManager, TTSManager, HistoryManager, and SettingsManager.

@onready var background_rect: ColorRect = $Background
@onready var mic_button: Button = $MainMargin/MainVBox/MicSection/MicMargin/MicVBox/MicCenterContainer/MicButton
@onready var status_label: Label = $MainMargin/MainVBox/MicSection/MicMargin/MicVBox/StatusLabel
@onready var recognized_text_label: RichTextLabel = $MainMargin/MainVBox/ContentPanels/RecognizedSpeechPanel/PanelMargin/PanelVBox/RecognizedTextLabel
@onready var translated_text_label: RichTextLabel = $MainMargin/MainVBox/ContentPanels/TranslatedTextPanel/PanelMargin/PanelVBox/TranslatedTextLabel
@onready var source_language_option: OptionButton = $MainMargin/MainVBox/LanguageBar/LangMargin/LangHBox/SourceVBox/SourceLanguageOption
@onready var target_language_option: OptionButton = $MainMargin/MainVBox/LanguageBar/LangMargin/LangHBox/TargetVBox/TargetLanguageOption
@onready var swap_button: Button = $MainMargin/MainVBox/LanguageBar/LangMargin/LangHBox/SwapButton
@onready var play_translation_button: Button = $MainMargin/MainVBox/ContentPanels/TranslatedTextPanel/PanelMargin/PanelVBox/HeaderHBox/PlayTranslationButton
@onready var history_button: Button = $MainMargin/MainVBox/TopAppBar/BarMargin/BarHBox/HistoryButton
@onready var settings_button: Button = $MainMargin/MainVBox/TopAppBar/BarMargin/BarHBox/SettingsButton

var _history_dialog: Control
var _settings_dialog: Control


func _ready() -> void:
	# Initialize default UI status
	status_label.text = "Ready"

	# Connect UI button signals
	mic_button.pressed.connect(_on_mic_button_pressed)
	swap_button.pressed.connect(_on_swap_button_pressed)
	play_translation_button.pressed.connect(_on_play_translation_button_pressed)
	history_button.pressed.connect(_on_history_button_pressed)
	settings_button.pressed.connect(_on_settings_button_pressed)

	# Connect AudioManager signals
	AudioManager.recording_started.connect(_on_recording_started)
	AudioManager.recording_stopped.connect(_on_recording_stopped)
	AudioManager.recording_failed.connect(_on_recording_failed)

	# Connect SpeechManager signals
	SpeechManager.speech_recognition_started.connect(_on_speech_recognition_started)
	SpeechManager.speech_recognition_finished.connect(_on_speech_recognition_finished)
	SpeechManager.speech_recognition_failed.connect(_on_speech_recognition_failed)

	# Connect TranslationManager signals
	TranslationManager.translation_started.connect(_on_translation_started)
	TranslationManager.translation_completed.connect(_on_translation_completed)
	TranslationManager.translation_failed.connect(_on_translation_failed)

	# Connect TTSManager signals
	TTSManager.tts_started.connect(_on_tts_started)
	TTSManager.tts_playback_started.connect(_on_tts_playback_started)
	TTSManager.tts_playback_finished.connect(_on_tts_playback_finished)
	TTSManager.tts_failed.connect(_on_tts_failed)

	# Connect SettingsManager signals
	if SettingsManager:
		SettingsManager.settings_changed.connect(_on_settings_changed)

	# Instantiate HistoryDialog overlay
	var history_scene := preload("res://Scenes/HistoryDialog.tscn")
	if history_scene:
		_history_dialog = history_scene.instantiate() as Control
		add_child(_history_dialog)

	# Instantiate SettingsDialog overlay
	var settings_scene := preload("res://Scenes/SettingsDialog.tscn")
	if settings_scene:
		_settings_dialog = settings_scene.instantiate() as Control
		add_child(_settings_dialog)

	# Apply initial user settings (theme, language defaults)
	_apply_user_settings()
	# connect to gemini 
	
	GeminiLive.setup_completed.connect(_on_gemini_setup_completed)
	GeminiLive.connection_failed.connect(_on_gemini_connection_failed)
	GeminiLive.connect_to_gemini()
func _on_gemini_setup_completed() -> void:
	print("================================")
	print(" GEMINI LIVE SETUP SUCCESSFUL ")
	print("================================")

	status_label.text = "Gemini Connected"


func _on_gemini_connection_failed(reason: String) -> void:
	print("================================")
	print(" GEMINI CONNECTION FAILED ")
	print("Reason: ", reason)
	print("================================")

	status_label.text = "Gemini Connection Failed"
	
func _apply_user_settings() -> void:
	if not SettingsManager:
		return

	# Apply Theme
	var theme_mode := SettingsManager.get_theme_mode()
	if theme_mode == "Light":
		background_rect.color = Color(0.90, 0.92, 0.95, 1.0)
	else:
		background_rect.color = Color(0.07, 0.09, 0.13, 1.0)

	# Apply Language Defaults
	_select_option_by_text(source_language_option, SettingsManager.get_default_source_lang())
	_select_option_by_text(target_language_option, SettingsManager.get_default_target_lang())

func _select_option_by_text(option_button: OptionButton, text_to_match: String) -> void:
	for i in range(option_button.item_count):
		if option_button.get_item_text(i) == text_to_match:
			option_button.selected = i
			return

func _on_settings_changed(_setting_name: String, _value: Variant) -> void:
	_apply_user_settings()

## Handles microphone button toggle events.
func _on_mic_button_pressed() -> void:
	# Ignore button presses while transcription, translation, or TTS synthesis is active
	if SpeechManager.is_processing() or TranslationManager.is_processing() or TTSManager.is_processing():
		return

	mic_button.disabled = true

	if AudioManager.is_recording():
		status_label.text = "Stopping..."
		AudioManager.stop_recording()
	else:
		status_label.text = "Starting..."
		if not AudioManager.start_recording():
			mic_button.disabled = false
			status_label.text = "Ready"

## Handles swapping source and target languages.
func _on_swap_button_pressed() -> void:
	var src_text := source_language_option.get_item_text(source_language_option.selected)
	var tgt_text := target_language_option.get_item_text(target_language_option.selected)

	# Set source option matching target text if available
	for i in range(source_language_option.item_count):
		if source_language_option.get_item_text(i) == tgt_text:
			source_language_option.selected = i
			break

	# Set target option matching source text if available
	for i in range(target_language_option.item_count):
		if target_language_option.get_item_text(i) == src_text:
			target_language_option.selected = i
			break

## Handles opening the Conversation History screen.
func _on_history_button_pressed() -> void:
	if _history_dialog and _history_dialog.has_method("open"):
		_history_dialog.open()

## Handles opening the Settings screen.
func _on_settings_button_pressed() -> void:
	if _settings_dialog and _settings_dialog.has_method("open"):
		_settings_dialog.open()

## Handles play audio button pressed for TTS playback of translated text.
func _on_play_translation_button_pressed() -> void:
	if TTSManager.is_playing():
		TTSManager.stop()
		play_translation_button.text = "🔊 Play Audio"
		status_label.text = "Ready"
		return

	var text_to_speak := translated_text_label.text
	TTSManager.speak(text_to_speak)

## Triggered when AudioManager confirms recording has started.
func _on_recording_started() -> void:
	mic_button.disabled = false
	status_label.text = "Recording..."
	mic_button.text = "⏹️" # Change icon to stop indicator

## Triggered when AudioManager completes recording and saves WAV file.
func _on_recording_stopped(saved_path: String) -> void:
	mic_button.text = "🎙️" # Restore mic icon
	# Trigger Speech-to-Text transcription on the newly saved recording
	SpeechManager.transcribe_file(saved_path)

## Triggered when AudioManager encounters an error during recording or saving.
func _on_recording_failed(error_msg: String) -> void:
	mic_button.disabled = false
	status_label.text = "Error: " + error_msg
	mic_button.text = "🎙️"

## Triggered when SpeechManager starts Whisper STT HTTP request.
func _on_speech_recognition_started() -> void:
	mic_button.disabled = true
	status_label.text = "Transcribing..."

## Triggered when SpeechManager receives successful STT transcription.
func _on_speech_recognition_finished(text: String) -> void:
	mic_button.disabled = false
	status_label.text = "Ready"
	recognized_text_label.text = text

	# Initiate translation automatically with selected languages
	var source_lang := source_language_option.get_item_text(source_language_option.selected)
	var target_lang := target_language_option.get_item_text(target_language_option.selected)
	TranslationManager.translate(text, source_lang, target_lang)

## Triggered when SpeechManager encounters a transcription or API error.
func _on_speech_recognition_failed(error_msg: String) -> void:
	mic_button.disabled = false
	status_label.text = "Ready"
	recognized_text_label.text = "[color=#ff6666]Transcription Error: " + error_msg + "[/color]"

## Triggered when TranslationManager starts OpenAI translation HTTP request.
func _on_translation_started() -> void:
	status_label.text = "Translating..."
	translated_text_label.text = "[color=#888888]Translating...[/color]"

## Triggered when TranslationManager receives successful translation text.
func _on_translation_completed(result_text: String) -> void:
	status_label.text = "Ready"
	translated_text_label.text = result_text

	# Save completed translation into conversation history
	var source_lang := source_language_option.get_item_text(source_language_option.selected)
	var target_lang := target_language_option.get_item_text(target_language_option.selected)
	var recognized_speech := recognized_text_label.text
	if HistoryManager:
		HistoryManager.add_entry(source_lang, target_lang, recognized_speech, result_text)

## Triggered when TranslationManager encounters a translation or API error.
func _on_translation_failed(error_msg: String) -> void:
	status_label.text = "Ready"
	translated_text_label.text = "[color=#ff6666]Translation Error: " + error_msg + "[/color]"

## Triggered when TTSManager begins OpenAI speech synthesis HTTP request.
func _on_tts_started() -> void:
	status_label.text = "Generating audio..."
	play_translation_button.disabled = true
	play_translation_button.text = "⏳ Generating..."

## Triggered when TTSManager starts playing generated audio stream.
func _on_tts_playback_started() -> void:
	status_label.text = "Playing audio..."
	play_translation_button.disabled = false
	play_translation_button.text = "⏹️ Stop Audio"

## Triggered when TTS audio playback finishes normally or is stopped.
func _on_tts_playback_finished() -> void:
	status_label.text = "Ready"
	play_translation_button.disabled = false
	play_translation_button.text = "🔊 Play Audio"

## Triggered when TTSManager encounters a synthesis, HTTP, or audio playback error.
func _on_tts_failed(error_msg: String) -> void:
	status_label.text = "TTS Error: " + error_msg
	play_translation_button.disabled = false
	play_translation_button.text = "🔊 Play Audio"
