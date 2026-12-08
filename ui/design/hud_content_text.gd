class_name HUDText
extends RefCounted
## ============================================================================
## HUD TEXT — единый словарь строк HUD.
## Ни одного литерала пользовательского текста в UI-скриптах: всё через ключи.
## ============================================================================

const STRINGS: Dictionary[StringName, String] = {
	&"hud.tab.map": "КАРТА",
	&"hud.tab.quests": "ЗАДАНИЯ",
	&"hud.tab.inventory": "РЮКЗАК",
	&"hud.temperature": "ТЕПЛО",
	&"hud.stamina": "ВЫНОСЛИВОСТЬ",
	&"hud.weight": "ВЕС",
	&"hud.interact.open": "Открыть",
	&"hud.interact.take": "Взять",
	&"hud.interact.use": "Использовать",
	&"hud.quest.empty": "Нет активных заданий",
	&"hud.map.empty": "Карта недоступна",
	&"hud.inventory.empty": "Рюкзак пуст",
	&"hud.compass.n": "С",
	&"hud.compass.e": "В",
	&"hud.compass.s": "Ю",
	&"hud.compass.w": "З",
	&"hud.hint.next": "Tab — далее",
	&"hud.hint.prev": "Q — назад",
	&"hud.hint.close": "Esc — закрыть",
	&"hud.critical": "ПЕРЕОХЛАЖДЕНИЕ",
	&"hud.quest.title": "АКТИВНЫЙ КВЕСТ",
	&"hud.quest.cleared": "ЗАЧИЩЕНО",
}

## Текст по ключу. Неизвестный ключ — предупреждение и сам ключ, без падения.
static func t(key: StringName) -> String:
	if not STRINGS.has(key):
		push_warning("[HUDText] Нет ключа: %s" % key)
		return String(key)
	return STRINGS[key]
