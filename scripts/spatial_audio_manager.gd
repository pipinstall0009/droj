class_name Audio3DManager
extends Node
## ============================================================================
## 3D AUDIO MANAGER — Атмосферный звук для «Дрожь»
## CLASS: Audio3DManager (Global Static Class Utility)
## ENGINE VERSION: Godot 4.x (AudioStreamPlayer3D + AudioBus)
## ============================================================================
## Управляет всеми 3D-звуками игры: шаги, атаки, окружение, враги.
## Использует AudioStreamPlayer3D для пространственного позиционирования.
## AudioBus для эффектов: Master, SFX, Music, Ambience.

const AUDIO_BUS_SFX := "SFX"
const AUDIO_BUS_MUSIC := "Music"
const AUDIO_BUS_AMBIENCE := "Ambience"

# --- Звуковые ресурсы (загружаются лениво).
var _step_sounds: Array[AudioStream] = []
var _attack_sounds: Array[AudioStream] = []
var _hit_sounds: Array[AudioStream] = []
var _enemy_death_sounds: Array[AudioStream] = []
var _ambient_streams: Array[AudioStream] = []

# --- Плееры окружения и музыки.
var _ambient_player: AudioStreamPlayer3D
var _music_player: AudioStreamPlayer

# --- Пул короткоживущих 3D-звуков (без аллокаций в горячем пути боя). ---
const SFX_POOL_SIZE := 8
var _sfx_pool: Array[AudioStreamPlayer3D] = []
var _sfx_pool_index := 0

# --- Лейаут шагов (коoldown между шагами).
const STEP_COOLDOWN_MS: int = 350
var _last_step_ts: int = -10000

## Локальный RNG для выбора случайных звуков — изолирует мерцание от глобального
## randi()/randf(), обеспечивая детерминированность и отсутствие пересечений
## с другими системами.
var _sfx_rng := RandomNumberGenerator.new()


# ------------------------------------------------------------------ INIT

func _ready() -> void:
	# Создаём AudioBus если нет.
	_create_audio_buses()
	
	# Создаём фоновый 3D-аудио (ветер, ночь).
	_ambient_player = AudioStreamPlayer3D.new()
	_ambient_player.name = "Ambience3D"
	_ambient_player.bus = AUDIO_BUS_AMBIENCE
	_ambient_player.volume_db = -12.0
	_ambient_player.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_ambient_player)
	
	# Создаём музыкальный 2D-плеер.
	_music_player = AudioStreamPlayer.new()
	_music_player.name = "Music2D"
	_music_player.bus = AUDIO_BUS_MUSIC
	_music_player.volume_db = -6.0
	_music_player.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_music_player)
	
	# Пул короткоживущих 3D-звуков: создаём один раз, переиспользуем по кругу.
	for i in range(SFX_POOL_SIZE):
		var pool_player := AudioStreamPlayer3D.new()
		pool_player.name = "SFXPool_%d" % i
		pool_player.bus = AUDIO_BUS_SFX
		add_child(pool_player)
		_sfx_pool.append(pool_player)
	
	BugTracker.step("Audio3DManager ready. Buses: SFX/Music/Ambience.")


func _create_audio_buses() -> void:
	var bus_index := AudioServer.get_bus_index(AUDIO_BUS_SFX)
	if bus_index < 0:
		AudioServer.add_bus(AudioServer.get_bus_count())
		AudioServer.set_bus_name(AudioServer.get_bus_count() - 1, AUDIO_BUS_SFX)
	
	bus_index = AudioServer.get_bus_index(AUDIO_BUS_MUSIC)
	if bus_index < 0:
		AudioServer.add_bus(AudioServer.get_bus_count())
		AudioServer.set_bus_name(AudioServer.get_bus_count() - 1, AUDIO_BUS_MUSIC)
	
	bus_index = AudioServer.get_bus_index(AUDIO_BUS_AMBIENCE)
	if bus_index < 0:
		AudioServer.add_bus(AudioServer.get_bus_count())
		AudioServer.set_bus_name(AudioServer.get_bus_count() - 1, AUDIO_BUS_AMBIENCE)

	# Настройки громкости применяем сразу после создания шин.
	SettingsManager.apply_volumes()


# ------------------------------------------------------------------ PLAYERS

## Воспроизвести 3D-звук в точке через пул переиспользуемых плееров.
## Вызывается из play_step/play_attack/play_hit/play_enemy_death.
func play_3d_sound(position: Vector3, stream: AudioStream, range: float = 8.0, volume: float = -6.0) -> void:
	var player := _acquire_pool_player()
	if player == null:
		return
	player.stream = stream
	player.global_position = position
	player.volume_db = volume
	player.max_distance = range
	player.play()


