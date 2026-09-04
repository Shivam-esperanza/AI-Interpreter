extends Node

## Gemini Live API WebSocket Manager
## Phase 1:
## - Connect to Gemini Live API
## - Send setup message
## - Wait for setupComplete
##
## Microphone/audio streaming will be added later.

signal connected
signal setup_completed
signal connection_failed(reason: String)
signal server_message(message: Dictionary)

const MODEL := "gemini-3.1-flash-live-preview"

const WS_ENDPOINT := \
	"wss://generativelanguage.googleapis.com/ws/" + \
	"google.ai.generativelanguage.v1beta.GenerativeService.BidiGenerateContent"

var websocket := WebSocketPeer.new()
var is_connected := false
var is_setup_complete := false


func _ready() -> void:
	print("[GeminiLive] Manager initialized.")


func _process(_delta: float) -> void:
	websocket.poll()

	var state := websocket.get_ready_state()

	if state == WebSocketPeer.STATE_OPEN:

		if not is_connected:
			is_connected = true
			print("[GeminiLive] WebSocket connected.")
			connected.emit()
			send_setup()

		_read_messages()

	elif state == WebSocketPeer.STATE_CLOSED:

		if is_connected:
			is_connected = false
			print("[GeminiLive] WebSocket closed.")


func connect_to_gemini() -> void:
	var api_key := SettingsManager.get_gemini_api_key()

	if api_key.is_empty():
		printerr("[GeminiLive] Gemini API key not found.")
		connection_failed.emit("Gemini API key not found.")
		return

	print("[GeminiLive] Connecting to Gemini Live API...")

	var url := WS_ENDPOINT + "?key=" + api_key

	var error := websocket.connect_to_url(url)

	if error != OK:
		printerr(
			"[GeminiLive] WebSocket connection failed. Error: ",
			error
		)

		connection_failed.emit(
			"WebSocket connection failed: " + str(error)
		)

		return

	print("[GeminiLive] Connection request sent.")


func _read_messages() -> void:
	while websocket.get_available_packet_count() > 0:

		var packet := websocket.get_packet()

		if packet.is_empty():
			continue

		var text := packet.get_string_from_utf8()

		print("[GeminiLive] Received:")
		print(text)

		var json : Variant= JSON.parse_string(text)

		if json == null:
			printerr("[GeminiLive] Failed to parse JSON response.")
			continue

		if not json is Dictionary:
			continue

		server_message.emit(json)

		_handle_server_message(json)


func _handle_server_message(message: Dictionary) -> void:

	# Gemini sends this after successfully processing
	# our initial setup message.
	if message.has("setupComplete"):

		print("[GeminiLive] Setup completed successfully!")

		is_setup_complete = true

		setup_completed.emit()


func send_setup() -> void:

	if websocket.get_ready_state() != WebSocketPeer.STATE_OPEN:
		printerr("[GeminiLive] Cannot send setup. WebSocket is not open.")
		return

	var setup_message := {
		"setup": {
			"model": "models/" + MODEL,

			"generationConfig": {
				"responseModalities": ["AUDIO"]
			},

			"systemInstruction": {
				"parts": [
					{
						"text":
						"You are a real-time translation assistant. " +
						"For now, wait for audio input. " +
						"Do not respond until audio is provided."
					}
				]
			}
		}
	}

	var json_string := JSON.stringify(setup_message)

	print("[GeminiLive] Sending setup message...")

	websocket.send_text(json_string)


func disconnect_from_gemini() -> void:

	if websocket.get_ready_state() == WebSocketPeer.STATE_OPEN:
		print("[GeminiLive] Disconnecting...")

		websocket.close()

	is_connected = false
	is_setup_complete = false
