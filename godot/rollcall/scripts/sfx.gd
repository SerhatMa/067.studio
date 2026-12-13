extends Node
## Sound effects, synthesised at start-up from the same recipes as the web build (no audio files).
## Autoloaded as `Sfx`. Call Sfx.play("coin").

const RATE := 22050
const VOICES := 10

# Each sound is a list of parts: ["t", freq, seconds, wave, volume, slide Hz, delay] or ["n", seconds, volume, cutoff Hz, delay]
const RECIPES := {
	"tap": [["t", 700, 0.05, "tri", 0.07, 0, 0]],
	"hold": [["t", 520, 0.07, "tri", 0.08, 120, 0]],
	"roll": [["n", 0.035, 0.22, 2400, 0], ["n", 0.035, 0.22, 2400, 0.055], ["n", 0.035, 0.22, 2400, 0.11], ["n", 0.035, 0.22, 2400, 0.165], ["n", 0.035, 0.22, 2400, 0.22], ["n", 0.035, 0.22, 2400, 0.275], ["n", 0.035, 0.22, 2400, 0.33]],
	"clack": [["n", 0.03, 0.3, 1600, 0], ["t", 240, 0.07, "sq", 0.04, 0, 0]],
	"pick": [["t", 523, 0.09, "tri", 0.12, 0, 0], ["t", 784, 0.16, "tri", 0.12, 0, 0.08]],
	"card": [["n", 0.06, 0.1, 3000, 0]],
	"infuse": [["t", 330, 0.55, "saw", 0.05, 700, 0], ["t", 660, 0.7, "sin", 0.1, 500, 0.06], ["t", 990, 0.5, "sin", 0.06, 0, 0.2]],
	"zap": [["n", 0.05, 0.22, 3500, 0], ["n", 0.05, 0.22, 3500, 0.07], ["n", 0.05, 0.22, 3500, 0.14], ["n", 0.05, 0.22, 3500, 0.21], ["t", 1800, 0.4, "saw", 0.045, -1500, 0], ["t", 90, 0.3, "sq", 0.06, 0, 0.4]],
	"thud": [["n", 0.08, 0.3, 120, 0], ["t", 110, 0.12, "sin", 0.2, -50, 0]],
	"hit": [["n", 0.05, 0.16, 700, 0]],
	"crit": [["n", 0.09, 0.28, 300, 0], ["t", 150, 0.12, "sq", 0.07, -60, 0]],
	"boom": [["n", 0.4, 0.45, 60, 0], ["t", 90, 0.45, "sin", 0.28, -45, 0]],
	"heal": [["t", 880, 0.16, "sin", 0.05, 300, 0]],
	"ice": [["t", 1400, 0.12, "sin", 0.05, -600, 0]],
	"swish": [["n", 0.07, 0.07, 2600, 0]],
	"die": [["t", 320, 0.3, "tri", 0.09, -230, 0]],
	"horn": [["t", 196, 0.4, "saw", 0.07, 0, 0], ["t", 294, 0.55, "saw", 0.07, 0, 0.16]],
	"win": [["t", 523, 0.28, "tri", 0.11, 0, 0], ["t", 659, 0.28, "tri", 0.11, 0, 0.11], ["t", 784, 0.28, "tri", 0.11, 0, 0.22], ["t", 1046, 0.28, "tri", 0.11, 0, 0.33]],
	"lose": [["t", 392, 0.34, "tri", 0.1, 0, 0], ["t", 330, 0.34, "tri", 0.1, 0, 0.16], ["t", 262, 0.34, "tri", 0.1, 0, 0.32]],
	"bad": [["t", 150, 0.16, "sq", 0.06, 0, 0]],
	"coin": [["t", 1320, 0.06, "sq", 0.04, 0, 0], ["t", 1760, 0.1, "sq", 0.04, 0, 0.05]],
}

var _streams := {}
var _voices: Array = []
var _next := 0
var _last := {}


func _ready() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 67
	for nm in RECIPES:
		_streams[nm] = _render(RECIPES[nm], rng)
	for i in VOICES:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_voices.append(p)


func play(nm: String) -> void:
	if not _streams.has(nm) or not Save.d.get("sound", true):
		return
	# the same sound many times in one frame (a volley of hits) would only get louder, not better
	var now := Time.get_ticks_msec()
	if now - int(_last.get(nm, -1000)) < 35:
		return
	_last[nm] = now
	var p: AudioStreamPlayer = _voices[_next]
	_next = (_next + 1) % VOICES
	p.stream = _streams[nm]
	p.play()


func _render(parts: Array, rng: RandomNumberGenerator) -> AudioStreamWAV:
	var total := 0.0
	for part in parts:
		total = max(total, float(part[2] if part[0] == "t" else part[1]) + float(part[6] if part[0] == "t" else part[4]))
	var n := int((total + 0.03) * RATE)
	var buf := PackedFloat32Array()
	buf.resize(n)
	for part in parts:
		if part[0] == "t":
			_tone(buf, float(part[1]), float(part[2]), str(part[3]), float(part[4]), float(part[5]), float(part[6]))
		else:
			_noise(buf, float(part[1]), float(part[2]), float(part[3]), float(part[4]), rng)
	var bytes := PackedByteArray()
	bytes.resize(n * 2)
	for i in n:
		bytes.encode_s16(i * 2, int(clamp(buf[i] * 2.6, -1.0, 1.0) * 32000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.stereo = false
	w.data = bytes
	return w


func _tone(buf: PackedFloat32Array, freq: float, dur: float, wave: String, vol: float, slide: float, delay: float) -> void:
	var start := int(delay * RATE)
	var count := int(dur * RATE)
	var phase := 0.0
	for i in count:
		var k := float(i) / count
		phase += (freq + slide * k) / RATE
		var x := fmod(phase, 1.0)
		var v := 0.0
		match wave:
			"sin":
				v = sin(x * TAU)
			"tri":
				v = 4.0 * abs(x - 0.5) - 1.0
			"sq":
				v = 1.0 if x < 0.5 else -1.0
			_:
				v = 2.0 * x - 1.0
		var env: float = min(1.0, i / (0.004 * RATE)) * pow(1.0 - k, 2.2)
		if start + i < buf.size():
			buf[start + i] += v * vol * env


func _noise(buf: PackedFloat32Array, dur: float, vol: float, cutoff: float, delay: float, rng: RandomNumberGenerator) -> void:
	var start := int(delay * RATE)
	var count := int(dur * RATE)
	var a: float = clamp(TAU * cutoff / RATE, 0.01, 1.0)
	var lp := 0.0
	var gain := 1.0 + 2.5 * (1.0 - a)   # low cutoffs lose a lot of level; make them up
	for i in count:
		lp += a * (rng.randf_range(-1.0, 1.0) - lp)
		var env := pow(1.0 - float(i) / count, 1.6)
		if start + i < buf.size():
			buf[start + i] += lp * gain * vol * env