## Round-robin по пулу: если все плееры заняты, переиспользуется самый
## старый (его текущий звук обрывается — приемлемо для SFX).
func _acquire_pool_player() -> AudioStreamPlayer3D:
	if _sfx_pool.is_empty():
		return null
	var player := _sfx_pool[_sfx_pool_index]
	_sfx_pool_index = (_sfx_pool_index + 1) % _sfx_pool.size()
	return player


## Воспроизвести звук шагов игрока.
## Не зависит от частоты вызовов — можно звать из любого _process/_physics_process.
func play_step(position: Vector3) -> void:
	if _step_sounds.is_empty():
		return
	var now := Time.get_ticks_msec()
	if now - _last_step_ts < STEP_COOLDOWN_MS:
		return
	_last_step_ts = now
	
	_sfx_rng.seed = Time.get_ticks_msec()
	
	var idx := _sfx_rng.randi_range(0, _step_sounds.size() - 1)
	play_3d_sound(position, _step_sounds[idx], 4.0, -10.0)


## Воспроизвести звук атаки.
func play_attack(position: Vector3) -> void:
	if _attack_sounds.is_empty():
		return
	var idx := _sfx_rng.randi_range(0, _attack_sounds.size() - 1)
	play_3d_sound(position, _attack_sounds[idx], 6.0, -8.0)


## Воспроизвести звук попадания.
func play_hit(position: Vector3) -> void:
	if _hit_sounds.is_empty():
		return
	var idx := _sfx_rng.randi_range(0, _hit_sounds.size() - 1)
	play_3d_sound(position, _hit_sounds[idx], 5.0, -6.0)


## Воспроизвести звук смерти врага.
func play_enemy_death(position: Vector3) -> void:
	if _enemy_death_sounds.is_empty():
		return
	var idx := _sfx_rng.randi_range(0, _enemy_death_sounds.size() - 1)
	play_3d_sound(position, _enemy_death_sounds[idx], 12.0, -4.0)


## Установить фоновую атмосферу.
func set_ambience(stream: AudioStream) -> void:
	if is_instance_valid(_ambient_player):
		_ambient_player.stream = stream
		_ambient_player.play()


## Установить музыку.
func set_music(stream: AudioStream) -> void:
	if is_instance_valid(_music_player):
		_music_player.stream = stream
		_music_player.play()


## Остановить музыку.
func stop_music() -> void:
	if is_instance_valid(_music_player):
		_music_player.stop()
		_music_player.stream = null


## Воспроизвести 2D-звук (без позиционирования) с таймером автоуничтожения.
func play_2d_stream(path: String, duration: float = -1.0) -> void:
	var stream: AudioStream = load(path)
	if stream == null:
		return
	var player := AudioStreamPlayer.new()
	player.stream = stream
	player.bus = AUDIO_BUS_SFX
	add_child(player)
	player.play()
	if duration > 0.0:
		get_tree().create_timer(duration).timeout.connect(_on_2d_stream_timeout.bind(player))


## Загрузить звуковые файлы из папки assets/sounds/.
func load_audio_assets() -> void:
	var base_dir := "res://assets/sounds/"
	if not DirAccess.dir_exists_absolute(base_dir):
		BugTracker.step("Audio directory not found: %s" % base_dir)
		return
	
	var dir := DirAccess.open(base_dir)
	if dir == null:
		return
	
	dir.list_dir_begin()
	var file_name := dir.get_next()
	while file_name != "":
		var full_path := base_dir + file_name
		var lower := file_name.to_lower()
		
		if lower.ends_with(".wav") or lower.ends_with(".ogg"):
			var stream: AudioStream = load(full_path)
			if stream == null:
				file_name = dir.get_next()
				continue
			
			if "step" in lower or "foot" in lower:
				_step_sounds.append(stream)
			elif "attack" in lower or "swing" in lower or "slash" in lower:
				_attack_sounds.append(stream)
			elif "hit" in lower or "impact" in lower:
				_hit_sounds.append(stream)
			elif "death" in lower or "die" in lower or "destroy" in lower:
				_enemy_death_sounds.append(stream)
			elif "ambient" in lower or "wind" in lower or "night" in lower:
				_ambient_streams.append(stream)
		
		file_name = dir.get_next()
	
	if not _ambient_streams.is_empty():
		set_ambience(_ambient_streams[0])
	
	BugTracker.step("Audio assets loaded. Steps: %d, Attacks: %d, Hits: %d, Deaths: %d, Ambient: %d." % [
		_step_sounds.size(), _attack_sounds.size(), _hit_sounds.size(),
		_enemy_death_sounds.size(), _ambient_streams.size()
	])


# ------------------------------------------------------------------ таймеры

func _on_2d_stream_timeout(player: AudioStreamPlayer) -> void:
	if is_instance_valid(player):
		player.queue_free()
