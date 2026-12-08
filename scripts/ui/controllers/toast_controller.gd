class_name ToastController
extends SafeNode
## ============================================================================
## TOAST CONTROLLER — извлечён из ui_director.gd.
## Контекстные тосты (подсказки) с автоматическим исчезновением.
## Наследуется от SafeNode: create_tween() требует узла в дереве, а _exit_tree
## автоматически отписывает сигналы и останавливает твин.
## ============================================================================

var toast_label: Label
var _toast_tween: Tween = null

func _init(label: Label) -> void:
	toast_label = label
	toast_label.visible = false

func show(text: String, duration: float = 2.0) -> void:
	toast_label.text = text
	toast_label.visible = true
	if _toast_tween != null and _toast_tween.is_valid():
		_toast_tween.kill()
	_toast_tween = create_tween()
	_toast_tween.tween_property(toast_label, "modulate:a", 0.0, duration) \
		.set_delay(1.0) \
		.set_ease(Tween.EASE_OUT)
	_toast_tween.tween_callback(func() -> void:
		toast_label.visible = false
		toast_label.modulate.a = 1.0
	)