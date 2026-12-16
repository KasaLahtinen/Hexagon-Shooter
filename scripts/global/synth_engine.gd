extends Node

## Procedural 4-bar evolving rhythm & SFX synthesizer.
## Runs a sample-accurate 16th-note sequencer with a 32-voice DSP pool,
## 1-pole resonant/low-pass filtering, stereo panning, and soft-clipping.

signal step_triggered(step_in_phrase: int, step_in_bar: int, bar_index: int)
signal beat_triggered(beat_in_bar: int, bar_index: int)
signal tier_changed(new_tier: int, tier_name: String)

const POOL_SIZE: int = 24
const SAMPLE_HZ: float = 22050.0
const INV_SAMPLE_HZ: float = 1.0 / SAMPLE_HZ
const SINE_LUT_SIZE: int = 256
const STEPS_PER_BAR: int = 16
const BARS_PER_PHRASE: int = 4
const STEPS_PER_PHRASE: int = 64

const TIER_NAMES: Array[String] = ["PULSE", "GROOVE", "DRIVE", "SURGE", "OVERDRIVE"]

# Default Am -> F -> C -> G progression (used as fallback when a theme omits music fields)
const BAR_BASS_HZ: Array[float] = [55.0, 43.65, 65.41, 49.00]
const BAR_CHORDS_HZ: Array = [
	[220.0, 261.63, 329.63, 392.0],   # Am7
	[174.61, 220.0, 261.63, 329.63],  # Fmaj7
	[261.63, 329.63, 392.0, 493.88],  # Cmaj7
	[196.0, 246.94, 293.66, 392.0]    # G6
]
const ARP_PATTERN: Array[int] = [0, 1, 2, 3, 2, 1, 3, 0]
const DEFAULT_LEAD_STEPS: Array[int] = [0, 3, 6, 10, 14]
const DEFAULT_KICK_MASK: int = (1 << 0) | (1 << 4) | (1 << 8) | (1 << 12)
const DEFAULT_SNARE_MASK: int = (1 << 4) | (1 << 12)
const DEFAULT_HAT_CLOSED_MASK: int = (1 << 2) | (1 << 6) | (1 << 10) | (1 << 14)
const DEFAULT_HAT_OFFBEAT_MASK: int = (1 << 1) | (1 << 3) | (1 << 5) | (1 << 7) | (1 << 9) | (1 << 11) | (1 << 13) | (1 << 15)

class Voice:
	var active: bool = false
	var type: int = 0 # 0: Square, 1: Noise, 2: Sine, 3: Saw, 4: Triangle
	var phase: float = 0.0
	var freq: float = 440.0
	var phase_inc: float = 440.0 / 22050.0
	var freq_slide_mul: float = 1.0
	var has_slide: bool = false
	var amp: float = 0.0
	var amp_decay_mul: float = 0.999
	var cutoff: float = 1.0
	var lp_state: float = 0.0
	var hp_mode: bool = false
	var pan: float = 0.0 # -1.0 left .. 1.0 right
	var gain_l: float = 1.0
	var gain_r: float = 1.0

var player: AudioStreamPlayer
var playback: AudioStreamGeneratorPlayback
var voices: Array[Voice] = []
var _active_voices: Array[Voice] = []
var _sine_lut: PackedFloat32Array = PackedFloat32Array()
var _mix_l: PackedFloat32Array = PackedFloat32Array()
var _mix_r: PackedFloat32Array = PackedFloat32Array()
var _frame_buf: PackedVector2Array = PackedVector2Array()

# Sequencer & Musical State
var current_bpm: float = 112.0
var target_bpm: float = 112.0
var samples_per_step: int = int((60.0 / 112.0) / 4.0 * SAMPLE_HZ)
var sample_counter: int = 0
var current_step: int = 0 # 0..63
var combo_level: int = 0
var intensity_tier: int = 0
var core_danger: bool = false
var slow_mo_active: bool = false
var menu_mode: bool = true
var audio_suspended: bool = false
var _web_audio_unlocked: bool = false

# Master filter state
var master_cutoff: float = 0.18
var target_master_cutoff: float = 0.18
var master_lp_l: float = 0.0
var master_lp_r: float = 0.0

