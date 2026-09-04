extends Node

## SpeechManager
## Singleton responsible for Speech-to-Text transcription using Google Gemini API.

signal speech_recognition_started
signal speech_recognition_finished(text: String)
signal speech_recognition_failed(error_msg: String)

# Use Gemini 2.5 Flash for fast, low-cost multi-modal audio processing
const GEMINI_API_BASE_URL := "https://generativelanguage.googleapis.com"
const GEMINI_PATH := "/v1beta/models/gemini-3.5-flash:generateContent"
const RECORDINGS_DIR := "user://recordings/"
const REQUEST_TIMEOUT_SECONDS := 120.0

var _http_request: HTTPRequest
var _is_processing: bool = false


func _ready() -> void:
	_http_request = HTTPRequest.new()
	_http_request.name = "GeminiHTTPRequest"
	_http_request.timeout = REQUEST_TIMEOUT_SECONDS
	_http_request.request_completed.connect(_on_request_completed)
	add_child(_http_request)


func transcribe_file(file_path: String = "") -> void:
	var settings_manager = get_node("/root/SettingsManager")
	# +++++++++++++++ PUT KEY HERE ++++++++++++++++++
	var api_key: String = "YOUR API KEY" 

	if api_key.strip_edges().is_empty():
		var err := "Gemini API key missing. Please configure your API key in SettingsManager."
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

	# Convert raw audio bytes to base64 required by Gemini API
	var base64_audio := Marshalls.raw_to_base64(file_bytes)
	
	# Determine MIME type based on file extension
	var mime_type := "audio/wav"
	if target_path.ends_with(".mp3"):
		mime_type = "audio/mp3"
	elif target_path.ends_with(".ogg"):
		mime_type = "audio/ogg"

	# Construct Gemini JSON request structure with strict string key casting
	var payload := {
		"contents": [{
			"role": "user",
			"parts": [
				{ "text": "Transcribe this audio file into text precisely." },
				{
					"inlineData": {
						"mimeType": mime_type,
						"data": base64_audio
					}
				}
			]
		}]
	}

	var json_string := JSON.stringify(payload)
	
		# 1. Clean up the key string thoroughly
	var clean_key: String = api_key.strip_edges().strip_escapes()
	
	# 2. Append the key directly as a query parameter string (Required for AQ. keys)
	var full_url: String = GEMINI_API_BASE_URL + GEMINI_PATH + "?key=" + clean_key
	
	# 3. Simplify headers (Remove custom x-goog header entirely)
	var headers := PackedStringArray([
		"Content-Type: application/json"
	])

	_is_processing = true
	speech_recognition_started.emit()

	# Safe debug statements
	print("[SpeechManager Debug] Sending secure request to: ", GEMINI_API_BASE_URL + GEMINI_PATH)
	print("[SpeechManager Debug] Passing AQ. key via standard URL query token parameter.")
	
	var request_body_data: String = str(json_string)
	
	# 4. Execute the stable 4-parameter method layout
	var err_code := _http_request.request(
		full_url,
		headers,
		HTTPClient.METHOD_POST,
		request_body_data
	)


	if err_code != OK:
		_is_processing = false
		var err := "Failed to initiate HTTP request to Gemini API: Error " + str(err_code)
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
		if not dir.current_is_dir() and (file_name.ends_with(".wav") or file_name.ends_with(".mp3") or file_name.ends_with(".ogg")):
			var full_path := RECORDINGS_DIR + file_name
			var modified_time := FileAccess.get_modified_time(full_path)

			if modified_time > latest_time:
				latest_time = modified_time
				latest_file = full_path

		file_name = dir.get_next()

	dir.list_dir_end()
	return latest_file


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

	if response_code == 400 or response_code == 403:
		var err := "Authentication failed (HTTP " + str(response_code) + "). Check your Gemini API Key parameters or permissions."
		printerr("[SpeechManager] ", err)
		print("[SpeechManager Server Log Summary]: ", body_string)
		speech_recognition_failed.emit(err)
		return

	if response_code != 200:
		var err := "Gemini API error (HTTP " + str(response_code) + "): " + body_string
		printerr("[SpeechManager] ", err)
		speech_recognition_failed.emit(err)
		return

	var json := JSON.new()
	var parse_err := json.parse(body_string)

	if parse_err != OK:
		var err := "Failed to parse Gemini API response JSON: " + json.get_error_message()
		printerr("[SpeechManager] ", err)
		speech_recognition_failed.emit(err)
		return

	var data = json.get_data()

	# Safe structural check matching Google AI Studio's response tree layout
	if typeof(data) == TYPE_DICTIONARY and data.has("candidates"):
		var candidates = data["candidates"]
		if candidates.size() > 0 and candidates[0].has("content"):
			var content = candidates[0]["content"]
			if content.has("parts") and content["parts"].size() > 0:
				var transcribed_text: String = content["parts"][0].get("text", "").strip_edges()
				
				print("[SpeechManager] Transcription successful: ", transcribed_text)
				speech_recognition_finished.emit(transcribed_text)
				return
				
	if typeof(data) == TYPE_DICTIONARY and data.has("error"):
		var api_err_msg: String = data["error"].get("message", "Unknown Google API error")
		printerr("[SpeechManager] API Error: ", api_err_msg)
		speech_recognition_failed.emit("Gemini API Error: " + api_err_msg)
	else:
		var err := "Unexpected response structure from Gemini API."
		printerr("[SpeechManager] ", err)
		speech_recognition_failed.emit(err)


func _get_network_error_message(result: int) -> String:
	match result:
		HTTPRequest.RESULT_CANT_CONNECT:
			return "Unable to connect to Google servers. Check internet connection."
		HTTPRequest.RESULT_CANT_RESOLVE:
			return "DNS resolution failed for ://googleapis.com."
		HTTPRequest.RESULT_CONNECTION_ERROR:
			return "Network connection interrupted."
		HTTPRequest.RESULT_TIMEOUT:
			return "Request to Gemini API timed out after " + str(REQUEST_TIMEOUT_SECONDS) + " seconds."
		HTTPRequest.RESULT_NO_RESPONSE:
			return "No response received from Google server."
		_:
			return "HTTP network error (Code " + str(result) + ")."


func is_trnscription_processing() -> bool:
	return _is_processing


func is_transcription_processing() -> bool:
	return _is_processing
