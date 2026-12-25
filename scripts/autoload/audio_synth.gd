extends Node

## Zero-asset procedural Ghibli acoustic BGM & SFX synthesizer.

const MIX_RATE := 22050

var muted: bool = false
var bgm_enabled: bool = true
var sfx_volume_db: float = -6.0
var bgm_volume_db: float = -14.0

var _sfx_cache: Dictionary = {}
var _sfx_players: Array[AudioStreamPlayer] = []
var _sfx_idx: int = 0

var _bgm_explore: AudioStreamPlayer
var _bgm_combat: AudioStreamPlayer
var _combat_blend: float = 0.0


func _ready() -> void:
	for i in 10:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_sfx_players.append(p)

	_build_sfx_bank()
	_build_bgm_loops()


func _process(delta: float) -> void:
	if _bgm_explore == null or _bgm_combat == null:
		return
	var target_combat := 1.0 if GameState.active_aggro_count > 0 else 0.0
	_combat_blend = lerpf(_combat_blend, target_combat, minf(1.0, delta * 2.2))

	if muted or not bgm_enabled:
		_bgm_explore.volume_db = -80.0
		_bgm_combat.volume_db = -80.0
	else:
		_bgm_explore.volume_db = lerpf(bgm_volume_db, bgm_volume_db - 14.0, _combat_blend)
		_bgm_combat.volume_db = lerpf(-54.0, bgm_volume_db + 1.5, _combat_blend)


func set_muted(val: bool) -> void:
	muted = val


func set_bgm_enabled(val: bool) -> void:
	bgm_enabled = val


func play_sfx(name: String, pitch_jitter: float = 0.06, vol_offset: float = 0.0) -> void:
	if muted or not _sfx_cache.has(name):
		return
	var player := _sfx_players[_sfx_idx]
	_sfx_idx = (_sfx_idx + 1) % _sfx_players.size()
	player.stream = _sfx_cache[name]
	player.pitch_scale = randf_range(1.0 - pitch_jitter, 1.0 + pitch_jitter)
	player.volume_db = sfx_volume_db + vol_offset
	player.play()


func play_footstep() -> void:
	play_sfx("footstep", 0.14, -8.0)


func play_jump() -> void:
	play_sfx("jump", 0.08, -2.0)


func play_land() -> void:
	play_sfx("land", 0.1, -5.0)


func play_bow_shoot(charged: bool = false) -> void:
	play_sfx("charge_shot" if charged else "bow_shoot", 0.06, 0.0)


func play_sword_swing() -> void:
	play_sfx("sword_swing", 0.08, -1.0)


func play_hit_slime() -> void:
	play_sfx("hit_slime", 0.1, -1.0)


func play_hit_bee() -> void:
	play_sfx("hit_bee", 0.09, -1.0)


func play_alert() -> void:
	play_sfx("alert", 0.03, 1.0)


func play_coin() -> void:
	play_sfx("coin", 0.05, -2.0)


func play_pickup() -> void:
	play_sfx("pickup", 0.07, -3.0)


func play_level_up() -> void:
	play_sfx("level_up", 0.0, 2.0)


func play_quest_complete() -> void:
	play_sfx("quest_complete", 0.0, 1.5)


func play_heal() -> void:
	play_sfx("heal", 0.03, 0.0)


func play_ui_click() -> void:
	play_sfx("ui_click", 0.04, -5.0)


func play_arrow_thud(surface: String) -> void:
	match surface:
		"wood":
			play_sfx("thud_wood", 0.10, -1.0)
		"foliage":
			play_sfx("thud_foliage", 0.12, -2.0)
		_:
			play_sfx("thud_stone", 0.09, -2.0)


func play_earth_slam() -> void:
	play_sfx("earth_slam", 0.06, 1.0)


func play_whirlwind() -> void:
	play_sfx("whirlwind", 0.07, 0.0)


func play_wind_chime() -> void:
	play_sfx("wind_chime", 0.02, 1.5)


func play_harvest_chime() -> void:
	play_sfx("harvest_chime", 0.03, 1.0)


func play_loved_gift() -> void:
	play_sfx("loved_gift", 0.02, 1.2)