# Active Theme Music Profile (BPM & tempo curve remain locked across themes)
var _bar_bass_hz: Array[float] = BAR_BASS_HZ.duplicate()
var _bar_chords_hz: Array = BAR_CHORDS_HZ.duplicate(true)
var _arp_pattern: Array[int] = ARP_PATTERN.duplicate()
var _lead_mask: int = (1 << 0) | (1 << 3) | (1 << 6) | (1 << 10) | (1 << 14)
var _kick_mask: int = DEFAULT_KICK_MASK
var _snare_mask: int = DEFAULT_SNARE_MASK
var _hat_closed_mask: int = DEFAULT_HAT_CLOSED_MASK
var _hat_offbeat_mask: int = DEFAULT_HAT_OFFBEAT_MASK
var _bass_wave: int = 3
var _bass_cutoff_bias: float = 0.0
var _arp_wave: int = 4
var _arp_cutoff: float = 0.42
var _lead_wave: int = 3
var _lead_cutoff: float = 0.38
var _stab_wave: int = 3
var _stab_cutoff: float = 0.55
var _menu_bass_wave: int = 4
var _menu_pad_wave: int = 2
var _master_filter_bias: float = 0.0

# Queued step notifications emitted safely in _process
var _pending_steps: Array[int] = []

# Opt-in profiling counters (zero overhead when false)
var profiling_enabled: bool = false
var prof_last_fill_usec: int = 0
var prof_last_frames_filled: int = 0
var prof_last_active_voices: int = 0
var prof_underrun_count: int = 0

func _ready():
	process_mode = Node.PROCESS_MODE_ALWAYS
	_sine_lut.resize(SINE_LUT_SIZE)
	for i in range(SINE_LUT_SIZE):
		_sine_lut[i] = sin((float(i) / float(SINE_LUT_SIZE)) * TAU)

	for i in range(POOL_SIZE):
		voices.append(Voice.new())

	player = AudioStreamPlayer.new()
	player.playback_type = AudioServer.PLAYBACK_TYPE_STREAM
	add_child(player)

	var stream = AudioStreamGenerator.new()
	stream.mix_rate = SAMPLE_HZ
	stream.buffer_length = 0.20 if OS.has_feature("web") else 0.10
	player.stream = stream
	player.play()
	playback = player.get_stream_playback()
	apply_music_profile(Palette.get_music_profile())
	_recompute_musical_targets()

func _input(event: InputEvent) -> void:
	if OS.has_feature("web") and not _web_audio_unlocked and not audio_suspended:
		if (event is InputEventMouseButton or event is InputEventKey or event is InputEventScreenTouch) and event.is_pressed():
			ensure_audio_started()
			_web_audio_unlocked = true

## Ensures the procedural audio player is active and its generator playback is bound (especially after Web autoplay unlock).
func ensure_audio_started() -> void:
	if not is_instance_valid(player):
		return
	if not player.playing:
		player.play()
	playback = player.get_stream_playback()

func _process(delta: float):
	if audio_suspended:
		return
	# Smooth BPM & master filter transitions (ramp up briskly, ease down smoothly on mismatch)
	var bpm_rate: float = 5.0 if target_bpm >= current_bpm else 2.2
	current_bpm = lerp(current_bpm, target_bpm, min(1.0, delta * bpm_rate))
	master_cutoff = lerp(master_cutoff, target_master_cutoff, min(1.0, delta * 6.0))
	samples_per_step = max(512, int((60.0 / current_bpm) / 4.0 * SAMPLE_HZ))

	_fill_buffer()

	if not _pending_steps.is_empty():
		for step_idx in _pending_steps:
			var step_in_bar = step_idx % STEPS_PER_BAR
			var bar_idx = floori(float(step_idx) / float(STEPS_PER_BAR)) % BARS_PER_PHRASE
			step_triggered.emit(step_idx, step_in_bar, bar_idx)
			if step_in_bar % 4 == 0:
				beat_triggered.emit(floori(float(step_in_bar) / 4.0), bar_idx)
		_pending_steps.clear()

