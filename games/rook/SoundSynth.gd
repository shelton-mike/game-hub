extends Node

var _players: Array[AudioStreamPlayer] = []
var _streams: Dictionary = {}

func _ready() -> void:
	for i in range(4):
		var p := AudioStreamPlayer.new()
		add_child(p)
		_players.append(p)
	
	_streams["card_tap"] = _build_tone([620.0], 0.045, true)
	_streams["card_play"] = _build_tone([340.0, 480.0], 0.075, true)
	_streams["trump_set"] = _build_tone([523.25, 659.25, 783.99], 0.11, false)
	_streams["trick_win"] = _build_tone([440.0, 587.33], 0.12, false)
	_streams["win_fanfare"] = _build_tone([523.25, 659.25, 783.99, 1046.50], 0.16, false)

func play(sfx_name: String) -> void:
	if not _streams.has(sfx_name):
		return
	for p in _players:
		if not p.playing:
			p.stream = _streams[sfx_name]
			p.play()
			return

func _build_tone(freqs: Array, note_dur: float, percussive: bool) -> AudioStreamWAV:
	var mix_rate := 22050
	var note_samples := int(mix_rate * note_dur)
	var total_samples := note_samples * freqs.size()
	var data := PackedByteArray()
	data.resize(total_samples * 2)
	
	var idx := 0
	for f in freqs:
		for n in range(note_samples):
			var t := float(n) / float(mix_rate)
			var progress := float(n) / float(note_samples)
			var env := (1.0 - progress) * (1.0 - progress) if percussive else sin(progress * PI)
			var wave := sin(TAU * float(f) * t)
			if percussive:
				wave += 0.35 * sin(TAU * float(f) * 2.3 * t)
			var sample := int(clamp(wave * env * 0.45, -1.0, 1.0) * 32767.0)
			data.encode_s16(idx, sample)
			idx += 2
	
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = mix_rate
	wav.stereo = false
	wav.data = data
	return wav
