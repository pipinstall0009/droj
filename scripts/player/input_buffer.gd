extends RefCounted
## ============================================================================
## INPUT BUFFER — Детерминированный буфер команд игрока.
## Отвечает ТОЛЬКО за: накопление ввода, очистку просроченных команд (окно
## комбо/TTL), выбор следующего действия с приоритетом DASH > ATTACK.
## НЕ знает об UI, не наносит урон, не меняет HP, не обращается к
## TargetManager/world.gd и не создаёт игрока.
## ============================================================================

## Время жизни команды в буфере (мс) — то же окно, что было в контроллере.
const INPUT_BUFFER_TTL_MS := 200

const COMMAND_DASH := "dash"
const COMMAND_ATTACK := "attack"

var _buffer: Array[Dictionary] = []


func push(action: String) -> void:
	_buffer.append({ "action": action, "at_ms": Time.get_ticks_msec() })


## Очищает просроченные команды (по TTL).
func purge_stale_commands() -> void:
	var now_ms := Time.get_ticks_msec()
	# Обратный обход без duplicate(): удаление по индексу не сдвигает хвост.
	for i in range(_buffer.size() - 1, -1, -1):
		if now_ms - int(_buffer[i]["at_ms"]) > INPUT_BUFFER_TTL_MS:
			_buffer.remove_at(i)


## Выбирает команду с наивысшим приоритетом: DASH > ATTACK.
## Возвращает "" если буфер пуст. Потреблённая команда удаляется, остальные
## (например, отложенные клики) ждут следующего потребления или TTL-очистки.
## Перед потреблением очищаем просроченные команды, чтобы они не попали в
## буфер и не были ошибочно потреблены (BugTracker не чистит буфер сам).
func consume_command() -> String:
	purge_stale_commands()
	if _buffer.is_empty():
		return ""
	var result := ""
	var consumed_index := -1
	for i in _buffer.size():
		var action := str(_buffer[i]["action"])
		if action == COMMAND_DASH:
			result = COMMAND_DASH
			consumed_index = i
			break
		if result == "" and action == COMMAND_ATTACK:
			result = COMMAND_ATTACK
			consumed_index = i
	if result != "":
		_buffer.remove_at(consumed_index)
	return result


func clear() -> void:
	_buffer.clear()


func is_empty() -> bool:
	return _buffer.is_empty()


## Размер буфера (используется мониторингом BugTracker).
func size() -> int:
	return _buffer.size()


## Оставить только последние count команд (авто-фикс BugTracker при спаме).
func trim_to_last(count: int) -> void:
	while _buffer.size() > count:
		_buffer.pop_front()