func _fill_buffer():
	if not playback:
		return
	var frames_available: int = playback.get_frames_available()
	if frames_available <= 0:
		return

	var prof_t0: int = 0
	if profiling_enabled:
		prof_t0 = Time.get_ticks_usec()
		if frames_available >= int(SAMPLE_HZ * 0.092):
			prof_underrun_count += 1

	if _mix_l.size() != frames_available:
		_mix_l.resize(frames_available)
		_mix_r.resize(frames_available)
		_frame_buf.resize(frames_available)
	_mix_l.fill(0.0)
	_mix_r.fill(0.0)

	var min_inc: float = 18.0 * INV_SAMPLE_HZ
	var lut: PackedFloat32Array = _sine_lut
	var offset: int = 0
	var remaining: int = frames_available

	while remaining > 0:
		var until_step: int = maxi(1, samples_per_step - sample_counter)
		var chunk: int = mini(remaining, until_step)
		var end_idx: int = offset + chunk

		for vi in range(_active_voices.size() - 1, -1, -1):
			var v: Voice = _active_voices[vi]
			var phase: float = v.phase
			var phase_inc: float = v.phase_inc
			var slide: float = v.freq_slide_mul
			var has_slide: bool = v.has_slide
			var amp: float = v.amp
			var decay: float = v.amp_decay_mul
			var cutoff: float = v.cutoff
			var lp: float = v.lp_state
			var hp: bool = v.hp_mode
			var gl: float = v.gain_l
			var gr: float = v.gain_r

			match v.type:
				0: # Square
					for i in range(offset, end_idx):
						if has_slide:
							phase_inc = maxf(min_inc, phase_inc * slide)
						amp *= decay
						if amp < 0.001:
							v.active = false
							break
						phase += phase_inc
						if phase >= 1.0:
							phase -= 1.0
						var raw: float = 1.0 if phase < 0.5 else -1.0
						lp += cutoff * (raw - lp)
						var out: float = ((raw - lp) if hp else lp) * amp
						_mix_l[i] += out * gl
						_mix_r[i] += out * gr
				1: # Noise
					for i in range(offset, end_idx):
						amp *= decay
						if amp < 0.001:
							v.active = false
							break
						var raw: float = randf() * 2.0 - 1.0
						lp += cutoff * (raw - lp)
						var out: float = ((raw - lp) if hp else lp) * amp
						_mix_l[i] += out * gl
						_mix_r[i] += out * gr
				2: # Sine (256-entry LUT)
					for i in range(offset, end_idx):
						if has_slide:
							phase_inc = maxf(min_inc, phase_inc * slide)
						amp *= decay
						if amp < 0.001:
							v.active = false
							break
						phase += phase_inc
						if phase >= 1.0:
							phase -= 1.0
						var raw: float = lut[int(phase * 256.0) & 255]
						lp += cutoff * (raw - lp)
						var out: float = ((raw - lp) if hp else lp) * amp
						_mix_l[i] += out * gl
						_mix_r[i] += out * gr
				3: # Saw
					for i in range(offset, end_idx):
						if has_slide:
							phase_inc = maxf(min_inc, phase_inc * slide)
						amp *= decay
						if amp < 0.001:
							v.active = false
							break
						phase += phase_inc
						if phase >= 1.0:
							phase -= 1.0
						var raw: float = (phase * 2.0) - 1.0
						lp += cutoff * (raw - lp)
						var out: float = ((raw - lp) if hp else lp) * amp
						_mix_l[i] += out * gl
						_mix_r[i] += out * gr
				4: # Triangle
					for i in range(offset, end_idx):
						if has_slide:
							phase_inc = maxf(min_inc, phase_inc * slide)
						amp *= decay
						if amp < 0.001:
							v.active = false
							break
						phase += phase_inc
						if phase >= 1.0:
							phase -= 1.0
						var raw: float = 1.0 - absf(phase * 4.0 - 2.0)
						lp += cutoff * (raw - lp)
						var out: float = ((raw - lp) if hp else lp) * amp
						_mix_l[i] += out * gl
						_mix_r[i] += out * gr

			v.phase = phase
			v.phase_inc = phase_inc
			v.amp = amp
			v.lp_state = lp
			if not v.active:
				_active_voices.remove_at(vi)

		sample_counter += chunk
		if sample_counter >= samples_per_step:
			sample_counter -= samples_per_step
			_play_step(current_step)
			_pending_steps.append(current_step)
			current_step = (current_step + 1) % STEPS_PER_PHRASE

		offset = end_idx
		remaining -= chunk

	var eff_mc: float = clampf(master_cutoff * (2.0 - master_cutoff), 0.04, 1.0)
	var lp_l: float = master_lp_l
	var lp_r: float = master_lp_r
	for i in range(frames_available):
		lp_l += eff_mc * (_mix_l[i] - lp_l)
		lp_r += eff_mc * (_mix_r[i] - lp_r)
		var sl: float = lp_l * 1.15
		var sr: float = lp_r * 1.15
		_frame_buf[i] = Vector2(sl / (1.0 + absf(sl)), sr / (1.0 + absf(sr)))
	master_lp_l = lp_l
	master_lp_r = lp_r
	playback.push_buffer(_frame_buf)

	if profiling_enabled:
		prof_last_fill_usec = Time.get_ticks_usec() - prof_t0
		prof_last_frames_filled = frames_available
		prof_last_active_voices = _active_voices.size()

