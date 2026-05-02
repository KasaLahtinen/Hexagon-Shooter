extends Node

var player: AudioStreamPlayer
var playback: AudioStreamGeneratorPlayback
var sample_hz: float = 44100.0

class Voice:
	var active: bool = false
	var type: int = 0 # 0: Square, 1: Noise
	var phase: float = 0.0
	var freq: float = 440.0
	var freq_slide: float = 0.0
	var amp: float = 0.0
	var amp_decay: float = 0.0

var voices: Array[Voice] = []
const POOL_SIZE = 16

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
				
			sample += val * v.amp
			
		# Hard limit to avoid clipping
		sample = clamp(sample, -1.0, 1.0)
		playback.push_frame(Vector2(sample, sample))

func play_match_sfx():
	for v in voices:
		if not v.active:
			v.active = true
			v.type = 0 # Square wave for "pew"
			v.freq = 880.0
			v.freq_slide = 0.1 # drops freq per sample
			v.amp = 0.2
			v.amp_decay = 0.00003 # approx 0.15s decay
			v.phase = 0.0
			return

func play_damage_sfx():
	for v in voices:
		if not v.active:
			v.active = true
			v.type = 1 # White Noise for "crunch"
			v.freq = 0.0
			v.freq_slide = 0.0
			v.amp = 0.4
			v.amp_decay = 0.00003 # approx 0.3s decay
			v.phase = 0.0
			return
