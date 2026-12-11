extends Node
class_name PigsSoundFX

const SAMPLE_RATE := 22050.0

var player: AudioStreamPlayer
var playback: AudioStreamGeneratorPlayback

func _ready() -> void:
	player = AudioStreamPlayer.new()
	var stream := AudioStreamGenerator.new()
	stream.mix_rate = SAMPLE_RATE
	stream.buffer_length = 0.8
	player.stream = stream
	add_child(player)
	player.play()
	playback = player.get_stream_playback()

## Drop whatever is still playing. (Godot 4.7 refuses clear_buffer() while the
## player is running, so restart the player instead.)
func _restart() -> void:
	player.stop()
	player.play()
	playback = player.get_stream_playback()

func play_roll() -> void:
	if not playback:
		return
	_restart()
	var total_samples := int(SAMPLE_RATE * 0.45)
	var phase := 0.0
	for i in range(total_samples):
		var t := float(i) / SAMPLE_RATE
		# Multi-tap plastic clatter bursts that slow down
		var burst := maxf(0.0, sin(t * 42.0 - t * t * 35.0))
		var env := pow(burst, 4.0) * (1.0 - (t / 0.45))
		var freq := 240.0 + 180.0 * burst
		phase = fmod(phase + freq / SAMPLE_RATE, 1.0)
		var sample := (sin(phase * TAU) * 0.6 + randf_range(-0.4, 0.4)) * env * 0.45
		playback.push_frame(Vector2(sample, sample))

func play_score() -> void:
	_play_arpeggio([523.25, 659.25], 0.08, 0.35) # C5 -> E5

func play_double_score() -> void:
	# Bright, celebratory double-roll chime (C5 -> E5 -> G5 -> B5 -> C6)
	_play_arpeggio([523.25, 659.25, 783.99, 987.77, 1046.50], 0.065, 0.42)

func play_bank() -> void:
	_play_arpeggio([523.25, 659.25, 783.99], 0.085, 0.4) # C5 -> E5 -> G5

func play_pig_out() -> void:
	if not playback:
		return
	_restart()
	var duration := 0.42
	var total_samples := int(SAMPLE_RATE * duration)
	var phase := 0.0
	for i in range(total_samples):
		var t := float(i) / SAMPLE_RATE
		var progress := t / duration
		# Descending snort/buzzer slide
		var freq := lerpf(190.0, 72.0, progress) + sin(t * 95.0) * 18.0
		phase = fmod(phase + freq / SAMPLE_RATE, 1.0)
		var saw := (phase * 2.0) - 1.0
		var env := sin(minf(progress * 8.0, 1.0) * PI * 0.5) * (1.0 - progress)
		var sample := clampf(saw * 0.7 + sin(phase * TAU) * 0.3, -1.0, 1.0) * env * 0.45
		playback.push_frame(Vector2(sample, sample))

func play_win() -> void:
	_play_arpeggio([523.25, 659.25, 783.99, 1046.50], 0.11, 0.45) # C5 -> E5 -> G5 -> C6

func _play_arpeggio(notes: Array, note_len: float, volume: float) -> void:
	if not playback:
		return
	_restart()
	var samples_per_note := int(SAMPLE_RATE * note_len)
	for freq in notes:
		var phase := 0.0
		for i in range(samples_per_note):
			var progress := float(i) / float(samples_per_note)
			phase = fmod(phase + float(freq) / SAMPLE_RATE, 1.0)
			var env := (1.0 - progress) * minf(progress * 15.0, 1.0)
			var sample := sin(phase * TAU) * env * volume
			playback.push_frame(Vector2(sample, sample))