## Advances the sequencer by `steps` 16th-note steps (useful for deterministic testing).
func step_sequencer_for_test(steps: int) -> Array[Vector2]:
	var outputs: Array[Vector2] = []
	for s in range(steps):
		_play_step(current_step)
		var step_in_bar = current_step % STEPS_PER_BAR
		var bar_idx = floori(float(current_step) / float(STEPS_PER_BAR)) % BARS_PER_PHRASE
		step_triggered.emit(current_step, step_in_bar, bar_idx)
		if step_in_bar % 4 == 0:
			beat_triggered.emit(floori(float(step_in_bar) / 4.0), bar_idx)
		current_step = (current_step + 1) % STEPS_PER_PHRASE

		# Synthesize 1 sample frame from active voices to verify DSP bounds
		var mix_l: float = 0.0
		var mix_r: float = 0.0
		for v in voices:
			if not v.active:
				continue
			v.phase = fmod(v.phase + v.freq / SAMPLE_HZ, 1.0)
			var raw: float = sin(v.phase * TAU) if v.type == 2 else (v.phase * 2.0 - 1.0)
			v.lp_state += v.cutoff * (raw - v.lp_state)
			var out: float = v.lp_state * v.amp
			mix_l += out
			mix_r += out
		var out_l: float = mix_l / (1.0 + abs(mix_l))
		var out_r: float = mix_r / (1.0 + abs(mix_r))
		outputs.append(Vector2(out_l, out_r))
	return outputs

func set_combo(combo: int):
	combo_level = max(0, combo)
	_recompute_musical_targets()

func set_danger(is_danger: bool):
	core_danger = is_danger
	_recompute_musical_targets()

func set_slow_mo(active: bool):
	slow_mo_active = active
	_recompute_musical_targets()

func set_menu_mode(in_menu: bool):
	menu_mode = in_menu
	_recompute_musical_targets()

func reset_run():
	combo_level = 0
	core_danger = false
	slow_mo_active = false
	menu_mode = false
	current_step = 0
	sample_counter = 0
	_recompute_musical_targets()
	current_bpm = target_bpm

func _recompute_musical_targets():
	var old_tier = intensity_tier
	if combo_level >= 21:
		intensity_tier = 4
	elif combo_level >= 13:
		intensity_tier = 3
	elif combo_level >= 7:
		intensity_tier = 2
	elif combo_level >= 3:
		intensity_tier = 1
	else:
		intensity_tier = 0

	if menu_mode:
		target_bpm = 112.0
		target_master_cutoff = clampf(0.18 + _master_filter_bias * 0.5, 0.12, 0.32)
	else:
		var tier_bpms: Array[float] = [118.0, 124.0, 132.0, 140.0, 150.0]
		var extra_bpm: float = min(float(max(0, combo_level - 21)) * 0.4, 4.0) if intensity_tier == 4 else 0.0
		target_bpm = tier_bpms[intensity_tier] + extra_bpm
		if slow_mo_active:
			target_bpm *= 0.72
			target_master_cutoff = 0.25
		else:
			var tier_cutoffs: Array[float] = [0.58, 0.70, 0.82, 0.92, 0.98]
			target_master_cutoff = clampf(tier_cutoffs[intensity_tier] + _master_filter_bias, 0.40, 1.0)

	if intensity_tier != old_tier and not menu_mode:
		tier_changed.emit(intensity_tier, TIER_NAMES[intensity_tier])

