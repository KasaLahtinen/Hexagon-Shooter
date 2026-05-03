extends Node

var player: AudioStreamPlayer
var playback: AudioStreamGeneratorPlayback
var sample_hz: float = 44100.0

class Voice:
	var active: bool = false
	var type: int = 0 # 0: Square, 1: Noise, 2: Sine
	var phase: float = 0.0
	var freq: float = 440.0
	var freq_slide: float = 0.0
	var amp: float = 0.0
	var amp_decay: float = 0.0

var voices: Array[Voice] = []
const POOL_SIZE = 24

# Sequencer Variables
var samples_per_step: int = int((60.0 / 120.0) / 4.0 * 44100.0) # 16th notes at 120 BPM
var sample_counter: int = 0
var current_step: int = 0
var combo_level: int = 0

func set_combo(combo: int):
	combo_level = combo
	var new_bpm = 120.0 + min(combo * 2.0, 60.0) # Speeds up to max 180 BPM
	samples_per_step = int((60.0 / new_bpm) / 4.0 * sample_hz)

func _ready():
	process_mode = Node.PROCESS_MODE_ALWAYS # Keep playing when paused
	for i in range(POOL_SIZE):
		voices.append(Voice.new())
		
	player = AudioStreamPlayer.new()
	add_child(player)
	
	var stream = AudioStreamGenerator.new()
	stream.mix_rate = sample_hz
	stream.buffer_length = 0.1 # short buffer for low latency
	player.stream = stream
	player.play()
	
	playback = player.get_stream_playback()

func _process(_delta):
	_fill_buffer()

func _fill_buffer():
	if not playback: return
	var frames_available = playback.get_frames_available()
	if frames_available <= 0: return
	
	for i in range(frames_available):
		# Sequencer logic per sample for perfect timing
		sample_counter += 1
		if sample_counter >= samples_per_step:
			sample_counter -= samples_per_step
			_play_step(current_step)
			current_step = (current_step + 1) % 16
			
		var sample = 0.0
		
		for v in voices:
			if not v.active: continue
			
			v.freq = max(10.0, v.freq - v.freq_slide) # slide frequency down
			v.amp -= v.amp_decay   # decay amplitude
			
			if v.amp <= 0.0:
				v.active = false
				continue
				
			var inc = v.freq / sample_hz
			v.phase += inc
			if v.phase > 1.0:
				v.phase -= 1.0
				
			var val = 0.0
			if v.type == 0: # Square
				val = 1.0 if v.phase < 0.5 else -1.0
			elif v.type == 1: # Noise
				val = randf() * 2.0 - 1.0
			elif v.type == 2: # Sine
				val = sin(v.phase * TAU)
				
			sample += val * v.amp
			
		# Hard limit to avoid clipping
		sample = clamp(sample, -1.0, 1.0)
		playback.push_frame(Vector2(sample, sample))

func _trigger_voice(v_type: int, v_freq: float, v_slide: float, v_amp: float, v_decay: float):
	for v in voices:
		if not v.active:
			v.active = true
			v.type = v_type
			v.freq = v_freq
			v.freq_slide = v_slide
			v.amp = v_amp
			v.amp_decay = v_decay
			v.phase = 0.0
			return

func play_match_sfx():
	# A minor pentatonic scale frequencies
	var pentatonic = [440.0, 523.25, 587.33, 659.25, 783.99, 880.0, 1046.50]
	var idx = combo_level % pentatonic.size()
	var base_freq = pentatonic[idx]
	
	# Play a pleasant harmony (Sine wave for a glassy bell sound)
	_trigger_voice(2, base_freq, 0.0, 0.2, 0.00003)
	_trigger_voice(2, base_freq * 1.5, 0.0, 0.1, 0.00004) # Perfect fifth

func play_damage_sfx():
	# A sharp, percussive retro "zap" that doesn't muddy the mix
	_trigger_voice(1, 0.0, 0.0, 0.25, 0.0001) # Short, punchy noise burst
	_trigger_voice(0, 220.0, 0.1, 0.25, 0.0001) # Rapidly descending square wave (A3 down)

func _play_step(step: int):
	# Kick on every beat
	if step % 4 == 0:
		_play_kick()
	
	# Hats layer
	if combo_level >= 2:
		if step % 4 == 2:
			_play_hat() # 8th offbeat syncopation (classic house hat)
		if combo_level >= 5 and step % 2 == 1:
			_play_hat() # frantic 16th note hats
	
	# Bass layer
	var bass_notes = [55.0, 55.0, 65.4, 55.0, 73.4, 73.4, 65.4, 65.4]
	var note_idx = int(step * 0.5) % 8
	
	if combo_level >= 1:
		if step % 2 == 0: # 8th notes driving bass
			_play_bass(bass_notes[note_idx])
	else:
		if step % 4 == 0: # Sparse quarter note bass for combo 0
			_play_bass(bass_notes[note_idx])

func _play_kick():
	_trigger_voice(2, 150.0, 0.02, 0.5, 0.00008) # Quick sine drop

func _play_hat():
	_trigger_voice(1, 0.0, 0.0, 0.15, 0.0002) # Short percussive noise

func _play_bass(freq: float):
	_trigger_voice(0, freq, 0.0, 0.08, 0.00002) # Smooth square sub
