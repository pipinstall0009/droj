extends Node3D

## QuestTrackerManager - менеджер отслеживание квестов

# Управление списком активных и завершенных квестов
var active_quests := []
var completed_quests := []

func add_quest(quest_data: Dictionary):
    active_quests.append(quest_data)
    print("Quest added: ", quest_data.get("name"))

func complete_quest(quest_name: String):
    for i, quest in enumerate(active_quests):
        if quest.name == quest_name:
            completed_quests.append(active_quests.remove_at(i))
            print("Quest completed: ", quest_name)
            return true
    return false

func get_active_quests() -> Array:
    return active_quests

func get_completed_quests() -> Array:
    return completed_quests