func get_bpm() -> float:
	return current_bpm

func get_beat_duration() -> float:
	return 60.0 / max(1.0, current_bpm)

## Returns normalized progress (0.0 .. 1.0) within the current quarter-note beat.
func get_beat_phase() -> float:
	var step_in_beat: int = current_step % 4
	var step_frac: float = clamp(float(sample_counter) / float(max(1, samples_per_step)), 0.0, 1.0)
	return clamp((float(step_in_beat) + step_frac) / 4.0, 0.0, 1.0)

## Returns a sharp beat-kick envelope (1.0 on downbeat, decaying quickly to 0.0).
func get_beat_pulse() -> float:
	var phase: float = get_beat_phase()
	return pow(1.0 - phase, 3.0)

func get_intensity_tier() -> int:
	return intensity_tier

func get_tier_name() -> String:
	return TIER_NAMES[intensity_tier]

## Applies a per-theme procedural music profile (chords, bass, arp, drum steps, waveforms, and filter bias).
## Keeps BPM and the 5-tier tempo curve locked across themes for gameplay & leaderboard fairness.
func apply_music_profile(profile: Dictionary) -> void:
	_bar_bass_hz = BAR_BASS_HZ.duplicate()
	var raw_bass: Variant = profile.get("bar_bass_hz", null)
	if raw_bass is Array and raw_bass.size() == BARS_PER_PHRASE:
		var valid_bass: Array[float] = []
		for hz in raw_bass:
			valid_bass.append(clampf(float(hz), 24.0, 440.0))
		_bar_bass_hz = valid_bass

	_bar_chords_hz = BAR_CHORDS_HZ.duplicate(true)
	var raw_chords: Variant = profile.get("bar_chords_hz", null)
	if raw_chords is Array and raw_chords.size() == BARS_PER_PHRASE:
		var parsed_chords: Array = []
		var chords_ok: bool = true
		for raw_bar in raw_chords:
			if not (raw_bar is Array) or raw_bar.size() < 4:
				chords_ok = false
				break
			var bar_notes: Array[float] = []
			for n in raw_bar:
				bar_notes.append(clampf(float(n), 55.0, 2000.0))
			parsed_chords.append(bar_notes)
		if chords_ok:
			_bar_chords_hz = parsed_chords

	_arp_pattern = ARP_PATTERN.duplicate()
	var raw_arp: Variant = profile.get("arp_pattern", null)
	if raw_arp is Array and not raw_arp.is_empty():
		var parsed_arp: Array[int] = []
		for idx in raw_arp:
			parsed_arp.append(clampi(int(idx), 0, 3))
		_arp_pattern = parsed_arp

	var default_lead_mask: int = _steps_to_mask(DEFAULT_LEAD_STEPS, 0)
	_lead_mask = _steps_to_mask(profile.get("lead_steps", null), default_lead_mask)

	var drums: Variant = profile.get("drum_steps", {})
	if drums is Dictionary:
		_kick_mask = _steps_to_mask(drums.get("kick", null), DEFAULT_KICK_MASK)
		_snare_mask = _steps_to_mask(drums.get("snare", null), DEFAULT_SNARE_MASK)
		_hat_closed_mask = _steps_to_mask(drums.get("hat_closed", null), DEFAULT_HAT_CLOSED_MASK)
		_hat_offbeat_mask = _steps_to_mask(drums.get("hat_offbeat", null), DEFAULT_HAT_OFFBEAT_MASK)
	else:
		_kick_mask = DEFAULT_KICK_MASK
		_snare_mask = DEFAULT_SNARE_MASK
		_hat_closed_mask = DEFAULT_HAT_CLOSED_MASK
		_hat_offbeat_mask = DEFAULT_HAT_OFFBEAT_MASK

	var timbres: Variant = profile.get("timbres", {})
	if timbres is Dictionary:
		_bass_wave = _sanitize_wave(timbres.get("bass_wave", 3), 3)
		_bass_cutoff_bias = clampf(float(timbres.get("bass_cutoff_bias", 0.0)), -0.25, 0.25)
		_arp_wave = _sanitize_wave(timbres.get("arp_wave", 4), 4)
		_arp_cutoff = clampf(float(timbres.get("arp_cutoff", 0.42)), 0.12, 0.95)
		_lead_wave = _sanitize_wave(timbres.get("lead_wave", 3), 3)
		_lead_cutoff = clampf(float(timbres.get("lead_cutoff", 0.38)), 0.12, 0.95)
		_stab_wave = _sanitize_wave(timbres.get("stab_wave", 3), 3)
		_stab_cutoff = clampf(float(timbres.get("stab_cutoff", 0.55)), 0.15, 0.98)
		_menu_bass_wave = _sanitize_wave(timbres.get("menu_bass_wave", 4), 4)
		_menu_pad_wave = _sanitize_wave(timbres.get("menu_pad_wave", 2), 2)
	else:
		_bass_wave = 3
		_bass_cutoff_bias = 0.0
		_arp_wave = 4
		_arp_cutoff = 0.42
		_lead_wave = 3
		_lead_cutoff = 0.38
		_stab_wave = 3
		_stab_cutoff = 0.55
		_menu_bass_wave = 4
		_menu_pad_wave = 2

	_master_filter_bias = clampf(float(profile.get("master_filter_bias", 0.0)), -0.18, 0.15)
	_recompute_musical_targets()

