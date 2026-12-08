class_name ConfirmOverlay
extends MenuOverlay
## ============================================================================
## ОКНО ПОДТВЕРЖДЕНИЯ — «точно выйти?».
## Используется для выхода из игры и любого действия, которое нельзя отменить.
## Подтверждение приходит сигналом confirmed; отмена — просто закрытие.
## Фокус по умолчанию — на «НАЗАД»: случайный Enter не должен выкидывать
## из игры.
## ============================================================================

signal confirmed

var _message: String = ""
var _confirm_text: String = "ПОДТВЕРДИТЬ"
var _confirm_button: Button


## Настроить окно до добавления в дерево: текст вопроса и кнопки.
func setup(message: String, confirm_text: String = "ПОДТВЕРДИТЬ") -> void:
	_message = message
	_confirm_text = confirm_text


func _window_title() -> String:
	return "ПОДТВЕРЖДЕНИЕ"


func _build_content(box: VBoxContainer) -> void:
	var text := _message if _message != "" else "Вы уверены?"
	box.add_child(make_paragraph(text, 17, true))

	_confirm_button = make_button(_confirm_text, true)
	_confirm_button.name = "Btn_Confirm"
	_confirm_button.pressed.connect(_on_confirm)
	box.add_child(_confirm_button)


func _initial_focus() -> Control:
	return _back_button


func _on_confirm() -> void:
	confirmed.emit()
	close()
