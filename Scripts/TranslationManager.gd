extends Node

## TranslationManager
## Singleton responsible for coordinating text translation requests, language pairings, 
## API communication dispatching, and translation cache using Google Gemini API.

# Signals
signal translation_requested(source_text: String, target_lang: String)
signal translation_started
signal translation_completed(result_text: String)
signal translation_failed(error_message: String)

# Use gemini-2.5-flash or gemini-3.6-flash depending on your key tier availability
const GEMINI_API_BASE_URL := "https://generativelanguage.googleapis.com"
const GEMINI_PATH := "/v1beta/models/gemini-3.5-flash:generateContent"
const REQUEST_TIMEOUT_SECONDS := 30.0

var _http_request: HTTPRequest
var _is_processing: bool = false


func _ready() -> void:
	_http_request = HTTPRequest.new()
	_http_request.name = "TranslationHTTPRequest"
	_http_request.timeout = REQUEST_TIMEOUT_SECONDS
	_http_request.request_completed.connect(_on_request_completed)
	add_child(_http_request)


func translate(source_text: String, source_lang: String = "Auto Detect", target_lang: String = "English (US)") -> void:
	var clean_text := source_text.strip_edges()
	if clean_text.is_empty():
		var err := "Source text is empty. Nothing to translate."
		printerr("[TranslationManager] ", err)
		translation_failed.emit(err)
		return

	var settings_manager = get_node_or_null("/root/SettingsManager")
	var api_key: String = ""
	if settings_manager and settings_manager.has_method("get_openai_api_key"):
		api_key = settings_manager.get_openai_api_key()
	else:
		api_key = OS.get_environment("OPENAI_API_KEY")

	if api_key.strip_edges().is_empty() or "sk-" in api_key:
		# ++++++++++++++++++++++++ PUT API KEY HERE ++++++++++++++++++++
		api_key = "YOUT API KEY"

	if _is_processing:
		printerr("[TranslationManager] Translation request already in progress.")
		return

	# Build system instructions
	var system_prompt := ""
	if source_lang.is_empty() or source_lang == "Auto Detect":
		system_prompt = "You are a professional translator. Detect the source language of the provided text and translate it into " + target_lang + ". Return ONLY the translated text without any explanation, intro, markdown styling, or quotes."
	else:
		system_prompt = "You are a professional translator. Translate the provided text accurately from " + source_lang + " to " + target_lang + ". Return ONLY the translated text without any explanation, intro, markdown styling, or quotes."

	# Gemini Schema Payload uses contents/parts structure and systemInstruction configuration parameters
	var payload := {
		"contents": [{
			"role": "user",
			"parts": [{
				"text": clean_text
			}]
		}],
		"systemInstruction": {
			"parts": [{
				"text": system_prompt
			}]
		},
		"generationConfig": {
			"temperature": 0.3
		}
	}

	var json_body := JSON.stringify(payload)
	var clean_key: String = api_key.strip_edges().strip_escapes()
	
	# Append AQ. key directly as a query parameter string token to bypass gateway authorization blocks
	var full_url: String = GEMINI_API_BASE_URL + GEMINI_PATH + "?key=" + clean_key

	var headers := PackedStringArray([
		"Content-Type: application/json"
	])

	_is_processing = true
	translation_started.emit()
	translation_requested.emit(clean_text, target_lang)

	# Execute the definitive 4-parameter method layout
	var err_code := _http_request.request(
		full_url,
		headers,
		HTTPClient.METHOD_POST,
		json_body
	)

	if err_code != OK:
		_is_processing = false
		var err := "Failed to initiate HTTP request for translation: Error " + str(err_code)
		printerr("[TranslationManager] ", err)
		translation_failed.emit(err)


func _on_request_completed(
	result: int,
	response_code: int,
	_headers: PackedStringArray,
	body: PackedByteArray
) -> void:
	_is_processing = false

	if result != HTTPRequest.RESULT_SUCCESS:
		var err := _get_network_error_message(result)
		printerr("[TranslationManager] Network Error: ", err)
		translation_failed.emit(err)
		return

	var body_string := body.get_string_from_utf8()

	if response_code == 400 or response_code == 403:
		var err := "Authentication failed (HTTP " + str(response_code) + "). Check your Gemini API Key parameters or tier permissions."
		printerr("[TranslationManager] ", err)
		translation_failed.emit(err)
		return

	if response_code != 200:
		var err := "Gemini Translation API error (HTTP " + str(response_code) + "): " + body_string
		printerr("[TranslationManager] ", err)
		translation_failed.emit(err)
		return

	var json := JSON.new()
	var parse_err := json.parse(body_string)

	if parse_err != OK:
		var err := "Failed to parse Translation API response JSON: " + json.get_error_message()
		printerr("[TranslationManager] ", err)
		translation_failed.emit(err)
		return

	var data = json.get_data()

	# Safe structural parser matching Google Gemini's response tree hierarchy
	if typeof(data) == TYPE_DICTIONARY and data.has("candidates"):
		var candidates = data["candidates"]
		if candidates.size() > 0 and candidates[0].has("content"):
			var content = candidates[0]["content"]
			if content.has("parts") and content["parts"].size() > 0:
				var translated_text: String = content["parts"][0].get("text", "").strip_edges()
				
				print("[TranslationManager] Translation successful: ", translated_text)
				translation_completed.emit(translated_text)
				return

	if typeof(data) == TYPE_DICTIONARY and data.has("error"):
		var api_err_msg: String = data["error"].get("message", "Unknown Google API error")
		printerr("[TranslationManager] API Error: ", api_err_msg)
		translation_failed.emit("Translation API Error: " + api_err_msg)
		return

	var err := "Unexpected response structure from Gemini Translation API."
	printerr("[TranslationManager] ", err)
	translation_failed.emit(err)


func _get_network_error_message(result: int) -> String:
	match result:
		HTTPRequest.RESULT_CANT_CONNECT:
			return "Unable to connect to Google servers. Check internet connection."
		HTTPRequest.RESULT_CANT_RESOLVE:
			return "DNS resolution failed for ://googleapis.com."
		HTTPRequest.RESULT_CONNECTION_ERROR:
			return "Network connection interrupted."
		HTTPRequest.RESULT_TIMEOUT:
			return "Request to Translation API timed out after " + str(REQUEST_TIMEOUT_SECONDS) + " seconds."
		HTTPRequest.RESULT_NO_RESPONSE:
			return "No response received from Google server."
		_:
			return "HTTP network error (Code " + str(result) + ")."


func is_transcription_processing() -> bool:
	return _is_processing