## Returns a lightweight snapshot of the active music profile for diagnostics and testing.
func get_music_profile_summary() -> Dictionary:
	return {
		"bar_bass_hz": _bar_bass_hz.duplicate(),
		"arp_pattern": _arp_pattern.duplicate(),
		"bass_wave": _bass_wave,
		"arp_wave": _arp_wave,
		"lead_wave": _lead_wave,
		"kick_mask": _kick_mask,
		"master_filter_bias": _master_filter_bias
	}

static func _sanitize_wave(raw: Variant, fallback: int) -> int:
	if raw == null:
		return fallback
	return clampi(int(raw), 0, 4)

static func _steps_to_mask(raw_steps: Variant, fallback_mask: int) -> int:
	if not (raw_steps is Array):
		return fallback_mask
	var mask: int = 0
	for s in raw_steps:
		var idx: int = int(s)
		if idx >= 0 and idx < STEPS_PER_BAR:
			mask |= (1 << idx)
	return mask if mask != 0 else fallback_mask

func _trigger_voice(
		v_type: int,
		v_freq: float,
		v_slide_mul: float,
		v_amp: float,
		v_decay_mul: float,
		v_cutoff: float = 1.0,
		v_hp: bool = false,
		v_pan: float = 0.0
	):
	var fallback: Voice = voices[0]
	for v in voices:
		if not v.active:
			_assign_voice(v, v_type, v_freq, v_slide_mul, v_amp, v_decay_mul, v_cutoff, v_hp, v_pan)
			return
		if v.amp < fallback.amp:
			fallback = v
	# Steal quietest voice if pool is saturated
	_assign_voice(fallback, v_type, v_freq, v_slide_mul, v_amp, v_decay_mul, v_cutoff, v_hp, v_pan)

func _assign_voice(
		v: Voice,
		v_type: int,
		v_freq: float,
		v_slide_mul: float,
		v_amp: float,
		v_decay_mul: float,
		v_cutoff: float,
		v_hp: bool,
		v_pan: float
	):
	var was_active: bool = v.active
	v.active = true
	v.type = v_type
	v.freq = v_freq
	v.freq_slide_mul = v_slide_mul * v_slide_mul
	v.has_slide = not is_equal_approx(v.freq_slide_mul, 1.0)
	v.amp = v_amp
	v.amp_decay_mul = v_decay_mul * v_decay_mul
	var c: float = clampf(v_cutoff, 0.02, 1.0)
	v.cutoff = clampf(c * (2.0 - c), 0.04, 1.0)
	v.lp_state = 0.0
	v.hp_mode = v_hp
	v.pan = clampf(v_pan, -1.0, 1.0)
	v.phase = 0.0
	v.phase_inc = maxf(18.0, v.freq) * INV_SAMPLE_HZ
	var pan_r: float = clampf((v.pan + 1.0) * 0.5, 0.0, 1.0)
	v.gain_l = 0.5 + (1.0 - pan_r) * 0.5
	v.gain_r = 0.5 + pan_r * 0.5
	if not was_active:
		_active_voices.append(v)