func _make_wav(samples: PackedFloat32Array, loop: bool = false) -> AudioStreamWAV:
	var pcm := PackedByteArray()
	pcm.resize(samples.size() * 2)
	for i in samples.size():
		var v := clampi(int(samples[i] * 32767.0), -32768, 32767)
		pcm[i * 2] = v & 0xFF
		pcm[i * 2 + 1] = (v >> 8) & 0xFF

	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = MIX_RATE
	wav.stereo = false
	wav.data = pcm
	if loop:
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_begin = 0
		wav.loop_end = samples.size()
	return wav


func _build_sfx_bank() -> void:
	# 1. Grass footstep (short soft filtered rustle)
	_sfx_cache["footstep"] = _gen_noise_burst(0.065, 0.25, 0.85)
	# 2. Jump whoosh (rising airy tone + noise)
	_sfx_cache["jump"] = _gen_sweep(0.16, 260.0, 620.0, 0.28, 0.14)
	# 3. Landing thud
	_sfx_cache["land"] = _gen_sweep(0.09, 160.0, 62.0, 0.35, 0.12)
	# 4. Bow shoot ("whoosh" wind arrow)
	_sfx_cache["bow_shoot"] = _gen_sweep(0.14, 920.0, 340.0, 0.24, 0.22)
	# 5. Charged wind shot
	_sfx_cache["charge_shot"] = _gen_sweep(0.24, 1280.0, 290.0, 0.36, 0.28)
	# 6. Sword swing
	_sfx_cache["sword_swing"] = _gen_sweep(0.13, 620.0, 210.0, 0.28, 0.26)
	# 7. Slime squishy "puji"
	_sfx_cache["hit_slime"] = _gen_sweep(0.11, 440.0, 175.0, 0.34, 0.05)
	# 8. Crisp bee impact
	_sfx_cache["hit_bee"] = _gen_sweep(0.085, 860.0, 410.0, 0.30, 0.12)
	# 9. Red diamond '!' alert ping (crisp double chime)
	_sfx_cache["alert"] = _gen_notes([880.0, 1318.5], 0.07, 0.32)
	# 10. Coin chime
	_sfx_cache["coin"] = _gen_notes([1046.5, 1567.98], 0.08, 0.26)
	# 11. Bubble pickup
	_sfx_cache["pickup"] = _gen_sweep(0.09, 520.0, 960.0, 0.22, 0.0)
	# 12. Level up uplifting Ghibli chord arpeggio (C5 E5 G5 B5 D6)
	_sfx_cache["level_up"] = _gen_notes([523.25, 659.25, 783.99, 987.77, 1174.66], 0.11, 0.30)
	# 13. Quest complete warm chime
	_sfx_cache["quest_complete"] = _gen_notes([587.33, 739.99, 880.0, 1174.66], 0.12, 0.28)
	# 14. Heal shimmer
	_sfx_cache["heal"] = _gen_notes([659.25, 880.0, 1046.5], 0.11, 0.24)
	# 15. UI click
	_sfx_cache["ui_click"] = _gen_sweep(0.04, 720.0, 520.0, 0.18, 0.0)
	# 16. Surface-matched arrow impact SFX & weapon skill SFX
	_sfx_cache["thud_wood"] = _gen_sweep(0.08, 320.0, 110.0, 0.34, 0.25)
	_sfx_cache["thud_stone"] = _gen_sweep(0.09, 1480.0, 620.0, 0.28, 0.35)
	_sfx_cache["thud_foliage"] = _gen_noise_burst(0.08, 0.28, 0.72)
	_sfx_cache["earth_slam"] = _gen_sweep(0.26, 220.0, 48.0, 0.42, 0.32)
	_sfx_cache["whirlwind"] = _gen_sweep(0.24, 520.0, 920.0, 0.34, 0.30)
	# 17. Cozy pastoral feedback chimes (Pet adoption wind chime, crop harvest, loved gift music box)
	_sfx_cache["wind_chime"] = _gen_notes([1567.98, 1975.53, 2349.32, 2637.02], 0.095, 0.26)
	_sfx_cache["harvest_chime"] = _gen_notes([523.25, 659.25, 783.99, 1046.50], 0.08, 0.28)
	_sfx_cache["loved_gift"] = _gen_notes([587.33, 739.99, 880.0, 1108.73, 1174.66], 0.09, 0.28)


