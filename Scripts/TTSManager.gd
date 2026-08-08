extends Node

## TTSManager
## Singleton responsible for Text-to-Speech synthesis using OpenAI Speech API
## and playing audio output through Godot's AudioStreamPlayer.

# Signals
signal tts_started
signal tts_completed
signal tts_failed(error_message: String)
signal tts_playback_started
signal tts_playback_finished

const TTS_API_URL := "https://api.openai.com/v1/audio/speech"
const REQUEST_TIMEOUT_SECONDS := 30.0

var _http_request: HTTPRequest
var _audio_player: AudioStreamPlayer
var _is_processing: bool = false
var _is_playing: bool = false


func _ready() -> void:
	_http_request = HTTPRequest.new()
	_http_request.name = "TTSHTTPRequest"
	_http_request.timeout = REQUEST_TIMEOUT_SECONDS
	_http_request.request_completed.connect(_on_request_completed)
	add_child(_http_request)

	_audio_player = AudioStreamPlayer.new()
	_audio_player.name = "TTSAudioPlayer"
	_audio_player.finished.connect(_on_audio_playback_finished)
	add_child(_audio_player)


func speak(text: String, voice: String = "alloy") -> void:
	var clean_text := _strip_bbcode(text).strip_edges()
	if clean_text.is_empty() or clean_text == "Translation output will appear here...":
		var err := "No translated text available for speech synthesis."
		printerr("[TTSManager] ", err)
		tts_failed.emit(err)
		return

	var settings_manager = get_node_or_null("/root/SettingsManager")
	var api_key: String = ""
	if settings_manager and settings_manager.has_method("get_openai_api_key"):
		api_key = settings_manager.get_openai_api_key()
	else:
		api_key = OS.get_environment("OPENAI_API_KEY")

	if api_key.strip_edges().is_empty():
		var err := "OpenAI API key missing. Please configure OPENAI_API_KEY."
		printerr("[TTSManager] ", err)
		tts_failed.emit(err)
		return

	if _is_processing:
		printerr("[TTSManager] TTS synthesis already in progress.")
		return

	if _is_playing:
		stop()

	var payload := {
		"model": "tts-1",
		"input": clean_text,
		"voice": voice,
		"response_format": "mp3"
	}

	var json_body := JSON.stringify(payload)

	var headers := PackedStringArray([
		"Authorization: Bearer " + api_key.strip_edges(),
		"Content-Type: application/json"
	])

	_is_processing = true
	tts_started.emit()

	var err_code := _http_request.request(
		TTS_API_URL,
		headers,
		HTTPClient.METHOD_POST,
		json_body
	)

	if err_code != OK:
		_is_processing = false
		var err := "Failed to initiate HTTP request for TTS: Error " + str(err_code)
		printerr("[TTSManager] ", err)
		tts_failed.emit(err)


func stop() -> void:
	if _audio_player and _audio_player.playing:
		_audio_player.stop()
	_is_playing = false


func _on_request_completed(
	result: int,
	response_code: int,
	_headers: PackedStringArray,
	body: PackedByteArray
) -> void:
	_is_processing = false

	if result != HTTPRequest.RESULT_SUCCESS:
		var err := _get_network_error_message(result)
		printerr("[TTSManager] Network Error: ", err)
		tts_failed.emit(err)
		return

	var body_string := body.get_string_from_utf8()

	if response_code == 401:
		var err := "Invalid OpenAI API key (HTTP 401 Unauthorized)."
		printerr("[TTSManager] ", err)
		tts_failed.emit(err)
		return

	if response_code == 429:
		var err := "OpenAI API quota exceeded or rate limited (HTTP 429)."
		printerr("[TTSManager] ", err)
		tts_failed.emit(err)
		return

	if response_code != 200:
		var err := "OpenAI TTS API error (HTTP " + str(response_code) + "): " + body_string
		printerr("[TTSManager] ", err)
		tts_failed.emit(err)
		return

	if body.is_empty():
		var err := "Received empty audio payload from TTS API."
		printerr("[TTSManager] ", err)
		tts_failed.emit(err)
		return

	# Load audio stream into AudioStreamMP3
	var stream := AudioStreamMP3.new()
	stream.data = body

	_audio_player.stream = stream
	_is_playing = true

	tts_completed.emit()
	tts_playback_started.emit()
	_audio_player.play()


func _on_audio_playback_finished() -> void:
	_is_playing = false
	tts_playback_finished.emit()


func _strip_bbcode(source: String) -> String:
	var regex := RegEx.new()
	regex.compile("\\[[^\\]]*\\]")
	return regex.sub(source, "", true)


func _get_network_error_message(result: int) -> String:
	match result:
		HTTPRequest.RESULT_CANT_CONNECT:
			return "Unable to connect to OpenAI servers. Check internet connection."
		HTTPRequest.RESULT_CANT_RESOLVE:
			return "DNS resolution failed for api.openai.com."
		HTTPRequest.RESULT_CONNECTION_ERROR:
			return "Network connection interrupted."
		HTTPRequest.RESULT_TIMEOUT:
			return "Request to TTS API timed out after " + str(REQUEST_TIMEOUT_SECONDS) + " seconds."
		HTTPRequest.RESULT_NO_RESPONSE:
			return "No response received from OpenAI server."
		_:
			return "HTTP network error (Code " + str(result) + ")."


func is_transcription_processing() -> bool:
	return _is_processing


func is_playing() -> bool:
	return _is_playing