func _play_step(step: int):
	var step_in_bar: int = step % STEPS_PER_BAR
	var step_bit: int = 1 << step_in_bar
	var bar_idx: int = floori(float(step) / float(STEPS_PER_BAR)) % BARS_PER_PHRASE
	var bass_hz: float = _bar_bass_hz[bar_idx]
	var chord: Array = _bar_chords_hz[bar_idx]

	if menu_mode:
		if step_in_bar == 0 or step_in_bar == 8:
			_play_kick(0.32)
		if step_in_bar == 0:
			_trigger_voice(_menu_bass_wave, bass_hz * 2.0, 1.0, 0.11, 0.99975, 0.16, false, -0.15)
			_trigger_voice(_menu_pad_wave, float(chord[1]), 1.0, 0.07, 0.99982, 0.25, false, 0.15)
		return

	# 1. Kick pattern
	if (_kick_mask & step_bit) != 0:
		_play_kick(0.55 if intensity_tier >= 2 else 0.48)

	# 2. Snare / Clap (Tier 1+) + 4-bar turnaround fill on steps 60..63 (Tier 3+)
	if intensity_tier >= 1 and (_snare_mask & step_bit) != 0:
		_play_snare(0.24)
	if intensity_tier >= 3 and step >= 60:
		_play_snare(0.20 + float(step - 60) * 0.04)

	# 3. Hi-hats
	if intensity_tier >= 1 and (_hat_closed_mask & step_bit) != 0:
		_play_hat(0.14, 0.25)
	if intensity_tier >= 2 and (_hat_offbeat_mask & step_bit) != 0:
		_play_hat(0.09, -0.25)
	if intensity_tier >= 4 and step_in_bar % 2 == 0:
		_play_hat(0.07, 0.45)

	# 4. Evolving Bassline
	if intensity_tier == 0:
		if step_in_bar % 4 == 0:
			_play_bass(bass_hz, 0.20, 0.35)
		elif step_in_bar == 14:
			_play_bass(bass_hz * 1.5, 0.14, 0.40)
	elif intensity_tier <= 2:
		if step_in_bar % 2 == 0:
			var oct_mul: float = 2.0 if (step_in_bar % 4 == 2) else 1.0
			_play_bass(bass_hz * oct_mul, 0.18, 0.45)
	else:
		# Driving 16th/8th octave bass for Surge & Overdrive
		var oct_mul2: float = 2.0 if (step_in_bar % 4 == 2 or step_in_bar % 4 == 3) else 1.0
		if step_in_bar % 2 == 0 or step_in_bar == 15:
			_play_bass(bass_hz * oct_mul2, 0.20, 0.58)

	# 5. Chord-tracking Arpeggio (Tier 2+)
	if intensity_tier >= 2 and step_in_bar % 2 == 0:
		var arp_idx: int = _arp_pattern[floori(float(step_in_bar) / 2.0) % _arp_pattern.size()]
		var arp_freq: float = float(chord[arp_idx % chord.size()])
		var pan_pos: float = -0.35 if (step_in_bar % 4 == 0) else 0.35
		_trigger_voice(_arp_wave, arp_freq, 1.0, 0.11, 0.9992, _arp_cutoff, false, pan_pos)

	# 6. Upper Melodic Lead (Tier 3+)
	if intensity_tier >= 3 and (_lead_mask & step_bit) != 0:
		var lead_idx: int = (step_in_bar + bar_idx) % chord.size()
		var lead_freq: float = float(chord[lead_idx]) * 2.0
		_trigger_voice(_lead_wave, lead_freq, 1.0, 0.08, 0.99935, _lead_cutoff, false, 0.2)

	# 7. Overdrive Downbeat Stabs (Tier 4)
	if intensity_tier >= 4 and step_in_bar == 0:
		_trigger_voice(_stab_wave, float(chord[0]), 1.0, 0.10, 0.99945, _stab_cutoff, false, -0.45)
		_trigger_voice(_stab_wave, float(chord[2]), 1.0, 0.10, 0.99945, _stab_cutoff, false, 0.45)

	# 8. Core Danger Tension Tick
	if core_danger and step_in_bar % 2 == 1:
		_trigger_voice(2, 1320.0, 0.9998, 0.06, 0.9975, 0.9, false, 0.0)

