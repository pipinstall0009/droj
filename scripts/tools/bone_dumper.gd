extends Node
## ============================================================================
## BONE DUMPER — одноразовая диагностическая утилита.
##
## Назначение: вывести имена всех костей Skeleton3D и клипов AnimationPlayer
## в текущей иерархии. Используется для заполнения CLIP_ALIASES и
## additive-aim-слоя (имена spine/chest/head костей).
##
## Использование:
##   1. Повесить на любую ноду сцены.
##   2. Указать @export var target на корень игрока (AdvancedPlayerController).
##   3. Запустить сцену — прочитать вывод в Output.
##   4. Удалить ноду после получения данных.
## ============================================================================

@export var target: NodePath

func _ready() -> void:
	var root := get_node_or_null(target)
	if root == null:
		push_error("[bone_dumper] target не задан или не найден. Укажите путь к AdvancedPlayerController.")
		return

	print("\n========== BONE DUMPER START ==========\n")
	_dump_all(root)
	print("\n========== BONE DUMPER END ==========\n")

	# Автоудаление через 3 сек — не засоряем сцену.
	var t := Timer.new()
	t.wait_time = 3.0
	t.one_shot = true
	add_child(t)
	t.timeout.connect(queue_free)


func _dump_all(n: Node) -> void:
	if n is Skeleton3D:
		_dump_skeleton(n)
	if n is AnimationPlayer:
		_dump_animations(n)
	for c in n.get_children():
		_dump_all(c)


func _dump_skeleton(skel: Skeleton3D) -> void:
	print("\n--- Skeleton3D '%s' bones=%d ---" % [skel.name, skel.get_bone_count()])
	for i in skel.get_bone_count():
		var p := skel.get_bone_parent(i)
		var pname: String = String(skel.get_bone_name(p)) if p >= 0 else "<root>"
		print("  [%3d] %-30s  parent=%s" % [i, String(skel.get_bone_name(i)), pname])
	print("--- end skeleton '%s' ---\n" % skel.name)


func _dump_animations(ap: AnimationPlayer) -> void:
	var list := ap.get_animation_list()
	print("\n--- AnimationPlayer '%s' clips=%d ---" % [ap.name, list.size()])
	for a in list:
		var anim := ap.get_animation(a)
		print("  %-30s  len=%.3f  tracks=%d" % [String(a), anim.length if anim else -1.0, anim.get_track_count() if anim else 0])
	print("--- end clips '%s' ---\n" % ap.name)
