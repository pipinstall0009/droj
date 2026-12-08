extends Node3D

## QuestSystem - система квестов

# Комплексная система квестов с различными типами заданий
var active_quests := []
var completed_quests := []
var quest_id_counter := 0

func add_quest(quest_data: Dictionary):
    quest_id_counter++
    quest_data.id = quest_id_counter
    active_quests.append(quest_data)
    print("Quest added: ", quest_data.get("name"))

func complete_quest(quest_id: int):
    for i, quest in enumerate(active_quests):
        if quest.id == quest_id:
            completed_quests.append(active_quests.remove_at(i))
            print("Quest completed: ID ", quest_id)
            return true
    return false

func get_active_quests() -> Array:
    return active_quests

func get_completed_quests() -> Array:
    return completed_quests

func get_quest_by_id(quest_id: int) -> Dictionary?:
    for quest in active_quests + completed_quests:
        if quest.id == quest_id:
            return quest
    return null