func _play_kick(amp: float = 0.50):
	_trigger_voice(2, 155.0, 0.9991, amp, 0.9991, 0.85, false, 0.0)

func _play_snare(amp: float = 0.22):
	_trigger_voice(1, 0.0, 1.0, amp, 0.9985, 0.65, false, 0.0)
	_trigger_voice(4, 185.0, 0.9994, amp * 0.65, 0.9986, 0.50, false, 0.0)

func _play_hat(amp: float = 0.12, pan: float = 0.0):
	_trigger_voice(1, 0.0, 1.0, amp, 0.9965, 0.35, true, pan)

func _play_bass(freq: float, amp: float = 0.18, cutoff: float = 0.42):
	_trigger_voice(_bass_wave, freq, 1.0, amp, 0.9992, clampf(cutoff + _bass_cutoff_bias, 0.12, 0.95), false, 0.0)

# --- Harmonized Gameplay SFX ---

func play_match_sfx(is_focus: bool = false):
	var bar_idx: int = floori(float(current_step) / float(STEPS_PER_BAR)) % BARS_PER_PHRASE
	var chord: Array = _bar_chords_hz[bar_idx]
	var base_freq: float = float(chord[combo_level % chord.size()]) * 2.0
	_trigger_voice(2, base_freq, 1.0, 0.22, 0.99935, 0.95, false, -0.15)
	_trigger_voice(4, base_freq * 1.5, 1.0, 0.11, 0.99925, 0.85, false, 0.15)
	if is_focus:
		_trigger_voice(2, base_freq * 2.0, 1.0, 0.18, 0.99945, 1.0, false, 0.0)

func play_damage_sfx():
	_trigger_voice(1, 0.0, 1.0, 0.28, 0.9982, 0.55, false, 0.0)
	_trigger_voice(3, 196.0, 0.9992, 0.24, 0.9986, 0.45, false, 0.0)

func play_rotate_sfx():
	_trigger_voice(4, 520.0, 1.0005, 0.08, 0.9945, 0.70, false, 0.0)

func play_shift_sfx(color_idx: int = 0):
	var bar_idx: int = floori(float(current_step) / float(STEPS_PER_BAR)) % BARS_PER_PHRASE
	var chord: Array = _bar_chords_hz[bar_idx]
	var freq: float = float(chord[color_idx % chord.size()])
	_trigger_voice(4, freq, 1.00025, 0.14, 0.9988, 0.65, false, 0.0)

func play_powerup_sfx():
	var bar_idx: int = floori(float(current_step) / float(STEPS_PER_BAR)) % BARS_PER_PHRASE
	var chord: Array = _bar_chords_hz[bar_idx]
	_trigger_voice(2, float(chord[0]) * 2.0, 1.0003, 0.18, 0.9994, 0.95, false, -0.3)
	_trigger_voice(2, float(chord[2]) * 2.0, 1.0003, 0.16, 0.9995, 0.95, false, 0.3)

func play_face_break_sfx():
	_trigger_voice(1, 0.0, 1.0, 0.32, 0.9986, 0.35, false, 0.0)
	_trigger_voice(0, 110.0, 0.9988, 0.22, 0.9988, 0.35, false, 0.0)

func play_dimension_shift_sfx(entering_3d: bool):
	var bar_idx: int = floori(float(current_step) / float(STEPS_PER_BAR)) % BARS_PER_PHRASE
	var chord: Array = _bar_chords_hz[bar_idx]
	if entering_3d:
		_trigger_voice(4, float(chord[0]), 1.00035, 0.18, 0.99945, 0.75, false, -0.35)
		_trigger_voice(2, float(chord[2]) * 2.0, 1.00045, 0.16, 0.99950, 0.90, false, 0.35)
	else:
		_trigger_voice(4, float(chord[2]), 0.99965, 0.15, 0.99935, 0.55, false, 0.0)

## Suspends or resumes audio processing and mutes the master bus (used when Android apps background).
func set_audio_suspended(suspended: bool) -> void:
	audio_suspended = suspended
	AudioServer.set_bus_mute(0, suspended)
	if not suspended and is_instance_valid(player):
		if not player.playing:
			player.play()
		playback = player.get_stream_playback()
