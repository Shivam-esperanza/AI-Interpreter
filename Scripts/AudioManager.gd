extends Node

## AudioManager
## Singleton responsible for microphone recording, audio stream capture, 
## saving WAV files, and audio bus management.

# Signals
signal recording_started
signal recording_stopped(saved_path: String)
signal recording_failed(error_msg: String)

const RECORDINGS_DIR := "user://recordings/"
const RECORD_BUS_NAME := "Record"

var _audio_player: AudioStreamPlayer
var _effect_capture: AudioEffectCapture
var _recording_data: PackedFloat32Array = PackedFloat32Array()
var _is_recording: bool = false
var _record_bus_idx: int = -1

func _ready() -> void:
	_setup_audio_bus()

## Configures dedicated audio bus, capture effect, and audio player for microphone input.
func _setup_audio_bus() -> void:
	# Request runtime permissions if required by OS platform (e.g., mobile)
	if OS.has_feature("mobile") or OS.has_feature("android"):
		OS.request_permissions()

	# Find existing Record bus or create a new dedicated bus
	_record_bus_idx = AudioServer.get_bus_index(RECORD_BUS_NAME)
	if _record_bus_idx == -1:
		AudioServer.add_bus()
		_record_bus_idx = AudioServer.bus_count - 1
		AudioServer.set_bus_name(_record_bus_idx, RECORD_BUS_NAME)
		AudioServer.set_bus_mute(_record_bus_idx, true) # Mute bus to prevent audio feedback
		
		_effect_capture = AudioEffectCapture.new()
		AudioServer.add_bus_effect(_record_bus_idx, _effect_capture)
	else:
		# Locate existing capture effect on bus
		for i in range(AudioServer.get_bus_effect_count(_record_bus_idx)):
			var effect := AudioServer.get_bus_effect(_record_bus_idx, i)
			if effect is AudioEffectCapture:
				_effect_capture = effect as AudioEffectCapture
				break
		if not _effect_capture:
			_effect_capture = AudioEffectCapture.new()
			AudioServer.add_bus_effect(_record_bus_idx, _effect_capture)

	# Instantiate audio player node for microphone stream input
	_audio_player = AudioStreamPlayer.new()
	_audio_player.name = "MicrophonePlayer"
	_audio_player.bus = RECORD_BUS_NAME
	var mic_stream := AudioStreamMicrophone.new()
	_audio_player.stream = mic_stream
	add_child(_audio_player)

func _process(_delta: float) -> void:
	if _is_recording and _effect_capture:
		var frames_avail := _effect_capture.get_frames_available()
		if frames_avail > 0:
			var buffer := _effect_capture.get_buffer(frames_avail)
			for frame in buffer:
				_recording_data.append(frame.x)
				_recording_data.append(frame.y)

## Starts microphone recording. Returns true on success.
func start_recording() -> bool:
	if _is_recording:
		return false

	if not _audio_player or not _effect_capture:
		var err := "Audio capture system is not properly initialized."
		printerr("[AudioManager] ", err)
		recording_failed.emit(err)
		return false
		
	# Clear buffers prior to new recording
	_recording_data.clear()
	_effect_capture.clear_buffer()
	
	_audio_player.play()
	_is_recording = true
	recording_started.emit()
	return true

## Stops microphone recording, encodes WAV file, and returns absolute file path.
func stop_recording() -> String:
	if not _is_recording:
		return ""
		
	_is_recording = false
	_audio_player.stop()
	
	# Fetch remaining frame buffer
	if _effect_capture:
		var frames_avail := _effect_capture.get_frames_available()
		if frames_avail > 0:
			var buffer := _effect_capture.get_buffer(frames_avail)
			for frame in buffer:
				_recording_data.append(frame.x)
				_recording_data.append(frame.y)
				
	if _recording_data.is_empty():
		var err := "No audio data was captured during recording."
		printerr("[AudioManager] ", err)
		recording_failed.emit(err)
		return ""
		
	# Automatically create user recordings folder if missing
	var dir_err := DirAccess.make_dir_recursive_absolute(RECORDINGS_DIR)
	if dir_err != OK and dir_err != ERR_ALREADY_EXISTS:
		var err := "Failed to create recordings directory: Error code " + str(dir_err)
		printerr("[AudioManager] ", err)
		recording_failed.emit(err)
		return ""
		
	# Format timestamped filename
	var timestamp := Time.get_datetime_string_from_system().replace(":", "-").replace("T", "_")
	var file_name := "recording_" + timestamp + ".wav"
	var res_path := RECORDINGS_DIR + file_name
	
	# Save float samples into WAV file
	var saved_abs_path := _save_wav_file(res_path, _recording_data)
	if saved_abs_path.is_empty():
		var err := "Failed to encode and save WAV file."
		recording_failed.emit(err)
		return ""
		
	print("[AudioManager] Recording saved successfully at: ", saved_abs_path)
	recording_stopped.emit(saved_abs_path)
	return saved_abs_path

## Encodes stereo float samples into 16-bit PCM WAV stream and writes to disk.
func _save_wav_file(path: String, samples: PackedFloat32Array) -> String:
	var mix_rate := int(AudioServer.get_mix_rate())
	var sample_count := samples.size()
	
	# Allocate 2 bytes per 16-bit sample
	var byte_data := PackedByteArray()
	byte_data.resize(sample_count * 2)
	
	for i in range(sample_count):
		var float_sample := samples[i]
		var clamped := clampf(float_sample, -1.0, 1.0)
		var int16_val := int(clamped * 32767.0)
		byte_data.encode_s16(i * 2, int16_val)
		
	var wav_stream := AudioStreamWAV.new()
	wav_stream.data = byte_data
	wav_stream.format = AudioStreamWAV.FORMAT_16_BITS
	wav_stream.mix_rate = mix_rate
	wav_stream.stereo = true
	
	var err := wav_stream.save_to_wav(path)
	if err != OK:
		printerr("[AudioManager] Error saving WAV file to ", path, ": ", err)
		return ""
		
	return ProjectSettings.globalize_path(path)

## Returns current recording state.
func is_recording() -> bool:
	return _is_recording
