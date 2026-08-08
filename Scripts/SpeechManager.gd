extends Node

## SpeechManager
## Singleton responsible for Speech-to-Text transcription using OpenAI Whisper API.

signal speech_recognition_started
signal speech_recognition_finished(text: String)
signal speech_recognition_failed(error_msg: String)

const WHISPER_API_URL := "https://api.openai.com/v1/audio/transcriptions"
const RECORDINGS_DIR := "user://recordings/"
const REQUEST_TIMEOUT_SECONDS := 30.0

var _http_request: HTTPRequest
var _is_processing: bool = false


func _ready() -> void:
	_http_request = HTTPRequest.new()
	_http_request.name = "WhisperHTTPRequest"
	_http_request.timeout = REQUEST_TIMEOUT_SECONDS
	_http_request.request_completed.connect(_on_request_completed)
	add_child(_http_request)


func transcribe_file(file_path: String = "") -> void:
	var settings_manager = get_node("/root/SettingsManager")
	var api_key: String = settings_manager.get_openai_api_key()

	if api_key.strip_edges().is_empty():
		var err := "OpenAI API key missing. Please configure OPENAI_API_KEY."
		printerr("[SpeechManager] ", err)
		speech_recognition_failed.emit(err)
		return

	if _is_processing:
		printerr("[SpeechManager] Transcription request already in progress.")
		return

	var target_path := file_path

	if target_path.is_empty():
		target_path = _get_latest_recording_path()

	if target_path.is_empty() or not FileAccess.file_exists(target_path):
		var err := "No recording file found to transcribe."
		printerr("[SpeechManager] ", err)
		speech_recognition_failed.emit(err)
		return

	var file_bytes := FileAccess.get_file_as_bytes(target_path)

	if file_bytes.is_empty():
		var err := "Recording file is empty (0 bytes)."
		printerr("[SpeechManager] ", err)
		speech_recognition_failed.emit(err)
		return

	var boundary := "----GodotWhisperBoundary" + str(Time.get_ticks_msec())

	var body := _build_multipart_body(
		boundary,
		target_path,
		file_bytes
	)

	var headers := PackedStringArray([
		"Authorization: Bearer " + api_key.strip_edges(),
		"Content-Type: multipart/form-data; boundary=" + boundary
	])

	_is_processing = true
	speech_recognition_started.emit()

	var err_code := _http_request.request_raw(
		WHISPER_API_URL,
		headers,
		HTTPClient.METHOD_POST,
		body
	)

	if err_code != OK:
		_is_processing = false

		var err := "Failed to initiate HTTP request to Whisper API: Error " + str(err_code)

		printerr("[SpeechManager] ", err)
		speech_recognition_failed.emit(err)


func _get_latest_recording_path() -> String:
	var dir := DirAccess.open(RECORDINGS_DIR)

	if not dir:
		return ""

	dir.list_dir_begin()

	var file_name := dir.get_next()
	var latest_file := ""
	var latest_time := 0

	while file_name != "":
		if not dir.current_is_dir() and file_name.ends_with(".wav"):
			var full_path := RECORDINGS_DIR + file_name
			var modified_time := FileAccess.get_modified_time(full_path)

			if modified_time > latest_time:
				latest_time = modified_time
				latest_file = full_path

		file_name = dir.get_next()

	dir.list_dir_end()

	return latest_file


func _build_multipart_body(
	boundary: String,
	file_path: String,
	file_bytes: PackedByteArray
) -> PackedByteArray:

	var body := PackedByteArray()

	var filename := file_path.get_file()

	if filename.is_empty():
		filename = "recording.wav"

	var model_part := "--" + boundary + "\r\n"
	model_part += "Content-Disposition: form-data; name=\"model\"\r\n\r\n"
	model_part += "whisper-1\r\n"

	body.append_array(model_part.to_utf8_buffer())

	var file_part := "--" + boundary + "\r\n"
	file_part += "Content-Disposition: form-data; name=\"file\"; filename=\"" + filename + "\"\r\n"
	file_part += "Content-Type: audio/wav\r\n\r\n"

	body.append_array(file_part.to_utf8_buffer())
	body.append_array(file_bytes)
	body.append_array("\r\n".to_utf8_buffer())

	var footer := "--" + boundary + "--\r\n"

	body.append_array(footer.to_utf8_buffer())

	return body


func _on_request_completed(
	result: int,
	response_code: int,
	_headers: PackedStringArray,
	body: PackedByteArray
) -> void:

	_is_processing = false

	if result != HTTPRequest.RESULT_SUCCESS:
		var err := _get_network_error_message(result)

		printerr("[SpeechManager] Network Error: ", err)
		speech_recognition_failed.emit(err)

		return

	var body_string := body.get_string_from_utf8()

	if response_code == 401:
		var err := "Invalid OpenAI API key (HTTP 401 Unauthorized)."

		printerr("[SpeechManager] ", err)
		speech_recognition_failed.emit(err)

		return

	if response_code != 200:
		var err := "Whisper API error (HTTP " + str(response_code) + "): " + body_string

		printerr("[SpeechManager] ", err)
		speech_recognition_failed.emit(err)

		return

	var json := JSON.new()
	var parse_err := json.parse(body_string)

	if parse_err != OK:
		var err := "Failed to parse Whisper API response JSON: " + json.get_error_message()

		printerr("[SpeechManager] ", err)
		speech_recognition_failed.emit(err)

		return

	var data = json.get_data()

	if typeof(data) == TYPE_DICTIONARY and data.has("text"):
		var transcribed_text: String = data["text"].strip_edges()

		print("[SpeechManager] Transcription successful: ", transcribed_text)

		speech_recognition_finished.emit(transcribed_text)

	elif typeof(data) == TYPE_DICTIONARY and data.has("error"):
		var api_err_msg: String = data["error"].get(
			"message",
			"Unknown API error"
		)

		printerr("[SpeechManager] API Error: ", api_err_msg)

		speech_recognition_failed.emit(
			"Whisper API Error: " + api_err_msg
		)

	else:
		var err := "Unexpected response structure from Whisper API."

		printerr("[SpeechManager] ", err)
		speech_recognition_failed.emit(err)


func _get_network_error_message(result: int) -> String:
	match result:

		HTTPRequest.RESULT_CANT_CONNECT:
			return "Unable to connect to OpenAI servers. Check internet connection."

		HTTPRequest.RESULT_CANT_RESOLVE:
			return "DNS resolution failed for api.openai.com."

		HTTPRequest.RESULT_CONNECTION_ERROR:
			return "Network connection interrupted."

		HTTPRequest.RESULT_TIMEOUT:
			return "Request to Whisper API timed out after " + str(REQUEST_TIMEOUT_SECONDS) + " seconds."

		HTTPRequest.RESULT_NO_RESPONSE:
			return "No response received from OpenAI server."

		_:
			return "HTTP network error (Code " + str(result) + ")."


func is_trnscription_processing() -> bool:
	return _is_processing


func is_transcription_processing() -> bool:
	return _is_processing
