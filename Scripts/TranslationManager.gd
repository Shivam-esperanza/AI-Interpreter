
extends Node

## TranslationManager
## Singleton responsible for coordinating text translation requests, language pairings, 
## API communication dispatching, and translation cache.

# Signals
signal translation_requested(source_text: String, target_lang: String)
signal translation_started
signal translation_completed(result_text: String)
signal translation_failed(error_message: String)

const CHAT_COMPLETIONS_API_URL := "https://api.openai.com/v1/chat/completions"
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

	if api_key.strip_edges().is_empty():
		var err := "OpenAI API key missing. Please configure OPENAI_API_KEY."
		printerr("[TranslationManager] ", err)
		translation_failed.emit(err)
		return

	if _is_processing:
		printerr("[TranslationManager] Translation request already in progress.")
		return

	var system_prompt := ""
	if source_lang.is_empty() or source_lang == "Auto Detect":
		system_prompt = "You are a professional translator. Detect the source language of the provided text and translate it into " + target_lang + ". Return ONLY the translated text without any explanation, intro, or quotes."
	else:
		system_prompt = "You are a professional translator. Translate the provided text accurately from " + source_lang + " to " + target_lang + ". Return ONLY the translated text without any explanation, intro, or quotes."

	var payload := {
		"model": "gpt-4o-mini",
		"messages": [
			{
				"role": "system",
				"content": system_prompt
			},
			{
				"role": "user",
				"content": clean_text
			}
		],
		"temperature": 0.3
	}

	var json_body := JSON.stringify(payload)

	var headers := PackedStringArray([
		"Authorization: Bearer " + api_key.strip_edges(),
		"Content-Type: application/json"
	])

	_is_processing = true
	translation_started.emit()
	translation_requested.emit(clean_text, target_lang)

	var err_code := _http_request.request(
		CHAT_COMPLETIONS_API_URL,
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

	if response_code == 401:
		var err := "Invalid OpenAI API key (HTTP 401 Unauthorized)."
		printerr("[TranslationManager] ", err)
		translation_failed.emit(err)
		return

	if response_code == 429:
		var err := "OpenAI API quota exceeded or rate limited (HTTP 429)."
		printerr("[TranslationManager] ", err)
		translation_failed.emit(err)
		return

	if response_code != 200:
		var err := "OpenAI Translation API error (HTTP " + str(response_code) + "): " + body_string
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

	if typeof(data) == TYPE_DICTIONARY:
		if data.has("choices") and typeof(data["choices"]) == TYPE_ARRAY and data["choices"].size() > 0:
			var first_choice = data["choices"][0]
			if typeof(first_choice) == TYPE_DICTIONARY and first_choice.has("message"):
				var msg = first_choice["message"]
				if typeof(msg) == TYPE_DICTIONARY and msg.has("content"):
					var translated_text: String = msg["content"].strip_edges()
					print("[TranslationManager] Translation successful: ", translated_text)
					translation_completed.emit(translated_text)
					return

		if data.has("error") and typeof(data["error"]) == TYPE_DICTIONARY:
			var api_err_msg: String = data["error"].get("message", "Unknown API error")
			printerr("[TranslationManager] API Error: ", api_err_msg)
			translation_failed.emit("Translation API Error: " + api_err_msg)
			return

	var err := "Unexpected response structure from Translation API."
	printerr("[TranslationManager] ", err)
	translation_failed.emit(err)


func _get_network_error_message(result: int) -> String:
	match result:
		HTTPRequest.RESULT_CANT_CONNECT:
			return "Unable to connect to OpenAI servers. Check internet connection."
		HTTPRequest.RESULT_CANT_RESOLVE:
			return "DNS resolution failed for api.openai.com."
		HTTPRequest.RESULT_CONNECTION_ERROR:
			return "Network connection interrupted."
		HTTPRequest.RESULT_TIMEOUT:
			return "Request to Translation API timed out after " + str(REQUEST_TIMEOUT_SECONDS) + " seconds."
		HTTPRequest.RESULT_NO_RESPONSE:
			return "No response received from OpenAI server."
		_:
			return "HTTP network error (Code " + str(result) + ")."


func is_transcription_processing() -> bool:
	return _is_processing