func _gen_noise_burst(dur: float, amp: float, smooth: float) -> AudioStreamWAV:
	var n := int(dur * MIX_RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var prev := 0.0
	for i in n:
		var t := float(i) / float(n)
		var env := sin(t * PI) * amp
		var raw := randf_range(-1.0, 1.0)
		prev = lerpf(raw, prev, smooth)
		out[i] = prev * env
	return _make_wav(out)


func _gen_sweep(dur: float, f0: float, f1: float, amp: float, noise_mix: float) -> AudioStreamWAV:
	var n := int(dur * MIX_RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var phase := 0.0
	var filt := 0.0
	for i in n:
		var t := float(i) / float(n)
		var freq := lerpf(f0, f1, t)
		phase += TAU * freq / float(MIX_RATE)
		var env := pow(1.0 - t, 1.45) * minf(1.0, t * 20.0)
		var tone := sin(phase) + 0.28 * sin(phase * 2.0)
		filt = lerpf(randf_range(-1.0, 1.0), filt, 0.65)
		out[i] = (tone * (1.0 - noise_mix) + filt * noise_mix) * env * amp
	return _make_wav(out)


func _gen_notes(freqs: Array, step_dur: float, amp: float) -> AudioStreamWAV:
	var step_samples := int(step_dur * MIX_RATE)
	var tail := int(0.32 * MIX_RATE)
	var total := step_samples * freqs.size() + tail
	var out := PackedFloat32Array()
	out.resize(total)
	for idx in freqs.size():
		var f := float(freqs[idx])
		var start := idx * step_samples
		var note_len := mini(total - start, int(0.38 * MIX_RATE))
		for j in note_len:
			var t := float(j) / float(note_len)
			var env := exp(-t * 4.5) * minf(1.0, t * 45.0)
			var phase := TAU * f * float(j) / float(MIX_RATE)
			var val := (sin(phase) * 0.75 + sin(phase * 2.0) * 0.2 + sin(phase * 3.0) * 0.05) * env * amp
			out[start + j] = clampf(out[start + j] + val, -0.95, 0.95)
	return _make_wav(out)


func _build_bgm_loops() -> void:
	# Gentle pastoral Ghibli acoustic harp/flute loop (8 seconds, F major pentatonic)
	var explore_notes := [
		349.23, 440.0, 523.25, 659.25, 587.33, 523.25, 440.0, 392.0,
		349.23, 523.25, 659.25, 783.99, 698.46, 659.25, 523.25, 440.0
	]
	var explore_stream := _gen_bgm_loop(explore_notes, 0.5, 0.16, false)
	_bgm_explore = AudioStreamPlayer.new()
	_bgm_explore.stream = explore_stream
	_bgm_explore.volume_db = bgm_volume_db
	add_child(_bgm_explore)
	_bgm_explore.play()

	# Lively rhythmic combat strings/flute loop (4 seconds)
	var combat_notes := [
		293.66, 440.0, 523.25, 440.0, 349.23, 440.0, 587.33, 523.25,
		329.63, 493.88, 587.33, 493.88, 392.0, 523.25, 659.25, 587.33
	]
	var combat_stream := _gen_bgm_loop(combat_notes, 0.25, 0.17, true)
	_bgm_combat = AudioStreamPlayer.new()
	_bgm_combat.stream = combat_stream
	_bgm_combat.volume_db = -60.0
	add_child(_bgm_combat)
	_bgm_combat.play()


func _gen_bgm_loop(notes: Array, beat_sec: float, amp: float, rhythmic: bool) -> AudioStreamWAV:
	var beat_n := int(beat_sec * MIX_RATE)
	var total := beat_n * notes.size()
	var out := PackedFloat32Array()
	out.resize(total)

	for i in notes.size():
		var f := float(notes[i])
		var bass := f * 0.5
		var start := i * beat_n
		var dur_n := int(beat_sec * (1.1 if rhythmic else 1.8) * MIX_RATE)
		for j in dur_n:
			var idx := (start + j) % total
			var t := float(j) / float(dur_n)
			var env := exp(-t * (4.2 if rhythmic else 3.0)) * minf(1.0, t * 35.0)
			var p := TAU * f * float(j) / float(MIX_RATE)
			var pb := TAU * bass * float(j) / float(MIX_RATE)
			var harp := sin(p) * 0.65 + sin(p * 2.0) * 0.25 + sin(p * 3.0) * 0.08
			var pad := sin(pb) * (0.32 if (i % 2 == 0) else 0.15)
			out[idx] = clampf(out[idx] + (harp + pad) * env * amp, -0.9, 0.9)

	return _make_wav(out, true)
