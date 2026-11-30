extends Node
## Sound: a pooled one-shot player for effects and a single music channel
## (browser-backed on Web through the Manus BGM bridge, native elsewhere).

const BrowserBgmPlayer = preload("res://scripts/manus/browser_bgm_player.gd")
const SFX_DIR := "res://assets/game/audio/sfx/"
const MUSIC_DIR := "res://assets/game/audio/music/"
const POOL := 18
## Per-effect base volume (dB) so the mix is balanced in one place.
const LEVELS := {
	"hit_light": -3.0, "hit_heavy": 0.0, "whoosh_light": -9.0, "whoosh_heavy": -6.0,
	"body_fall": -4.0, "block": -3.0, "guard_break": 0.0, "crate_break": -3.0, "sign_hit": -1.0,
	"knife_throw": -6.0, "jump": -10.0, "land": -10.0, "roll": -8.0, "grab": -5.0, "pickup": -6.0,
	"heal": -5.0, "ui_move": -12.0, "ui_confirm": -6.0, "ui_back": -8.0, "go": -4.0, "ko": 0.0,
	"combo_rank": -6.0, "boss_roar": -2.0, "boss_slam": 0.0, "charge": -4.0, "charge_up": -6.0,
}

var _players: Array[AudioStreamPlayer] = []
var _cache := {}
var _next := 0
var _music: Node
var _music_id := ""
var _last_play := {}
## Headless runs (tests, CI) have no audio device; the dummy driver never
## releases Ogg playbacks, so stay silent there.
var silent := DisplayServer.get_name() == "headless"


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for i in POOL:
		var p := AudioStreamPlayer.new()
		p.bus = &"SFX"
		add_child(p)
		_players.append(p)
	_music = BrowserBgmPlayer.new()
	_music.set("bus", &"Music")
	_music.set("force_loop", true)
	add_child(_music)


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE or what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_EXIT_TREE:
		shutdown()


## Stop every voice and drop cached streams so nothing is alive at exit.
func shutdown() -> void:
	for p in _players:
		if is_instance_valid(p):
			p.stop()
			p.stream = null
	_cache.clear()
	if _music and is_instance_valid(_music):
		if _music.has_method("stop"):
			_music.call("stop")
		if "stream" in _music:
			_music.set("stream", null)


func _stream(id: String) -> AudioStream:
	if not _cache.has(id):
		var path := SFX_DIR + id + ".ogg"
		_cache[id] = load(path) if ResourceLoader.exists(path) else null
	return _cache[id]


## Play a one-shot. pitch_jitter randomises pitch +- that fraction.
func play(id: String, pitch_jitter: float = 0.06, volume_offset: float = 0.0, bus: StringName = &"SFX") -> void:
	if id.is_empty() or silent:
		return
	var now := Time.get_ticks_msec()
	if now - int(_last_play.get(id, -1000)) < 30:
		return  # avoid stacking identical sounds on the same frame
	_last_play[id] = now
	var s := _stream(id)
	if s == null:
		return
	var p := _players[_next]
	_next = (_next + 1) % POOL
	p.stream = s
	p.bus = bus
	p.volume_db = float(LEVELS.get(id, -4.0)) + volume_offset
	p.pitch_scale = 1.0 + randf_range(-pitch_jitter, pitch_jitter)
	p.play()


func ui(id: String) -> void:
	play(id, 0.02, 0.0, &"UI")


func music(id: String, fade: float = 0.6) -> void:
	if id == _music_id:
		return
	_music_id = id
	if silent:
		return
	var path := MUSIC_DIR + id + ".ogg"
	if not ResourceLoader.exists(path):
		return
	var tw := create_tween()
	if bool(_music.call("is_playing")):
		tw.tween_property(_music, "volume_db", -40.0, fade)
	tw.tween_callback(func() -> void:
		var stream: AudioStream = load(path)
		if stream is AudioStreamOggVorbis:
			(stream as AudioStreamOggVorbis).loop = true
		_music.call("stop")
		_music.set("stream", stream)
		_music.set("volume_db", -6.0)
		_music.call("play"))


func stop_music(fade: float = 0.8) -> void:
	_music_id = ""
	var tw := create_tween()
	tw.tween_property(_music, "volume_db", -40.0, fade)
	tw.tween_callback(func() -> void: _music.call("stop"))
